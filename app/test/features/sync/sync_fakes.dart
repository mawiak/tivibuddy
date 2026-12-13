import 'dart:convert';

import 'package:drift/native.dart';
import 'package:tivibuddy/core/database/app_database.dart';
import 'package:tivibuddy/features/movies/data/drift_movie_repository.dart';
import 'package:tivibuddy/features/playlists/data/drift_playlist_repository.dart';
import 'package:tivibuddy/features/profiles/data/drift_profile_repository.dart';
import 'package:tivibuddy/features/series/data/drift_series_repository.dart';
import 'package:tivibuddy/features/sync/application/sync_service.dart';
import 'package:tivibuddy/features/sync/data/local_sync_store.dart';
import 'package:tivibuddy/features/sync/data/sync_state_store.dart';
import 'package:tivibuddy/features/sync/domain/sync_remote.dart';
import 'package:tivibuddy/features/sync/domain/sync_secrets.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

import '../../helpers/fake_credential_store.dart';

/// The sync server in memory, with the same merge rule as `server/`.
class FakeSyncServer {
  final _households = <String, _Household>{};
  final _sessions = <String, String>{};
  var _tokens = 0;

  /// While true, every call fails as if the network were down.
  bool offline = false;

  /// Records of [username] by id, as stored on the server.
  Map<String, SyncRecord> recordsOf(String username) => {
    for (final MapEntry(:key, :value) in _households[username]!.records.entries)
      key.$2: SyncRecord(entity: key.$1, id: key.$2, fields: value.fields),
  };

  /// Signs every device of [username] out, as a reset does.
  void signOutAll(String username) =>
      _sessions.removeWhere((_, user) => user == username);

  SyncRemote remote() => _FakeRemote(this);
}

class _Household {
  _Household(this.salt, this.authKey, this.wrappedDataKey);

  final String salt;
  final String authKey;
  final String wrappedDataKey;
  final records =
      <(String, String), ({Map<String, SyncField> fields, int seq})>{};
  var seq = 0;
}

class _FakeRemote implements SyncRemote {
  _FakeRemote(this._server);

  final FakeSyncServer _server;

  @override
  String? token;

  void _check() {
    if (_server.offline) {
      throw const SyncUnreachableException('offline');
    }
  }

  _Household _session() {
    _check();
    final user = _server._sessions[token];
    if (user == null) throw const SyncRemoteException(401, 'unauthorized');
    return _server._households[user]!;
  }

  SessionResponse _newSession(String username) {
    final token = 'token-${_server._tokens++}';
    _server._sessions[token] = username;
    return SessionResponse(
      token: token,
      deviceId: token,
      wrappedDataKey: _server._households[username]!.wrappedDataKey,
    );
  }

  @override
  Future<ServerInfo> info() async {
    _check();
    return ServerInfo(
      version: 'fake',
      registration: RegistrationMode.open,
      serverTime: DateTime.now().millisecondsSinceEpoch,
    );
  }

  @override
  Future<PreloginResponse> prelogin(PreloginRequest request) async {
    _check();
    final household = _server._households[request.username];
    return PreloginResponse(
      salt: household?.salt ?? base64Encode(List.filled(16, 1)),
      kdf: const KdfParams(),
    );
  }

  @override
  Future<SessionResponse> register(RegisterRequest request) async {
    _check();
    if (_server._households.containsKey(request.username)) {
      throw const SyncRemoteException(409, 'username_taken');
    }
    _server._households[request.username] = _Household(
      request.salt,
      request.authKey,
      request.wrappedDataKey,
    );
    return _newSession(request.username);
  }

  @override
  Future<SessionResponse> login(LoginRequest request) async {
    _check();
    final household = _server._households[request.username];
    if (household == null || household.authKey != request.authKey) {
      throw const SyncRemoteException(401, 'invalid_credentials');
    }
    return _newSession(request.username);
  }

  @override
  Future<void> logout() async => _server._sessions.remove(token);

