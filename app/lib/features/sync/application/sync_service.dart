import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

import '../../playlists/domain/credential_store.dart';
import '../data/local_sync_store.dart';
import '../data/sync_state_store.dart';
import '../domain/sync_remote.dart';
import '../domain/sync_secrets.dart';
import '../domain/sync_status.dart';

/// What a sync cycle did.
final class SyncOutcome {
  const SyncOutcome({
    this.pulled = 0,
    this.pushed = 0,
    this.renamedProfiles = const {},
  });

  /// Records taken over from the server.
  final int pulled;

  /// Records sent to the server.
  final int pushed;

  /// Local profile ids replaced by server ids at the first sign-in.
  final Map<String, String> renamedProfiles;
}

/// Account sign-in and the sync cycle: pull, merge, push (see
/// `docs/sync.md`). Pure orchestration; the controller decides when.
class SyncService {
  SyncService({
    required this.store,
    required this.state,
    required this.secrets,
    required this.credentials,
    required this.remoteFor,
    required this.clearPlaylistCache,
    DateTime Function()? clock,
    Future<({List<int> auth, List<int> encryption})> Function(
      String password,
      List<int> salt,
      KdfParams params,
    )?
    deriveKeys,
  }) : _clock = clock ?? DateTime.now,
       _deriveKeys = deriveKeys ?? _deriveInIsolate;

  final LocalSyncStore store;
  final SyncStateStore state;
  final SyncSecrets secrets;
  final CredentialStore credentials;
  final SyncRemote Function(String serverUrl) remoteFor;

  /// Removes the catalog and guide of a playlist deleted elsewhere.
  final Future<void> Function(String playlistId) clearPlaylistCache;

  final DateTime Function() _clock;
  final Future<({List<int> auth, List<int> encryption})> Function(
    String password,
    List<int> salt,
    KdfParams params,
  )
  _deriveKeys;

  static Future<({List<int> auth, List<int> encryption})> _deriveInIsolate(
    String password,
    List<int> salt,
    KdfParams params,
  ) => Isolate.run(() async {
    final keys = await AccountKeys.derive(
      password: password,
      salt: salt,
      params: params,
    );
    return (
      auth: keys.authKey.toList(),
      encryption: await keys.encryptionKey.extractBytes(),
    );
  });

  Future<SyncAccount?> account() async {
    final url = await state.get(SyncStateStore.serverUrl);
    final username = await state.get(SyncStateStore.username);
    if (url == null || username == null) return null;
    return SyncAccount(serverUrl: url, username: username);
  }

  Future<DateTime?> lastSyncAt() async {
    final text = await state.get(SyncStateStore.lastSyncAt);
    return text == null ? null : DateTime.tryParse(text);
  }

  /// Registration mode of a server; also checks that it is one.
  Future<ServerInfo> serverInfo(String serverUrl) =>
      remoteFor(serverUrl).info();

  /// Signs in to an existing household.
  Future<void> signIn({
    required String serverUrl,
    required String username,
    required String password,
    required String deviceName,
  }) async {
    final remote = remoteFor(serverUrl);
    final pre = await remote.prelogin(PreloginRequest(username));
    if (!pre.kdf.isAcceptable) {
      throw const SyncRemoteException(400, 'unacceptable_kdf');
    }
    final keys = await _deriveKeys(password, base64Decode(pre.salt), pre.kdf);
    final session = await remote.login(
      LoginRequest(
        username: username,
        authKey: base64Encode(keys.auth),
        deviceName: deviceName,
      ),
    );
    final dataKey = await SecretBoxes.unwrapDataKey(
      session.wrappedDataKey,
      SecretKey(keys.encryption),
    );
    await _start(serverUrl, username, session, dataKey);
  }

  /// Creates a household and signs this device in.
  Future<void> register({
    required String serverUrl,
    required String username,
    required String password,
    required String deviceName,
    String? inviteCode,
  }) async {
    final remote = remoteFor(serverUrl);
    final salt = SecretBoxes.newSalt();
    const kdf = KdfParams();
    final keys = await _deriveKeys(password, salt, kdf);
    final dataKey = SecretBoxes.newDataKey();
    final session = await remote.register(
      RegisterRequest(
        username: username,
        authKey: base64Encode(keys.auth),
        salt: base64Encode(salt),
        kdf: kdf,
        wrappedDataKey: await SecretBoxes.wrapDataKey(
          dataKey,
          SecretKey(keys.encryption),
        ),
        deviceName: deviceName,
        inviteCode: inviteCode,
      ),
    );
    await _start(serverUrl, username, session, dataKey);
  }

