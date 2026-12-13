import 'dart:async';
import 'dart:math';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderSubscription;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/database/app_database.dart';
import '../../live_tv/data/live_tv_data_providers.dart';
import '../../movies/data/movie_data_providers.dart';
import '../../player/application/full_screen_playback.dart';
import '../../playlists/data/playlist_data_providers.dart';
import '../../profiles/application/profile_providers.dart';
import '../../series/data/series_data_providers.dart';
import '../data/sync_data_providers.dart';
import '../domain/sync_remote.dart';
import '../domain/sync_status.dart';
import 'sync_service.dart';

part 'sync_controller.g.dart';

@Riverpod(keepAlive: true)
SyncService syncService(Ref ref) => SyncService(
  store: ref.watch(localSyncStoreProvider),
  state: ref.watch(syncStateStoreProvider),
  secrets: ref.watch(syncSecretsProvider),
  credentials: ref.watch(credentialStoreProvider),
  remoteFor: ref.watch(syncRemoteFactoryProvider),
  clearPlaylistCache: (id) async {
    await ref.read(epgRepositoryProvider).deleteForPlaylist(id);
    await ref.read(movieRepositoryProvider).deleteForPlaylist(id);
    await ref.read(seriesRepositoryProvider).deleteForPlaylist(id);
    await ref.read(liveTvRepositoryProvider).deleteForPlaylist(id);
  },
);

/// Decides when the device syncs (see `docs/sync.md`): after start, when
/// the app comes back, shortly after local changes (at most every 30 s
/// while a video plays), when a player closes or the app goes to the
/// background, when the network returns and every five minutes. Failed
/// syncs are retried with a growing pause.
@Riverpod(keepAlive: true)
class SyncController extends _$SyncController {
  static const _afterChange = Duration(seconds: 2);
  static const _whilePlaying = Duration(seconds: 30);
  static const _period = Duration(minutes: 5);
  static const _freshPull = Duration(seconds: 10);
  static const _retries = [
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(minutes: 1),
    Duration(minutes: 5),
  ];

  SyncService get _service => ref.read(syncServiceProvider);

  Timer? _periodic;
  Timer? _scheduled;
  DateTime? _scheduledAt;
  AppLifecycleListener? _lifecycle;
  StreamSubscription<Object?>? _changes;
  StreamSubscription<Object?>? _network;
  ProviderSubscription<bool>? _playback;
  Future<void>? _running;
  bool _again = false;
  int _failures = 0;
  DateTime? _lastPush;
  DateTime? _lastPull;

  @override
  SyncStatus build() {
    ref.onDispose(_stopTriggers);
    unawaited(_load());
    return SyncStatus.disabled;
  }

  Future<void> _load() async {
    final account = await _service.account();
    if (account == null) return;
    state = SyncStatus(
      account: account,
      lastSyncAt: await _service.lastSyncAt(),
    );
    _startTriggers();
    unawaited(syncNow());
  }

  /// Signs in to an existing household and syncs right away. Throws
  /// [SyncRemoteException] or [SyncUnreachableException].
  Future<void> signIn({
    required String serverUrl,
    required String username,
    required String password,
  }) async {
    await _service.signIn(
      serverUrl: serverUrl,
      username: username,
      password: password,
      deviceName: await ref.read(syncDeviceNameProvider.future),
    );
    await _started();
  }

  /// Creates a household on the server and syncs right away.
  Future<void> register({
    required String serverUrl,
    required String username,
    required String password,
    String? inviteCode,
  }) async {
    await _service.register(
      serverUrl: serverUrl,
      username: username,
      password: password,
      inviteCode: inviteCode,
      deviceName: await ref.read(syncDeviceNameProvider.future),
    );
    await _started();
  }

  Future<void> _started() async {
    state = SyncStatus(account: await _service.account());
    _failures = 0;
    _startTriggers();
    await syncNow();
  }

  /// Stops syncing; the data stays on the device (SYNC-3).
  Future<void> signOut() async {
    _stopTriggers();
    await _running;
    await _service.signOut();
    state = SyncStatus.disabled;
  }

  /// Syncs now; a call while a sync runs makes it run once more.
  Future<void> syncNow({bool pullOnly = false}) {
    if (!state.enabled) return Future.value();
    final running = _running;
    if (running != null) {
      if (!pullOnly) _again = true;
      return running;
    }
    _scheduled?.cancel();
    _scheduled = null;
    return _running = _run(pullOnly).whenComplete(() => _running = null);
  }

