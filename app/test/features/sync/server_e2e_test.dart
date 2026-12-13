@Tags(['server'])
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tivibuddy/features/movies/domain/movie.dart';
import 'package:tivibuddy/features/playlists/domain/playlist.dart';
import 'package:tivibuddy/features/profiles/domain/profile.dart';
import 'package:tivibuddy/features/series/domain/series.dart';
import 'package:tivibuddy/features/sync/data/http_sync_remote.dart';

import 'sync_fakes.dart';

/// The app's sync against a real server (`server/`, registration open):
/// `SYNC_TEST_SERVER=http://localhost:8080 flutter test --tags server`.
void main() {
  final url = Platform.environment['SYNC_TEST_SERVER'];
  if (url == null) {
    test('app against the sync server', () {}, skip: 'Set SYNC_TEST_SERVER');
    return;
  }

  test('two devices keep a household equal through the real server', () async {
    final username = 'e2e-${Random().nextInt(1 << 32)}';
    TestDevice device(String name) => TestDevice(
      null,
      name,
      username: username,
      remoteFor: HttpSyncRemote.new,
    );
    final tvA = device('TV A');
    final tvB = device('TV B');
    addTearDown(tvA.close);
    addTearDown(tvB.close);

    final profile = await tvA.profiles.create(
      name: 'Anna',
      avatar: const PresetAvatar(2),
    );
    final playlist = await tvA.playlists.create(
      profileId: profile.id,
      type: PlaylistType.xtream,
      name: 'Home',
      serverUrl: 'http://iptv.example',
      username: 'anna',
    );
    await tvA.credentials.writePassword(playlist.id, 'iptv-password');
    await tvA.movies.saveState(
      profile.id,
      playlist.id,
      42,
      const MovieState(position: Duration(minutes: 12)),
    );
    await tvA.register(serverUrl: url);
    await tvA.sync.sync();

    await tvB.signIn(serverUrl: url);
    await tvB.sync.sync();
    expect((await tvB.profiles.findById(profile.id))!.name, 'Anna');
    expect(tvB.credentials.passwords[playlist.id], 'iptv-password');
    expect(
      (await tvB.movies.getState(profile.id, playlist.id, 42)).position,
      const Duration(minutes: 12),
    );

    // Episodes watched on both, B later; A syncs last.
    await tvA.series.saveEpisodeState(
      profile.id,
      playlist.id,
      5,
      1,
      const EpisodeState(watched: true),
    );
    await tick();
    await tvB.series.saveEpisodeState(
      profile.id,
      playlist.id,
      5,
      2,
      const EpisodeState(position: Duration(minutes: 3)),
    );
    await tvB.sync.sync();
    await tvA.sync.sync();
    await tvB.sync.sync();
    for (final tv in [tvA, tvB]) {
      final episodes = {
        for (final e in await tv.db.select(tv.db.episodeStates).get())
          e.episodeId: e,
      };
      expect(episodes[1]!.watched, isTrue, reason: tv.name);
      expect(episodes[2]!.positionSeconds, 180, reason: tv.name);
      final series = await tv.db.select(tv.db.seriesStates).getSingle();
      expect(series.lastEpisodeId, 2, reason: tv.name);
    }
    expect(await tvA.store.hasPending(), isFalse);
    expect(await tvB.store.hasPending(), isFalse);
  });
}
