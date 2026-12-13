import 'package:drift/drift.dart';

/// Change stamp of every synchronized field (see `docs/sync.md`).
///
/// SQLite triggers write a row whenever a synchronized column changes, with
/// the time of the change and no stamp yet. The sync engine turns the time
/// into a hybrid logical clock stamp. Rows with [pending] are the outbox.
@DataClassName('SyncFieldRow')
class SyncFields extends Table {
  TextColumn get entity => text()();
  TextColumn get recordId => text()();
  TextColumn get field => text()();

  /// When the field changed, milliseconds since the epoch (device clock).
  IntColumn get changedAt => integer()();

  /// Hybrid logical clock stamp; null until the engine stamped the change.
  TextColumn get stamp => text().nullable()();

  /// Whether the change still has to be sent to the server.
  BoolColumn get pending => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => {entity, recordId, field};

  @override
  bool get withoutRowId => true;
}

/// State of the sync engine (account, cursor, clock). Kept apart from the
/// device settings so resetting the settings does not sign out.
@DataClassName('SyncStateRow')
class SyncStateEntries extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
