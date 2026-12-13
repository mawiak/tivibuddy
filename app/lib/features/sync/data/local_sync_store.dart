import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

import '../../../core/database/app_database.dart';
import 'sync_schema.dart';

/// Changes that pulled records made beyond the database rows.
final class AppliedChanges {
  const AppliedChanges({
    this.deletedPlaylists = const {},
    this.passwords = const {},
    this.applied = 0,
  });

  /// Playlists deleted on another device: their cache has to go.
  final Set<String> deletedPlaylists;

  /// Sealed passwords by playlist id, to be opened and stored securely.
  final Map<String, String> passwords;

  /// Number of records that changed anything.
  final int applied;
}

/// The sync side of the local database: stamps changes, reads the outbox,
/// merges pulled records and renames ids (see `docs/sync.md`).
class LocalSyncStore {
  LocalSyncStore(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  static final _order = {
    for (final (index, spec) in syncTables.indexed) spec.entity.wireName: index,
  };

  /// Gives every recorded change its stamp, in the order the changes
  /// happened.
  Future<void> stampChanges(HlcClock clock) => _db.transaction(() async {
    final rows =
        await (_db.select(_db.syncFields)
              ..where((f) => f.stamp.isNull())
              ..orderBy([(f) => OrderingTerm(expression: f.changedAt)]))
            .get();
    if (rows.isEmpty) return;
    await _db.batch((batch) {
      for (final row in rows) {
        batch.update(
          _db.syncFields,
          SyncFieldsCompanion(stamp: Value('${clock.stampAt(row.changedAt)}')),
          where: (f) =>
              f.entity.equals(row.entity) &
              f.recordId.equals(row.recordId) &
              f.field.equals(row.field) &
              f.stamp.isNull(),
        );
      }
    });
  });

  /// Whether stamped changes wait to be sent.
  Future<bool> hasPending() async {
    final row = await _db
        .customSelect(
          'SELECT 1 FROM sync_fields WHERE pending = 1 LIMIT 1',
          readsFrom: {_db.syncFields},
        )
        .getSingleOrNull();
    return row != null;
  }

  /// Marks the password of [playlistId] as changed, which the triggers
  /// cannot see (it lives in secure storage).
  Future<void> markPasswordChanged(String playlistId) => _db
      .into(_db.syncFields)
      .insertOnConflictUpdate(
        SyncFieldsCompanion.insert(
          entity: SyncEntity.playlist.wireName,
          recordId: playlistId,
          field: 'password',
          changedAt: _clock().millisecondsSinceEpoch,
          stamp: const Value(null),
          pending: const Value(true),
        ),
      );

  /// Up to [limit] records with their stamped pending fields and current
  /// values, parents first. [sealPassword] returns the encrypted password
  /// of a playlist, or null when there is none to send.
  Future<List<SyncRecord>> pendingRecords({
    required Future<String?> Function(String playlistId) sealPassword,
    int limit = SyncApi.maxBatch,
  }) async {
    final keys = await _db
        .customSelect(
          'SELECT entity, record_id FROM sync_fields '
          'WHERE pending = 1 AND stamp IS NOT NULL '
          'GROUP BY entity, record_id ORDER BY ${_orderSql('entity')} '
          'LIMIT ?',
          variables: [Variable.withInt(limit)],
          readsFrom: {_db.syncFields},
        )
        .get();
    final records = <SyncRecord>[];
    final dropped = <SyncFieldRow>[];
    for (final group in _groupByEntity(keys)) {
      final spec = syncTableFor(group.entity);
      final fields =
          await (_db.select(_db.syncFields)..where(
                (f) =>
                    f.entity.equals(group.entity) &
                    f.recordId.isIn(group.ids) &
                    f.pending.equals(true) &
                    f.stamp.isNotNull(),
              ))
              .get();
      final rows = spec == null
          ? const <String, Map<String, Object?>>{}
          : await _rows(spec, group.ids);
      final byRecord = <String, Map<String, SyncField>>{};
      for (final field in fields) {
        final row = rows[field.recordId];
        if (spec == null || row == null) {
          dropped.add(field);
          continue;
        }
        final Object? value;
        if (spec.virtualFields.contains(field.field)) {
          value = await sealPassword(field.recordId);
          if (value == null) {
            dropped.add(field);
            continue;
          }
        } else {
          final kind = spec.columns[field.field];
          if (kind == null) {
            dropped.add(field);
            continue;
          }
          value = _toWire(kind, row[SyncTableSpec.columnOf(field.field)]);
        }
        (byRecord[field.recordId] ??= {})[field.field] = SyncField(
          value,
          Hlc.parse(field.stamp!),
        );
      }
      for (final MapEntry(:key, :value) in byRecord.entries) {
        records.add(SyncRecord(entity: group.entity, id: key, fields: value));
      }
    }
    // Changes of rows that are gone or fields nobody knows: nothing to send.
    if (dropped.isNotEmpty) await _clearPending(dropped);
    return records;
  }

  /// The server stored [records]: their fields are no longer pending,
  /// unless they changed again in the meantime.
  Future<void> markSent(List<SyncRecord> records) => _db.batch((batch) {
    for (final record in records) {
      for (final MapEntry(key: field, value: value) in record.fields.entries) {
        batch.update(
          _db.syncFields,
          const SyncFieldsCompanion(pending: Value(false)),
          where: (f) =>
              f.entity.equals(record.entity) &
              f.recordId.equals(record.id) &
              f.field.equals(field) &
              f.stamp.equals('${value.stamp}'),
        );
      }
    }
  });

  /// Takes over stamps the server replaced (a clock far ahead).
  Future<void> applyRestamped(List<SyncRecord> records) => _db.batch((batch) {
    for (final record in records) {
      for (final MapEntry(key: field, :value) in record.fields.entries) {
        batch.update(
          _db.syncFields,
          SyncFieldsCompanion(stamp: Value('${value.stamp}')),
          where: (f) =>
              f.entity.equals(record.entity) &
              f.recordId.equals(record.id) &
              f.field.equals(field) &
              f.pending.equals(false),
        );
      }
    }
  });

  /// Merges pulled [records] field by field: a remote value is taken when
  /// its stamp is later than the local one (SYNC-7). Records of unknown
  /// entities (a newer app) are skipped.
  Future<AppliedChanges> applyRemote(List<SyncRecord> records) async {
    final sorted = [
      for (final record in records)
        if (syncTableFor(record.entity) != null) record,
    ]..sort((a, b) => _order[a.entity]!.compareTo(_order[b.entity]!));
    if (sorted.isEmpty) return const AppliedChanges();

    final deletedPlaylists = <String>{};
    final passwords = <String, String>{};
    var applied = 0;
    await _db.transaction(() async {
      final local = await _localStamps(sorted);
      for (final record in sorted) {
        final spec = syncTableFor(record.entity)!;
        final taken = <String, SyncField>{
          for (final MapEntry(key: name, :value) in record.fields.entries)
            if (spec.fields.contains(name) &&
                _isNewer(value.stamp, local[(record.entity, record.id, name)]))
              name: value,
        };
        if (taken.isEmpty) continue;
        if (!await _writeRow(spec, record, taken)) continue;
        applied++;
        await _db.batch((batch) {
          for (final MapEntry(key: name, :value) in taken.entries) {
            batch.insert(
              _db.syncFields,
              SyncFieldsCompanion.insert(
                entity: record.entity,
                recordId: record.id,
                field: name,
                changedAt: value.stamp.millis,
                stamp: Value('${value.stamp}'),
                pending: const Value(false),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
        if (spec.entity == SyncEntity.playlist) {
          if (taken['deleted']?.value == true) deletedPlaylists.add(record.id);
          final sealed = taken['password']?.value;
          if (sealed is String) passwords[record.id] = sealed;
        }
      }
    });
    // The rows were written with plain SQL; tell drift so the UI's queries
    // (profiles, playlists, progress) show them right away.
    if (applied > 0) {
      _markUpdated({
        'sync_fields',
        for (final record in sorted) syncTableFor(record.entity)!.table,
      });
    }
    return AppliedChanges(
      deletedPlaylists: deletedPlaylists,
      passwords: passwords,
      applied: applied,
    );
  }

  /// Renames local profiles and playlists to the ids of the server records
  /// they were merged with, in every table that refers to them, and derives
  /// the content ids again (first sign-in, SYNC-10).
  Future<void> renameIds({
    Map<String, String> profiles = const {},
    Map<String, String> playlists = const {},
  }) async {
    if (profiles.isEmpty && playlists.isEmpty) return;
    await _db.transaction(() async {
      await _db.customStatement('PRAGMA defer_foreign_keys = ON');
      final columns = await _referencingColumns();
      Future<void> rename(
        String entity,
        String table,
        String column,
        Map<String, String> ids,
      ) async {
        for (final MapEntry(key: from, value: to) in ids.entries) {
          await _db.customUpdate(
            'UPDATE $table SET id = ? WHERE id = ?',
            variables: [Variable.withString(to), Variable.withString(from)],
          );
          await _renameRecord(entity, from, to);
          for (final referencing in columns[column] ?? const <String>[]) {
            await _db.customUpdate(
              'UPDATE $referencing SET $column = ? WHERE $column = ?',
              variables: [Variable.withString(to), Variable.withString(from)],
            );
          }
        }
      }

      await rename('profile', 'profiles', 'profile_id', profiles);
      await rename('playlist', 'playlists', 'playlist_id', playlists);
      for (final MapEntry(key: from, value: to) in profiles.entries) {
        await _db.customUpdate(
          'UPDATE device_setting_entries SET value = ? '
          "WHERE key = 'startup.defaultProfileId' AND value = ?",
          variables: [Variable.withString(to), Variable.withString(from)],
        );
      }
      await _deriveContentIds();
    });
    // Every table may refer to a renamed id.
    _db.markTablesUpdated(_db.allTables);
  }

  void _markUpdated(Set<String> tables) => _db.markTablesUpdated(
    _db.allTables.where((table) => tables.contains(table.actualTableName)),
  );

  Future<void> _deriveContentIds() async {
    Future<void> derive(
      SyncEntity entity,
      String table,
      String Function(QueryRow row) idOf,
    ) async {
      for (final row in await _db.customSelect('SELECT * FROM $table').get()) {
        final from = row.read<String>('id');
        final to = idOf(row);
        if (from == to) continue;
        await _db.customUpdate(
          'UPDATE $table SET id = ? WHERE id = ?',
          variables: [Variable.withString(to), Variable.withString(from)],
        );
        await _renameRecord(entity.wireName, from, to);
      }
    }

    String text(QueryRow row, String column) => row.read<String>(column);
    int number(QueryRow row, String column) => row.read<int>(column);
    await derive(
      SyncEntity.profileSetting,
      'profile_setting_entries',
      (r) => ContentIds.profileSetting(text(r, 'profile_id'), text(r, 'key')),
    );
    await derive(
      SyncEntity.movieState,
      'movie_states',
      (r) => ContentIds.movieState(
        text(r, 'profile_id'),
        text(r, 'playlist_id'),
        number(r, 'stream_id'),
      ),
    );
    await derive(
      SyncEntity.seriesState,
      'series_states',
      (r) => ContentIds.seriesState(
        text(r, 'profile_id'),
        text(r, 'playlist_id'),
        number(r, 'series_id'),
      ),
    );
    await derive(
      SyncEntity.episodeState,
      'episode_states',
      (r) => ContentIds.episodeState(
        text(r, 'profile_id'),
        text(r, 'playlist_id'),
        number(r, 'episode_id'),
      ),
    );
  }

  /// A renamed record keeps its change stamps; the id it now has is pending
  /// as a whole, so the server learns the merged record.
  Future<void> _renameRecord(String entity, String from, String to) async {
    await _db.customUpdate(
      'UPDATE OR REPLACE sync_fields SET record_id = ?, pending = 1 '
      'WHERE entity = ? AND record_id = ?',
      variables: [
        Variable.withString(to),
        Variable.withString(entity),
        Variable.withString(from),
      ],
    );
  }

  /// Profiles that are not deleted, for matching at the first sign-in.
  Future<List<({String id, String name})>> liveProfiles() async => [
    for (final row in await (_db.select(
      _db.profiles,
    )..where((p) => p.deleted.equals(false))).get())
      (id: row.id, name: row.name),
  ];

  /// Playlists that are not deleted, for matching at the first sign-in.
  Future<
    List<({String id, String profileId, String serverUrl, String username})>
  >
  livePlaylists() async => [
    for (final row in await (_db.select(
      _db.playlists,
    )..where((p) => p.deleted.equals(false))).get())
      (
        id: row.id,
        profileId: row.profileId,
        serverUrl: row.serverUrl,
        username: row.username,
      ),
  ];

  /// Marks every field of every local record pending again, for example
  /// after signing in to another account.
  Future<void> markAllPending() =>
      _db.customStatement('UPDATE sync_fields SET pending = 1');

  /// Tables by referencing column (`profile_id`, `playlist_id`).
  Future<Map<String, List<String>>> _referencingColumns() async {
    final result = <String, List<String>>{};
    final tables = await _db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite_%'",
        )
        .get();
    for (final table in tables) {
      final name = table.read<String>('name');
      final info = await _db.customSelect('PRAGMA table_info($name)').get();
      for (final column in info) {
        final columnName = column.read<String>('name');
        if (columnName == 'profile_id' || columnName == 'playlist_id') {
          (result[columnName] ??= []).add(name);
        }
      }
    }
    return result;
  }

  Future<bool> _writeRow(
    SyncTableSpec spec,
    SyncRecord record,
    Map<String, SyncField> taken,
  ) async {
    final now = _clock().toUtc().toIso8601String();
    final exists = await _db
        .customSelect(
          'SELECT 1 FROM ${spec.table} WHERE id = ?',
          variables: [Variable.withString(record.id)],
        )
        .getSingleOrNull();
    final columns = {
      for (final MapEntry(key: name, :value) in taken.entries)
        if (spec.columns[name] case final kind?)
          SyncTableSpec.columnOf(name): _toSql(kind, value.value),
    };
    try {
      if (exists != null) {
        if (columns.isEmpty) return true;
        await _db.customUpdate(
          'UPDATE ${spec.table} SET '
          '${[for (final column in columns.keys) '$column = ?'].join(', ')}, '
          'updated_at = ? WHERE id = ?',
          variables: [
            ...columns.values,
            Variable.withString(now),
            Variable.withString(record.id),
          ],
        );
        return true;
      }
      // A new record: take every known field the server sent.
      final values = {
        for (final MapEntry(key: name, :value) in record.fields.entries)
          if (spec.columns[name] case final kind?)
            SyncTableSpec.columnOf(name): _toSql(kind, value.value),
      };
      final names = ['id', 'created_at', 'updated_at', ...values.keys];
      await _db.customInsert(
        'INSERT INTO ${spec.table} (${names.join(', ')}) '
        'VALUES (${List.filled(names.length, '?').join(', ')})',
        variables: [
          Variable.withString(record.id),
          Variable.withString(now),
          Variable.withString(now),
          ...values.values,
        ],
      );
      return true;
    } on Exception catch (error) {
      // An incomplete record or a missing parent: skip it rather than stop
      // the whole sync; the next change of the record brings it again.
      debugPrint('sync skipped ${record.entity}/${record.id}: $error');
      return false;
    }
  }

  Future<Map<(String, String, String), Hlc?>> _localStamps(
    List<SyncRecord> records,
  ) async {
    final result = <(String, String, String), Hlc?>{};
    final ids = records.map((r) => r.id).toSet().toList();
    for (var start = 0; start < ids.length; start += 500) {
      final chunk = ids.sublist(start, (start + 500).clamp(0, ids.length));
      final rows = await (_db.select(
        _db.syncFields,
      )..where((f) => f.recordId.isIn(chunk))).get();
      for (final row in rows) {
        final stamp = row.stamp;
        result[(row.entity, row.recordId, row.field)] = stamp == null
            ? null
            : Hlc.parse(stamp);
      }
    }
    return result;
  }

  /// Whether a remote stamp wins. An unstamped local change cannot exist
  /// here because the engine stamps before it pulls; it counts as older.
  static bool _isNewer(Hlc remote, Hlc? local) =>
      local == null || remote > local;

  Future<Map<String, Map<String, Object?>>> _rows(
    SyncTableSpec spec,
    List<String> ids,
  ) async {
    final rows = await _db
        .customSelect(
          'SELECT * FROM ${spec.table} '
          'WHERE id IN (${List.filled(ids.length, '?').join(', ')})',
          variables: [for (final id in ids) Variable.withString(id)],
        )
        .get();
    return {for (final row in rows) row.read<String>('id'): row.data};
  }

  Future<void> _clearPending(List<SyncFieldRow> rows) => _db.batch((batch) {
    for (final row in rows) {
      batch.update(
        _db.syncFields,
        const SyncFieldsCompanion(pending: Value(false)),
        where: (f) =>
            f.entity.equals(row.entity) &
            f.recordId.equals(row.recordId) &
            f.field.equals(row.field),
      );
    }
  });

  static Iterable<({String entity, List<String> ids})> _groupByEntity(
    List<QueryRow> keys,
  ) sync* {
    final groups = <String, List<String>>{};
    for (final key in keys) {
      (groups[key.read<String>('entity')] ??= []).add(
        key.read<String>('record_id'),
      );
    }
    final entities = groups.keys.toList()
      ..sort((a, b) => (_order[a] ?? 99).compareTo(_order[b] ?? 99));
    for (final entity in entities) {
      yield (entity: entity, ids: groups[entity]!);
    }
  }

  static String _orderSql(String column) =>
      'CASE $column ${[for (final MapEntry(:key, :value) in _order.entries) "WHEN '$key' THEN $value"].join(' ')} ELSE 99 END';

  static Object? _toWire(SyncColumnKind kind, Object? value) {
    if (value == null) return null;
    return switch (kind) {
      SyncColumnKind.text => value as String,
      SyncColumnKind.integer => value as int,
      SyncColumnKind.boolean => value == 1 || value == true,
      SyncColumnKind.dateTime => DateTime.parse(
        value as String,
      ).millisecondsSinceEpoch,
      SyncColumnKind.blob => base64Encode(value as Uint8List),
    };
  }

  static Variable<Object> _toSql(SyncColumnKind kind, Object? value) {
    if (value == null) return const Variable(null);
    return switch (kind) {
      SyncColumnKind.text => Variable.withString('$value'),
      SyncColumnKind.integer => Variable.withInt((value as num).toInt()),
      SyncColumnKind.boolean => Variable.withInt(value == true ? 1 : 0),
      SyncColumnKind.dateTime => Variable.withString(
        DateTime.fromMillisecondsSinceEpoch(
          (value as num).toInt(),
          isUtc: true,
        ).toIso8601String(),
      ),
      SyncColumnKind.blob => Variable.withBlob(base64Decode(value as String)),
    };
  }
}