  /// Brings the viewing state up to date before something is played, so
  /// the resume position from another device is shown. Cheap when the last
  /// pull was a moment ago.
  void refreshBeforePlayback() {
    final last = _lastPull;
    if (last != null && DateTime.now().difference(last) < _freshPull) return;
    unawaited(syncNow(pullOnly: true));
  }

  Future<void> _run(bool pullOnly) async {
    do {
      _again = false;
      state = state.copyWith(syncing: true);
      final watch = Stopwatch()..start();
      try {
        final outcome = await _service.sync(pullOnly: pullOnly);
        _lastPull = DateTime.now();
        if (!pullOnly) _lastPush = _lastPull;
        _failures = 0;
        debugPrint(
          'sync ok: ${outcome.pulled} in, ${outcome.pushed} out, '
          '${watch.elapsedMilliseconds} ms',
        );
        _followRenamedProfile(outcome.renamedProfiles);
        state = state.copyWith(
          syncing: false,
          lastSyncAt: await _service.lastSyncAt(),
          clearProblem: true,
        );
      } on SyncUnreachableException catch (error) {
        debugPrint('sync offline: $error');
        state = state.copyWith(syncing: false, problem: SyncProblem.offline);
        _retryLater();
        return;
      } on SyncRemoteException catch (error) {
        debugPrint('sync refused: $error');
        if (error.isUnauthorized) {
          _stopTriggers();
          state = state.copyWith(
            syncing: false,
            problem: SyncProblem.signedOut,
          );
        } else {
          state = state.copyWith(syncing: false, problem: SyncProblem.server);
          _retryLater();
        }
        return;
      } on Object catch (error, stack) {
        debugPrint('sync failed: $error\n$stack');
        state = state.copyWith(syncing: false, problem: SyncProblem.server);
        _retryLater();
        return;
      }
      pullOnly = false;
    } while (_again);
  }

  void _followRenamedProfile(Map<String, String> renamed) {
    final active = ref.read(activeProfileIdProvider);
    final now = renamed[active];
    if (now != null) ref.read(activeProfileIdProvider.notifier).activate(now);
  }

  void _retryLater() {
    final pause = _retries[min(_failures, _retries.length - 1)];
    _failures++;
    _schedule(pause);
  }

  void _schedule(Duration delay) {
    final at = DateTime.now().add(delay);
    final current = _scheduledAt;
    if (_scheduled != null && current != null && current.isBefore(at)) return;
    _scheduled?.cancel();
    _scheduledAt = at;
    _scheduled = Timer(delay, () {
      _scheduled = null;
      unawaited(_syncIfPending());
    });
  }

  /// Change triggers only send when there is something to send; pulled
  /// records written to the database also report table changes.
  Future<void> _syncIfPending() async {
    if (state.problem == SyncProblem.offline ||
        await ref.read(localSyncStoreProvider).hasPending()) {
      await syncNow();
    }
  }

  void _onLocalChange() {
    var delay = _afterChange;
    if (ref.read(fullScreenPlaybackProvider)) {
      // Progress is saved every few seconds while playing; send it every
      // 30 s, so a power cut loses little, and fully when the player closes.
      final last = _lastPush;
      if (last != null) {
        final wait = last.add(_whilePlaying).difference(DateTime.now());
        if (wait > delay) delay = wait;
      }
    }
    _schedule(delay);
  }

  void _startTriggers() {
    _stopTriggers();
    final db = ref.read(appDatabaseProvider);
    _changes = db
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            db.profiles,
            db.playlists,
            db.profileSettingEntries,
            db.movieStates,
            db.seriesStates,
            db.episodeStates,
          ]),
        )
        .listen((_) => _onLocalChange());
    _periodic = Timer.periodic(_period, (_) => unawaited(syncNow()));
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(syncNow()),
      // Leaving the app: send what is left, the next device may start now.
      onHide: () => unawaited(_syncIfPending()),
    );
    _playback = ref.listen(fullScreenPlaybackProvider, (_, playing) {
      if (!playing) _schedule(_afterChange);
    });
    _network = ref.read(networkChangesProvider)().listen(
      (online) {
        if (online && state.problem == SyncProblem.offline) {
          unawaited(syncNow());
        }
      },
      // Platforms without the plugin still retry with the backoff.
      onError: (Object error) => debugPrint('sync network watch: $error'),
    );
  }

  void _stopTriggers() {
    _scheduled?.cancel();
    _scheduled = null;
    _periodic?.cancel();
    _periodic = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    unawaited(_changes?.cancel());
    _changes = null;
    unawaited(_network?.cancel());
    _network = null;
    _playback?.close();
    _playback = null;
  }
}