  Future<void> _start(
    String serverUrl,
    String username,
    SessionResponse session,
    SecretKey dataKey,
  ) async {
    await secrets.write(
      token: session.token,
      dataKey: base64Encode(await dataKey.extractBytes()),
    );
    await state.setAll({
      SyncStateStore.serverUrl: serverUrl,
      SyncStateStore.username: username,
      SyncStateStore.deviceId: session.deviceId,
      SyncStateStore.cursor: '0',
      SyncStateStore.needsMerge: 'true',
      SyncStateStore.lastSyncAt: null,
    });
    // Everything local belongs to the account now (SYNC-3), including the
    // playlist passwords, which may also repair a reset data key.
    await store.markAllPending();
    for (final playlist in await store.livePlaylists()) {
      if (await credentials.readPassword(playlist.id) != null) {
        await store.markPasswordChanged(playlist.id);
      }
    }
  }

  /// Signs out; local data stays (SYNC-3).
  Future<void> signOut() async {
    final url = await state.get(SyncStateStore.serverUrl);
    final token = await secrets.readToken();
    if (url != null && token != null) {
      try {
        await (remoteFor(
          url,
        )..token = token).logout().timeout(const Duration(seconds: 5));
      } on Object catch (error) {
        debugPrint('sync sign-out on the server failed: $error');
      }
    }
    await secrets.clear();
    await state.clearAccount();
  }

  /// One sync cycle: pull and merge, then push the outbox. With
  /// [pullOnly], only the pull runs (before playback). Throws
  /// [SyncUnreachableException] or [SyncRemoteException].
  Future<SyncOutcome> sync({bool pullOnly = false}) async {
    final url = await state.get(SyncStateStore.serverUrl);
    final token = await secrets.readToken();
    final dataKeyText = await secrets.readDataKey();
    if (url == null || token == null || dataKeyText == null) {
      return const SyncOutcome();
    }
    final remote = remoteFor(url)..token = token;
    final dataKey = SecretKey(base64Decode(dataKeyText));
    final clock = await _loadClock();

    try {
      await store.stampChanges(clock);
      final merge = await state.get(SyncStateStore.needsMerge) == 'true';
      final cursor = merge
          ? 0
          : int.tryParse(await state.get(SyncStateStore.cursor) ?? '') ?? 0;
      final pulled = await _pullAll(remote, clock, cursor);
      var renamed = const <String, String>{};
      if (merge) {
        renamed = await _mergeIdentities(pulled.records);
        await store.stampChanges(clock);
      }
      final applied = await _apply(pulled.records, clock, dataKey);
      await state.setAll({
        SyncStateStore.cursor: '${pulled.cursor}',
        if (merge) SyncStateStore.needsMerge: null,
      });
      final pushed = pullOnly ? 0 : await _pushAll(remote, clock, dataKey);
      await state.set(
        SyncStateStore.lastSyncAt,
        _clock().toUtc().toIso8601String(),
      );
      return SyncOutcome(
        pulled: applied,
        pushed: pushed,
        renamedProfiles: renamed,
      );
    } on SyncRemoteException catch (error) {
      if (error.isUnauthorized) {
        // Removed on the server or the password was reset: the token is
        // worthless; sign in again. Local data stays.
        await secrets.clear();
        await state.set(SyncStateStore.deviceId, null);
      }
      rethrow;
    } finally {
      await _saveClock(clock);
    }
  }

  Future<HlcClock> _loadClock() async {
    var node = await state.get(SyncStateStore.node);
    if (node == null) {
      node = base64Url.encode(SecretBoxes.randomBytes(9)).replaceAll('=', '');
      await state.set(SyncStateStore.node, node);
    }
    final last = await state.get(SyncStateStore.lastStamp);
    return HlcClock(
      node: node,
      offsetMillis:
          int.tryParse(await state.get(SyncStateStore.offset) ?? '') ?? 0,
      last: last == null ? null : Hlc.parse(last),
      wallClock: () => _clock().millisecondsSinceEpoch,
    );
  }

  Future<void> _saveClock(HlcClock clock) => state.setAll({
    SyncStateStore.lastStamp: '${clock.last}',
    SyncStateStore.offset: '${clock.offsetMillis}',
  });

