import 'package:flutter_test/flutter_test.dart';
import 'package:tivibuddy/features/movies/domain/movie.dart';
import 'package:tivibuddy/features/playlists/domain/playlist.dart';
import 'package:tivibuddy/features/profiles/domain/profile.dart';
import 'package:tivibuddy/features/series/domain/series.dart';
import 'package:tivibuddy/features/sync/domain/sync_remote.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

import 'sync_fakes.dart';

void main() {
  late FakeSyncServer server;
  late TestDevice tvA;
  late TestDevice tvB;

  setUp(() {
    server = FakeSyncServer();
    tvA = TestDevice(server, 'TV A');
    tvB = TestDevice(server, 'TV B');
  });
  tearDown(() async {
    await tvA.close();
    await tvB.close();
  });

  Future<({String profile, String playlist})> setUpHousehold(
    TestDevice device,
  ) async {
    final profile = await device.profiles.create(
      name: 'Anna',
      avatar: const PresetAvatar(3),
    );
    final playlist = await device.playlists.create(
      profileId: profile.id,
      type: PlaylistType.xtream,
      name: 'Home',
      serverUrl: 'http://iptv.example',
      username: 'anna',
    );
    await device.credentials.writePassword(playlist.id, 'iptv-password');
    return (profile: profile.id, playlist: playlist.id);
  }

  test(
    'without an account nothing is sent and nothing fails (SYNC-1)',
    () async {
      await setUpHousehold(tvA);
      await tvA.sync.sync();
      expect(await tvA.sync.account(), isNull);
    },
  );

  test(
    'a second device gets profiles, playlists, passwords and progress',
    () async {
      final ids = await setUpHousehold(tvA);
      await tvA.movies.saveState(
        ids.profile,
        ids.playlist,
        42,
        const MovieState(position: Duration(minutes: 10)),
      );
      await tvA.register();
      await tvA.sync.sync();

      await tvB.signIn();
      await tvB.sync.sync();

      final profile = await tvB.profiles.findById(ids.profile);
      expect(profile!.name, 'Anna');
      expect(profile.avatar, const PresetAvatar(3));
      final playlist = await tvB.playlists.findById(ids.playlist);
      expect(playlist!.username, 'anna');
      expect(tvB.credentials.passwords[ids.playlist], 'iptv-password');
      final state = await tvB.movies.getState(ids.profile, ids.playlist, 42);
      expect(state.position, const Duration(minutes: 10));
    },
  );

  test('pulled records reach the queries the UI watches', () async {
    final ids = await setUpHousehold(tvA);
    await tvA.register();
    await tvA.sync.sync();

    final shown = <List<String>>[];
    final subscription = tvB.profiles.watchAll().listen(
      (profiles) => shown.add([for (final p in profiles) p.name]),
    );
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    expect(shown.last, isEmpty);

    await tvB.signIn();
    await tvB.sync.sync();
    await pumpEventQueue();
    expect(shown.last, ['Anna'], reason: 'the welcome screen must move on');
    expect(ids.profile, isNotEmpty);
  });

  test('the server never sees a playlist password', () async {
    final ids = await setUpHousehold(tvA);
    await tvA.register();
    await tvA.sync.sync();
    final sealed = server.recordsOf('home')[ids.playlist]!.fields['password']!;
    expect(sealed.value, isA<String>());
    expect(sealed.value, isNot(contains('iptv-password')));
  });

  test('episodes watched offline on two devices: both stay watched and the '
      'series continues with the one watched last', () async {
    final ids = await setUpHousehold(tvA);
    await tvA.register();
    await tvA.sync.sync();
    await tvB.signIn();
    await tvB.sync.sync();

    server.offline = true;
    await tvA.series.saveEpisodeState(
      ids.profile,
      ids.playlist,
      7,
      1,
      const EpisodeState(watched: true),
    );
    await tick();
    await tvB.series.saveEpisodeState(
      ids.profile,
      ids.playlist,
      7,
      2,
      const EpisodeState(position: Duration(minutes: 5)),
    );
    await expectLater(
      tvA.sync.sync(),
      throwsA(isA<SyncUnreachableException>()),
    );
    server.offline = false;

    // B watched later but syncs first.
    await tvB.sync.sync();
    await tvA.sync.sync();
    await tvB.sync.sync();

    for (final device in [tvA, tvB]) {
      final episodes = await device.db.select(device.db.episodeStates).get();
      final byEpisode = {for (final e in episodes) e.episodeId: e};
      expect(byEpisode[1]!.watched, isTrue, reason: device.name);
      expect(byEpisode[2]!.positionSeconds, 300, reason: device.name);
      final series = await device.db.select(device.db.seriesStates).getSingle();
      expect(series.lastEpisodeId, 2, reason: device.name);
    }
  });

  test('the same field on two devices: the later change wins everywhere, '
      'other fields stay', () async {
    final ids = await setUpHousehold(tvA);
    await tvA.register();
    await tvA.sync.sync();
    await tvB.signIn();
    await tvB.sync.sync();

    await tvA.playlists.update(
      ids.playlist,
      name: 'Living room',
      serverUrl: 'http://iptv.example',
      username: 'alice',
    );
    await tick();
    await tvB.playlists.update(
      ids.playlist,
      name: 'Home',
      serverUrl: 'http://iptv.example',
      username: 'bob',
    );
    await tvB.sync.sync();
    await tvA.sync.sync();
    await tvB.sync.sync();

    for (final device in [tvA, tvB]) {
      final playlist = await device.playlists.findById(ids.playlist);
      expect(playlist!.username, 'bob', reason: device.name);
      expect(playlist.name, 'Living room', reason: device.name);
    }
  });

  test('first sign-in merges profiles by name and playlists by server and '
      'user (SYNC-10)', () async {
    final a = await setUpHousehold(tvA);
    await tvA.movies.saveState(
      a.profile,
      a.playlist,
      1,
      const MovieState(position: Duration(minutes: 1)),
    );
    await tvA.register();
    await tvA.sync.sync();

    // B was used on its own before: same profile name in other case, the
    // same playlist, progress of its own.
    final profile = await tvB.profiles.create(
      name: 'anna',
      avatar: const PresetAvatar(0),
    );
    final playlist = await tvB.playlists.create(
      profileId: profile.id,
      type: PlaylistType.xtream,
      name: 'Mine',
      serverUrl: 'http://IPTV.example',
      username: 'anna',
    );
    await tvB.credentials.writePassword(playlist.id, 'iptv-password');
    await tick();
    await tvB.movies.saveState(
      profile.id,
      playlist.id,
      1,
      const MovieState(position: Duration(minutes: 30)),
    );
    await tvB.movies.saveState(
      profile.id,
      playlist.id,
      2,
      const MovieState(watched: true),
    );
    await tvB.db.customStatement(
      'INSERT INTO device_setting_entries (key, value) '
      "VALUES ('startup.defaultProfileId', '${profile.id}')",
    );

    await tvB.signIn();
    await tvB.sync.sync();
    await tvA.sync.sync();

    for (final device in [tvA, tvB]) {
      final profiles = await device.profiles.getAll();
      expect(profiles.map((p) => p.id), [a.profile], reason: device.name);
      final playlists = await device.playlists.getForProfile(a.profile);
      expect(playlists.map((p) => p.id), [a.playlist], reason: device.name);
      expect(
        (await device.movies.getState(a.profile, a.playlist, 1)).position,
        const Duration(minutes: 30),
        reason: '${device.name}: B watched further, later',
      );
      expect(
        (await device.movies.getState(a.profile, a.playlist, 2)).watched,
        isTrue,
        reason: device.name,
      );
    }
    expect(tvB.credentials.passwords.keys, [a.playlist]);
    final start = await tvB.db
        .customSelect(
          'SELECT value FROM device_setting_entries '
          "WHERE key = 'startup.defaultProfileId'",
        )
        .getSingle();
    expect(start.read<String>('value'), a.profile);
  });

  test('a playlist deleted on one device is removed on the other', () async {
    final ids = await setUpHousehold(tvA);
    await tvA.register();
    await tvA.sync.sync();
    await tvB.signIn();
    await tvB.sync.sync();
    expect(tvB.credentials.passwords, contains(ids.playlist));

    await tvA.playlists.delete(ids.playlist);
    await tvA.sync.sync();
    await tvB.sync.sync();

    expect(await tvB.playlists.findById(ids.playlist), isNull);
    expect(tvB.credentials.passwords, isNot(contains(ids.playlist)));
    expect(tvB.clearedCaches, [ids.playlist]);
  });

  test('changes made offline wait in the outbox', () async {
    final ids = await setUpHousehold(tvA);
    await tvA.register();
    await tvA.sync.sync();

    server.offline = true;
    await tvA.movies.saveState(
      ids.profile,
      ids.playlist,
      9,
      const MovieState(favorite: true),
    );
    await expectLater(
      tvA.sync.sync(),
      throwsA(isA<SyncUnreachableException>()),
    );
    expect(await tvA.store.hasPending(), isTrue);

    server.offline = false;
    await tvA.sync.sync();
    expect(await tvA.store.hasPending(), isFalse);
    expect(
      server
          .recordsOf('home')[ContentIds.movieState(
            ids.profile,
            ids.playlist,
            9,
          )]!
          .fields['favorite']!
          .value,
      isTrue,
    );
  });

  test(
    'a device signed out on the server forgets its token, keeps its data',
    () async {
      await setUpHousehold(tvA);
      await tvA.register();
      await tvA.sync.sync();
      server.signOutAll('home');

      await expectLater(
        tvA.sync.sync(),
        throwsA(
          isA<SyncRemoteException>().having(
            (e) => e.isUnauthorized,
            '401',
            true,
          ),
        ),
      );
      expect(tvA.secrets.token, isNull);
      expect(await tvA.profiles.getAll(), hasLength(1));
    },
  );

  test('pulled changes are not sent back as own changes', () async {
    await setUpHousehold(tvA);
    await tvA.register();
    await tvA.sync.sync();
    await tvB.signIn();
    await tvB.sync.sync();
    expect(await tvB.store.hasPending(), isFalse);
    final pending = await (tvB.db.select(
      tvB.db.syncFields,
    )..where((f) => f.pending.equals(true))).get();
    expect(pending, isEmpty);
  });
}
