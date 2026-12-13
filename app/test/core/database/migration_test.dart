import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tivibuddy/core/database/app_database.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('tivibuddy_db'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('upgrades a version 1 database and keeps its profiles', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final file = File('${dir.path}/app.sqlite');

    // Recreate the state of a version 1 installation: no playlists table.
    final v1 = AppDatabase(NativeDatabase(file));
    await v1.customStatement('''
INSERT INTO profiles (id, created_at, updated_at, name)
VALUES ('p1', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z', 'Anna')
''');
    await v1.customStatement('DROP TABLE playlists');
    await v1.customStatement('DROP TABLE profile_setting_entries');
    await v1.customStatement('DROP TABLE live_channels');
    await v1.customStatement('DROP TABLE live_categories');
    await v1.customStatement('DROP TABLE catalog_states');
    await v1.customStatement('DROP TABLE epg_programmes');
    await v1.customStatement('DROP TABLE movie_states');
    await v1.customStatement('DROP TABLE movies');
    await v1.customStatement('DROP TABLE movie_categories');
    await v1.customStatement('DROP TABLE episode_states');
    await v1.customStatement('DROP TABLE series_states');
    await v1.customStatement('DROP TABLE series_items');
    await v1.customStatement('DROP TABLE series_categories');
    await v1.customStatement('DROP TABLE sync_fields');
    await v1.customStatement('DROP TABLE sync_state_entries');
    await v1.customStatement('PRAGMA user_version = 1');
    await v1.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);

    expect(await upgraded.select(upgraded.playlists).get(), isEmpty);
    expect(
      await upgraded.select(upgraded.profileSettingEntries).get(),
      isEmpty,
    );
    expect(await upgraded.select(upgraded.liveChannels).get(), isEmpty);
    expect(await upgraded.select(upgraded.movies).get(), isEmpty);
    expect(await upgraded.select(upgraded.movieStates).get(), isEmpty);
    final profiles = await upgraded.select(upgraded.profiles).get();
    expect(profiles.single.name, 'Anna');
  });

  test('version 8 gives states content ids and records existing data for '
      'the first sync', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final file = File('${dir.path}/app.sqlite');

    const at = '2026-03-01T10:00:00.000Z';
    final v7 = AppDatabase(NativeDatabase(file));
    for (final trigger
        in await v7
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'trigger'",
            )
            .get()) {
      await v7.customStatement('DROP TRIGGER ${trigger.read<String>('name')}');
    }
    await v7.customStatement('DROP TABLE sync_fields');
    await v7.customStatement('DROP TABLE sync_state_entries');
    await v7.customStatement('''
INSERT INTO profiles (id, created_at, updated_at, name)
VALUES ('p1', '$at', '$at', 'Anna');
INSERT INTO playlists (id, created_at, updated_at, profile_id, type, name,
  server_url, username) VALUES ('l1', '$at', '$at', 'p1', 'xtream', 'Home',
  'http://x', 'u');
INSERT INTO movie_states (id, created_at, updated_at, profile_id,
  playlist_id, stream_id, position_seconds)
VALUES ('random-uuid', '$at', '$at', 'p1', 'l1', 42, 600);
INSERT INTO profile_setting_entries (id, created_at, updated_at, profile_id,
  key, value) VALUES ('p1/language', '$at', '$at', 'p1', 'language', 'de');
PRAGMA user_version = 7;
''');
    await v7.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);

    final state = await upgraded.select(upgraded.movieStates).getSingle();
    expect(state.id, ContentIds.movieState('p1', 'l1', 42));
    expect(state.positionSeconds, 600);
    final setting = await upgraded
        .select(upgraded.profileSettingEntries)
        .getSingle();
    expect(setting.id, ContentIds.profileSetting('p1', 'language'));

    final fields = await upgraded.select(upgraded.syncFields).get();
    final positions = fields.where((f) => f.field == 'positionSeconds');
    expect(positions.single.recordId, state.id);
    expect(fields.every((f) => f.pending && f.stamp == null), isTrue);
    expect(fields.map((f) => f.changedAt).toSet(), {
      DateTime.parse(at).millisecondsSinceEpoch,
    });
    expect(
      fields.where((f) => f.entity == 'profile').map((f) => f.field).toSet(),
      {
        'name',
        'avatarPreset',
        'avatarImage',
        'pinHash',
        'sortOrder',
        'deleted',
      },
    );

    // Changes after the upgrade are recorded by the triggers.
    await upgraded.customStatement(
      "UPDATE profiles SET name = 'Anne' WHERE id = 'p1'",
    );
    final name =
        await (upgraded.select(upgraded.syncFields)
              ..where((f) => f.recordId.equals('p1') & f.field.equals('name')))
            .getSingle();
    expect(
      name.changedAt,
      greaterThan(DateTime.parse(at).millisecondsSinceEpoch),
    );
  });
}
