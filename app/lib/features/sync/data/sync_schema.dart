import 'package:tivibuddy_sync/tivibuddy_sync.dart';

/// How a synchronized field is stored locally.
enum SyncColumnKind { text, integer, boolean, dateTime, blob }

/// A synchronized local table: its entity, table name and fields. Column
/// names are the field names in snake case, as drift names them.
final class SyncTableSpec {
  const SyncTableSpec(
    this.entity,
    this.table,
    this.columns, {
    this.virtualFields = const {},
  });

  final SyncEntity entity;
  final String table;

  /// Fields stored in columns of [table].
  final Map<String, SyncColumnKind> columns;

  /// Fields stored elsewhere (the playlist password in secure storage).
  final Set<String> virtualFields;

  /// All synchronized fields.
  Set<String> get fields => {...columns.keys, ...virtualFields};

  static String columnOf(String field) => field.replaceAllMapped(
    RegExp('[A-Z]'),
    (match) => '_${match[0]!.toLowerCase()}',
  );
}

const _text = SyncColumnKind.text;
const _int = SyncColumnKind.integer;
const _bool = SyncColumnKind.boolean;
const _date = SyncColumnKind.dateTime;

/// Synchronized tables, parents before children (foreign keys).
const syncTables = <SyncTableSpec>[
  SyncTableSpec(SyncEntity.profile, 'profiles', {
    'name': _text,
    'avatarPreset': _int,
    'avatarImage': SyncColumnKind.blob,
    'pinHash': _text,
    'sortOrder': _int,
    'deleted': _bool,
  }),
  SyncTableSpec(
    SyncEntity.playlist,
    'playlists',
    {
      'profileId': _text,
      'type': _text,
      'name': _text,
      'serverUrl': _text,
      'username': _text,
      'sortOrder': _int,
      'deleted': _bool,
    },
    virtualFields: {'password'},
  ),
  SyncTableSpec(SyncEntity.profileSetting, 'profile_setting_entries', {
    'profileId': _text,
    'key': _text,
    'value': _text,
    'deleted': _bool,
  }),
  SyncTableSpec(SyncEntity.movieState, 'movie_states', {
    'profileId': _text,
    'playlistId': _text,
    'streamId': _int,
    'positionSeconds': _int,
    'durationSeconds': _int,
    'watched': _bool,
    'favorite': _bool,
    'lastWatchedAt': _date,
    'deleted': _bool,
  }),
  SyncTableSpec(SyncEntity.seriesState, 'series_states', {
    'profileId': _text,
    'playlistId': _text,
    'seriesId': _int,
    'favorite': _bool,
    'lastEpisodeId': _int,
    'lastWatchedAt': _date,
    'deleted': _bool,
  }),
  SyncTableSpec(SyncEntity.episodeState, 'episode_states', {
    'profileId': _text,
    'playlistId': _text,
    'seriesId': _int,
    'episodeId': _int,
    'positionSeconds': _int,
    'durationSeconds': _int,
    'watched': _bool,
    'deleted': _bool,
  }),
];

SyncTableSpec? syncTableFor(String entity) {
  for (final spec in syncTables) {
    if (spec.entity.wireName == entity) return spec;
  }
  return null;
}

/// Milliseconds since the epoch of SQLite's current time.
const _nowMillis =
    "CAST(round((julianday('now') - 2440587.5) * 86400000) AS INTEGER)";

const _upsert =
    'ON CONFLICT (entity, record_id, field) DO UPDATE SET '
    'changed_at = excluded.changed_at, stamp = NULL, pending = 1';

/// Statements that (re)create the change triggers of all synchronized
/// tables. Run them again whenever [syncTables] changes.
List<String> syncTriggerStatements() => [
  for (final spec in syncTables) ...[
    'DROP TRIGGER IF EXISTS sync_${spec.table}_insert',
    'DROP TRIGGER IF EXISTS sync_${spec.table}_update',
    'CREATE TRIGGER sync_${spec.table}_insert AFTER INSERT ON ${spec.table} '
        'BEGIN INSERT INTO sync_fields '
        '(entity, record_id, field, changed_at, stamp, pending) VALUES '
        '${[for (final field in spec.columns.keys) "('${spec.entity.wireName}', NEW.id, '$field', $_nowMillis, NULL, 1)"].join(', ')} '
        '$_upsert; END',
    'CREATE TRIGGER sync_${spec.table}_update AFTER UPDATE ON ${spec.table} '
        'BEGIN INSERT INTO sync_fields '
        '(entity, record_id, field, changed_at, stamp, pending) '
        "SELECT '${spec.entity.wireName}', NEW.id, f, $_nowMillis, NULL, 1 "
        'FROM (${[for (final field in spec.columns.keys) "SELECT '$field' AS f WHERE NEW.${SyncTableSpec.columnOf(field)} IS NOT OLD.${SyncTableSpec.columnOf(field)}"].join(' UNION ALL ')}) '
        'WHERE true $_upsert; END',
  ],
];

/// Records the existing data as changed at its `updated_at` time, so it is
/// sent when the device signs in for the first time.
List<String> syncSeedStatements() => [
  for (final spec in syncTables)
    'INSERT OR IGNORE INTO sync_fields '
        '(entity, record_id, field, changed_at, stamp, pending) '
        "SELECT '${spec.entity.wireName}', t.id, f.name, "
        'CAST(round((julianday(t.updated_at) - 2440587.5) * 86400000) '
        'AS INTEGER), NULL, 1 FROM ${spec.table} t, '
        '(${[for (final field in spec.columns.keys) "SELECT '$field' AS name"].join(' UNION ALL ')}) f',
];
