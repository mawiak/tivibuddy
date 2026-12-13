import 'dart:convert';

import 'package:postgres/postgres.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

/// Synchronized records of all households.
final class RecordRepository {
  RecordRepository(this._pool);

  final Pool<void> _pool;

  /// Merges [incoming] into the stored records field by field (SYNC-7) in
  /// one transaction. Every record that changes gets the next change number
  /// of the household, taken under a row lock of the household, so numbers
  /// are committed in order and a pull never skips a change.
  Future<void> apply(String householdId, List<SyncRecord> incoming) async {
    if (incoming.isEmpty) return;
    // The same record twice in one batch: fold it first.
    final batch = <(String, String), Map<String, SyncField>>{};
    for (final record in incoming) {
      final key = (record.entity, record.id);
      final previous = batch[key];
      batch[key] = previous == null
          ? record.fields
          : mergeFields(previous, record.fields).fields;
    }

    await _pool.runTx((tx) async {
      final locked = await tx.execute(
        Sql.named('SELECT change_seq FROM households WHERE id = @h FOR UPDATE'),
        parameters: {'h': householdId},
      );
      var seq = locked.first.first! as int;

      final stored = await tx.execute(
        Sql.named(
          'SELECT entity, id, fields FROM records '
          'WHERE household_id = @h AND id = ANY(@ids:_text)',
        ),
        parameters: {
          'h': householdId,
          'ids': [for (final key in batch.keys) key.$2],
        },
      );
      final current = <(String, String), Map<String, SyncField>>{
        for (final row in stored)
          (row[0]! as String, row[1]! as String): _decodeFields(row[2]),
      };

      final entities = <String>[];
      final ids = <String>[];
      final fields = <String>[];
      final seqs = <int>[];
      for (final MapEntry(:key, :value) in batch.entries) {
        final result = mergeFields(current[key] ?? const {}, value);
        if (!result.hasChanges) continue;
        entities.add(key.$1);
        ids.add(key.$2);
        fields.add(jsonEncode(_encodeFields(result.fields)));
        seqs.add(++seq);
      }
      if (ids.isEmpty) return;

      await tx.execute(
        Sql.named(
          'INSERT INTO records (household_id, entity, id, fields, seq) '
          'SELECT @h, e, i, f::jsonb, s '
          'FROM unnest(@e:_text, @i:_text, @f:_text, @s:_int8) AS t(e, i, f, s) '
          'ON CONFLICT (household_id, entity, id) '
          'DO UPDATE SET fields = excluded.fields, seq = excluded.seq',
        ),
        parameters: {
          'h': householdId,
          'e': entities,
          'i': ids,
          'f': fields,
          's': seqs,
        },
      );
      await tx.execute(
        Sql.named('UPDATE households SET change_seq = @s WHERE id = @h'),
        parameters: {'h': householdId, 's': seq},
      );
    });
  }

  /// Records changed after [since], at most [limit].
  Future<({List<SyncRecord> records, int cursor, bool hasMore})> pull(
    String householdId, {
    required int since,
    required int limit,
  }) async {
    final head = await _pool.execute(
      Sql.named('SELECT change_seq FROM households WHERE id = @h'),
      parameters: {'h': householdId},
    );
    final latest = head.first.first! as int;
    // A cursor beyond the latest change (database restored from a backup):
    // send everything again so the device cannot miss records.
    final from = since > latest ? 0 : since;
    final rows = await _pool.execute(
      Sql.named(
        'SELECT entity, id, fields, seq FROM records '
        'WHERE household_id = @h AND seq > @since ORDER BY seq LIMIT @limit',
      ),
      parameters: {'h': householdId, 'since': from, 'limit': limit + 1},
    );
    final hasMore = rows.length > limit;
    final page = hasMore ? rows.sublist(0, limit) : rows;
    return (
      records: [
        for (final row in page)
          SyncRecord(
            entity: row[0]! as String,
            id: row[1]! as String,
            fields: _decodeFields(row[2]),
          ),
      ],
      cursor: page.isEmpty ? from : page.last[3]! as int,
      hasMore: hasMore,
    );
  }

  static Map<String, SyncField> _decodeFields(Object? json) {
    final map = json! as Map<String, Object?>;
    return {
      for (final MapEntry(:key, :value) in map.entries)
        key: SyncField.fromJson(value),
    };
  }

  static Map<String, Object?> _encodeFields(Map<String, SyncField> fields) => {
    for (final MapEntry(:key, :value) in fields.entries) key: value.toJson(),
  };
}
