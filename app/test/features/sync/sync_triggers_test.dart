import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tivibuddy/core/database/app_database.dart';
import 'package:tivibuddy/features/sync/data/sync_schema.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<Map<String, SyncFieldRow>> fieldsOf(String recordId) async => {
    for (final row in await (db.select(
      db.syncFields,
    )..where((f) => f.recordId.equals(recordId))).get())
      row.field: row,
  };

  Future<void> addProfile() => db.customStatement(
    'INSERT INTO profiles (id, created_at, updated_at, name) '
    "VALUES ('p1', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z', "
    "'Anna')",
  );

  test('an insert records every synchronized field as pending', () async {
    final before = DateTime.now().millisecondsSinceEpoch;
    await addProfile();
    final fields = await fieldsOf('p1');
    expect(fields.keys.toSet(), syncTables.first.columns.keys.toSet());
    for (final field in fields.values) {
      expect(field.pending, isTrue);
      expect(field.stamp, isNull);
      expect(field.changedAt, greaterThanOrEqualTo(before - 5));
    }
  });

  test('an update records only the columns that changed', () async {
    await addProfile();
    await db.customStatement(
      "UPDATE sync_fields SET pending = 0, stamp = '1-0000-x'",
    );
    await db.customStatement(
      "UPDATE profiles SET name = 'Anne', updated_at = 'later' "
      "WHERE id = 'p1'",
    );
    final fields = await fieldsOf('p1');
    expect(fields['name']!.pending, isTrue);
    expect(fields['name']!.stamp, isNull);
    expect(fields['sortOrder']!.pending, isFalse);
    expect(fields['sortOrder']!.stamp, '1-0000-x');
  });

  test('columns that are not synchronized are not recorded', () async {
    await addProfile();
    await db.customStatement(
      'INSERT INTO playlists (id, created_at, updated_at, profile_id, type, '
      "name, server_url, username) VALUES ('l1', 'x', 'x', 'p1', 'xtream', "
      "'Home', 'http://x', 'u')",
    );
    await db.customStatement('UPDATE sync_fields SET pending = 0');
    await db.customStatement(
      "UPDATE playlists SET account_status = 'Active' WHERE id = 'l1'",
    );
    expect((await fieldsOf('l1')).values.where((f) => f.pending), isEmpty);
  });

  test('every local table carries exactly the fields of its entity', () {
    for (final spec in syncTables) {
      expect(spec.fields, spec.entity.fields, reason: spec.table);
    }
    expect(syncTables.map((s) => s.entity).toSet(), SyncEntity.values.toSet());
  });

  test('field names map to drift column names', () {
    expect(SyncTableSpec.columnOf('lastWatchedAt'), 'last_watched_at');
    expect(SyncTableSpec.columnOf('name'), 'name');
  });

  test('the database can be written without triggers failing', () async {
    await addProfile();
    await db.customStatement(
      'INSERT INTO playlists (id, created_at, updated_at, profile_id, type, '
      "name, server_url, username) VALUES ('l1', 'x', 'x', 'p1', 'xtream', "
      "'Home', 'http://x', 'u')",
    );
    for (final spec in syncTables.skip(2)) {
      expect(
        await db
            .customSelect('SELECT count(*) AS c FROM ${spec.table}')
            .getSingle(),
        isA<QueryRow>(),
      );
    }
  });
}
