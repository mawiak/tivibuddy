import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

import '../../features/live_tv/data/live_tv_tables.dart';
import '../../features/movies/data/movies_tables.dart';
import '../../features/playlists/data/playlists_table.dart';
import '../../features/playlists/domain/playlist.dart';
import '../../features/profiles/data/profiles_table.dart';
import '../../features/series/data/series_tables.dart';
import '../../features/settings/data/device_settings_table.dart';
import '../../features/settings/data/profile_settings_table.dart';
import '../../features/sync/data/sync_schema.dart';
import '../../features/sync/data/sync_tables.dart';

part 'app_database.g.dart';

/// Local SQLite database. It is the single source of truth for the UI
/// (DATA-3). Feature tables are defined in the data layer of their feature
/// and registered here.
@DriftDatabase(
  tables: [
    Profiles,
    Playlists,
    ProfileSettingEntries,
    DeviceSettingEntries,
    LiveCategories,
    LiveChannels,
    CatalogStates,
    EpgProgrammes,
    MovieCategories,
    Movies,
    MovieStates,
    SeriesCategories,
    SeriesItems,
    SeriesStates,
    EpisodeStates,
    SyncFields,
    SyncStateEntries,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _open());

  @override
  int get schemaVersion => 8;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
      await _createSyncTriggers();
    },
    onUpgrade: (migrator, from, to) async {
      if (from < 2) await migrator.createTable(playlists);
      if (from < 3) await migrator.createTable(profileSettingEntries);
      if (from < 4) {
        await migrator.createTable(liveCategories);
        await migrator.createTable(liveChannels);
        await migrator.createTable(catalogStates);
        await migrator.createIndex(liveChannelsByCategory);
        await migrator.createIndex(liveChannelsByNumber);
      }
      if (from < 5) await migrator.createTable(epgProgrammes);
      if (from < 6) {
        await migrator.createTable(movieCategories);
        await migrator.createTable(movies);
        await migrator.createTable(movieStates);
        await migrator.createIndex(moviesByCategory);
        await migrator.createIndex(moviesByPosition);
        await migrator.createIndex(movieStatesByMovie);
      }
      if (from < 7) {
        await migrator.createTable(seriesCategories);
        await migrator.createTable(seriesItems);
        await migrator.createTable(seriesStates);
        await migrator.createTable(episodeStates);
        await migrator.createIndex(seriesByCategory);
        await migrator.createIndex(seriesByPosition);
        await migrator.createIndex(seriesStatesBySeries);
        await migrator.createIndex(episodeStatesByEpisode);
      }
      if (from < 8) {
        await migrator.createTable(syncFields);
        await migrator.createTable(syncStateEntries);
        await _useContentIds();
        await _createSyncTriggers();
        for (final statement in syncSeedStatements()) {
          await customStatement(statement);
        }
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  Future<void> _createSyncTriggers() async {
    for (final statement in syncTriggerStatements()) {
      await customStatement(statement);
    }
  }

  /// Gives viewing states and profile settings the ids derived from their
  /// content, so devices that create the same record offline agree on it.
  Future<void> _useContentIds() async {
    Future<void> rewrite(String table, String Function(QueryRow) idOf) async {
      for (final row in await customSelect('SELECT * FROM $table').get()) {
        await customUpdate(
          'UPDATE $table SET id = ? WHERE id = ?',
          variables: [
            Variable.withString(idOf(row)),
            Variable.withString(row.read<String>('id')),
          ],
        );
      }
    }

    String text(QueryRow row, String column) => row.read<String>(column);
    int number(QueryRow row, String column) => row.read<int>(column);

    await rewrite(
      'movie_states',
      (r) => ContentIds.movieState(
        text(r, 'profile_id'),
        text(r, 'playlist_id'),
        number(r, 'stream_id'),
      ),
    );
    await rewrite(
      'series_states',
      (r) => ContentIds.seriesState(
        text(r, 'profile_id'),
        text(r, 'playlist_id'),
        number(r, 'series_id'),
      ),
    );
    await rewrite(
      'episode_states',
      (r) => ContentIds.episodeState(
        text(r, 'profile_id'),
        text(r, 'playlist_id'),
        number(r, 'episode_id'),
      ),
    );
    await rewrite(
      'profile_setting_entries',
      (r) => ContentIds.profileSetting(text(r, 'profile_id'), text(r, 'key')),
    );
  }

  static QueryExecutor _open() => driftDatabase(
    name: 'tivibuddy',
    web: DriftWebOptions(
      sqlite3Wasm: Uri.parse('sqlite3.wasm'),
      driftWorker: Uri.parse('drift_worker.js'),
    ),
  );
}

@Riverpod(keepAlive: true)
AppDatabase appDatabase(Ref ref) {
  final database = AppDatabase();
  ref.onDispose(database.close);
  return database;
}