  /// All changes after [cursor]. Collected before applying, so a child is
  /// never applied before a parent that comes on a later page.
  Future<({List<SyncRecord> records, int cursor})> _pullAll(
    SyncRemote remote,
    HlcClock clock,
    int cursor,
  ) async {
    final records = <SyncRecord>[];
    var since = cursor;
    var first = true;
    while (true) {
      final sentAt = _clock().millisecondsSinceEpoch;
      final page = await remote.pull(since: since);
      if (first) {
        clock.offsetMillis = clockOffset(
          sentAt: sentAt,
          receivedAt: _clock().millisecondsSinceEpoch,
          serverMillis: page.serverTime,
        );
        first = false;
      }
      records.addAll(page.records);
      since = page.cursor;
      if (!page.hasMore) return (records: records, cursor: since);
    }
  }

  Future<int> _apply(
    List<SyncRecord> records,
    HlcClock clock,
    SecretKey dataKey,
  ) async {
    for (final record in records) {
      if (record.latestStamp case final stamp?) clock.receive(stamp);
    }
    final changes = await store.applyRemote(records);
    for (final id in changes.deletedPlaylists) {
      await credentials.deletePassword(id);
      await clearPlaylistCache(id);
    }
    for (final MapEntry(key: id, value: sealed) in changes.passwords.entries) {
      try {
        await credentials.writePassword(
          id,
          await SecretBoxes.openPlaylistPassword(sealed, dataKey, id),
        );
      } on SecretBoxAuthenticationError {
        // Sealed with another data key (account reset): send ours instead,
        // if this device knows the password.
        if (await credentials.readPassword(id) != null) {
          await store.markPasswordChanged(id);
        }
      }
    }
    return changes.applied;
  }

  Future<int> _pushAll(
    SyncRemote remote,
    HlcClock clock,
    SecretKey dataKey,
  ) async {
    await store.stampChanges(clock);
    var pushed = 0;
    while (true) {
      final records = await store.pendingRecords(
        sealPassword: (id) async {
          final password = await credentials.readPassword(id);
          return password == null
              ? null
              : SecretBoxes.sealPlaylistPassword(password, dataKey, id);
        },
      );
      if (records.isEmpty) return pushed;
      final response = await remote.push(PushRequest(records));
      pushed += records.length;
      await store.markSent(records);
      await store.applyRestamped(response.restamped);
      for (final record in response.restamped) {
        if (record.latestStamp case final stamp?) clock.receive(stamp);
      }
      if (records.length < SyncApi.maxBatch) return pushed;
    }
  }

  /// First sign-in: local profiles and playlists that match server ones
  /// take over the server ids (SYNC-10).
  Future<Map<String, String>> _mergeIdentities(List<SyncRecord> remote) async {
    String? text(SyncRecord record, String field) =>
        record.fields[field]?.value as String?;
    bool live(SyncRecord record) => record.fields['deleted']?.value != true;

    final remoteProfiles = {
      for (final record in remote)
        if (record.entity == SyncEntity.profile.wireName && live(record))
          if (text(record, 'name') case final name?)
            name.trim().toLowerCase(): record.id,
    };
    final profileIds = <String, String>{};
    for (final profile in await store.liveProfiles()) {
      final match = remoteProfiles[profile.name.trim().toLowerCase()];
      if (match != null && match != profile.id) profileIds[profile.id] = match;
    }

    String playlistKey(String profileId, String url, String username) =>
        '$profileId|${url.trim().toLowerCase()}|${username.trim()}';
    final remotePlaylists = {
      for (final record in remote)
        if (record.entity == SyncEntity.playlist.wireName && live(record))
          playlistKey(
            text(record, 'profileId') ?? '',
            text(record, 'serverUrl') ?? '',
            text(record, 'username') ?? '',
          ): record.id,
    };
    final playlistIds = <String, String>{};
    for (final playlist in await store.livePlaylists()) {
      final profileId = profileIds[playlist.profileId] ?? playlist.profileId;
      final match =
          remotePlaylists[playlistKey(
            profileId,
            playlist.serverUrl,
            playlist.username,
          )];
      if (match != null && match != playlist.id) {
        playlistIds[playlist.id] = match;
      }
    }

    await store.renameIds(profiles: profileIds, playlists: playlistIds);
    for (final MapEntry(key: from, value: to) in playlistIds.entries) {
      final password = await credentials.readPassword(from);
      if (password != null) {
        await credentials.writePassword(to, password);
        await credentials.deletePassword(from);
        await store.markPasswordChanged(to);
      }
    }
    return profileIds;
  }
}
