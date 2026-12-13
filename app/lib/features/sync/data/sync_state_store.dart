import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';

/// Key-value state of the sync engine in its own table.
class SyncStateStore {
  SyncStateStore(this._db);

  final AppDatabase _db;

  static const serverUrl = 'serverUrl';
  static const username = 'username';
  static const deviceId = 'deviceId';
  static const node = 'node';
  static const cursor = 'cursor';
  static const offset = 'clockOffset';
  static const lastStamp = 'lastStamp';
  static const lastSyncAt = 'lastSyncAt';
  static const needsMerge = 'needsMerge';

  Future<String?> get(String key) async => (await (_db.select(
    _db.syncStateEntries,
  )..where((e) => e.key.equals(key))).getSingleOrNull())?.value;

  Stream<String?> watch(String key) => (_db.select(
    _db.syncStateEntries,
  )..where((e) => e.key.equals(key))).watchSingleOrNull().map((e) => e?.value);

  Future<void> set(String key, String? value) => value == null
      ? (_db.delete(_db.syncStateEntries)..where((e) => e.key.equals(key))).go()
      : _db
            .into(_db.syncStateEntries)
            .insertOnConflictUpdate(
              SyncStateEntriesCompanion.insert(key: key, value: value),
            );

  Future<void> setAll(Map<String, String?> values) => _db.transaction(() async {
    for (final MapEntry(:key, :value) in values.entries) {
      await set(key, value);
    }
  });

  /// Forgets the account; the node id stays, so stamps stay unique.
  Future<void> clearAccount() => (_db.delete(
    _db.syncStateEntries,
  )..where((e) => e.key.equals(node).not())).go();
}