  @override
  Future<PushResponse> push(PushRequest request) async {
    final household = _session();
    for (final record in request.records) {
      final key = (record.entity, record.id);
      final current = household.records[key];
      final merged = mergeFields(current?.fields ?? const {}, record.fields);
      if (merged.hasChanges) {
        household.records[key] = (fields: merged.fields, seq: ++household.seq);
      }
    }
    return PushResponse(serverTime: DateTime.now().millisecondsSinceEpoch);
  }

  @override
  Future<PullResponse> pull({required int since, int limit = 500}) async {
    final household = _session();
    final changed =
        household.records.entries.where((e) => e.value.seq > since).toList()
          ..sort((a, b) => a.value.seq.compareTo(b.value.seq));
    final page = changed.take(limit).toList();
    return PullResponse(
      records: [
        for (final entry in page)
          SyncRecord(
            entity: entry.key.$1,
            id: entry.key.$2,
            fields: entry.value.fields,
          ),
      ],
      cursor: page.isEmpty ? since : page.last.value.seq,
      hasMore: changed.length > limit,
      serverTime: DateTime.now().millisecondsSinceEpoch,
    );
  }

  @override
  Future<List<DeviceInfo>> devices() async => const [];

  @override
  Future<void> removeDevice(String id) async {}
}

class FakeSyncSecrets implements SyncSecrets {
  String? token;
  String? dataKey;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<String?> readDataKey() async => dataKey;

  @override
  Future<void> write({required String token, required String dataKey}) async {
    this.token = token;
    this.dataKey = dataKey;
  }

  @override
  Future<void> clear() async => token = dataKey = null;
}

/// A device with its own database, the real repositories and the sync
/// service against a [FakeSyncServer].
class TestDevice {
  TestDevice(
    this.server,
    this.name, {
    SyncRemote Function(String url)? remoteFor,
    this.username = 'home',
  }) : db = AppDatabase(NativeDatabase.memory()) {
    profiles = DriftProfileRepository(db);
    playlists = DriftPlaylistRepository(db);
    movies = DriftMovieRepository(db);
    series = DriftSeriesRepository(db);
    store = LocalSyncStore(db);
    sync = SyncService(
      store: store,
      state: SyncStateStore(db),
      secrets: secrets,
      credentials: credentials,
      remoteFor: remoteFor ?? (_) => server!.remote(),
      clearPlaylistCache: (id) async => clearedCaches.add(id),
      deriveKeys: _fastKeys,
    );
  }

  final FakeSyncServer? server;
  final String name;
  final String username;
  final AppDatabase db;
  final secrets = FakeSyncSecrets();
  final credentials = FakeCredentialStore();
  final clearedCaches = <String>[];
  late final DriftProfileRepository profiles;
  late final DriftPlaylistRepository playlists;
  late final DriftMovieRepository movies;
  late final DriftSeriesRepository series;
  late final LocalSyncStore store;
  late final SyncService sync;

  /// Argon2id with the defaults takes a while; the tests need the same
  /// keys for the same password, not the strength.
  static Future<({List<int> auth, List<int> encryption})> _fastKeys(
    String password,
    List<int> salt,
    KdfParams params,
  ) async {
    final keys = await AccountKeys.derive(
      password: password,
      salt: salt,
      params: const KdfParams(memoryKib: 64, iterations: 1),
    );
    return (
      auth: keys.authKey.toList(),
      encryption: await keys.encryptionKey.extractBytes(),
    );
  }

  Future<void> register({String serverUrl = 'http://server'}) => sync.register(
    serverUrl: serverUrl,
    username: username,
    password: 'secret',
    deviceName: name,
  );

  Future<void> signIn({
    String password = 'secret',
    String serverUrl = 'http://server',
  }) => sync.signIn(
    serverUrl: serverUrl,
    username: username,
    password: password,
    deviceName: name,
  );

  Future<void> close() => db.close();
}

/// Lets SQLite's clock move on, so the next change has a later time.
Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 3));
