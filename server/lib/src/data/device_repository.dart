import 'dart:typed_data';

import 'package:postgres/postgres.dart';
import 'package:uuid/uuid.dart';

import '../domain/household.dart';

/// Signed-in devices and their token hashes.
final class DeviceRepository {
  DeviceRepository(this._pool);

  final Pool<void> _pool;
  static const _uuid = Uuid();

  /// Stores a new device session and returns its id.
  Future<String> create(
    Session executor, {
    required String householdId,
    required String name,
    required List<int> tokenHash,
  }) async {
    final id = _uuid.v7();
    await executor.execute(
      Sql.named(
        'INSERT INTO devices (id, household_id, token_hash, name) '
        'VALUES (@id, @h, @t:bytea, @n)',
      ),
      parameters: {
        'id': id,
        'h': householdId,
        't': Uint8List.fromList(tokenHash),
        'n': name,
      },
    );
    return id;
  }

  /// The session for [tokenHash]; marks the device as seen (at most once a
  /// minute, to keep writes low).
  Future<DeviceSession?> findByTokenHash(List<int> tokenHash) async {
    final rows = await _pool.execute(
      Sql.named(
        'SELECT id, household_id, last_seen < now() - interval \'1 minute\' '
        'FROM devices WHERE token_hash = @t:bytea',
      ),
      parameters: {'t': Uint8List.fromList(tokenHash)},
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final id = row[0]! as String;
    if (row[2] == true) {
      await _pool.execute(
        Sql.named('UPDATE devices SET last_seen = now() WHERE id = @id'),
        parameters: {'id': id},
      );
    }
    return DeviceSession(householdId: row[1]! as String, deviceId: id);
  }

  Future<List<({String id, String name, DateTime lastSeen})>> list(
    String householdId,
  ) async {
    final rows = await _pool.execute(
      Sql.named(
        'SELECT id, name, last_seen FROM devices WHERE household_id = @h '
        'ORDER BY last_seen DESC',
      ),
      parameters: {'h': householdId},
    );
    return [
      for (final row in rows)
        (
          id: row[0]! as String,
          name: row[1]! as String,
          lastSeen: row[2]! as DateTime,
        ),
    ];
  }

  Future<bool> delete(String householdId, String id) async {
    final result = await _pool.execute(
      Sql.named('DELETE FROM devices WHERE household_id = @h AND id = @id'),
      parameters: {'h': householdId, 'id': id},
    );
    return result.affectedRows > 0;
  }

  /// Signs out every device of a household.
  Future<void> deleteAll(String householdId) => _pool.execute(
    Sql.named('DELETE FROM devices WHERE household_id = @h'),
    parameters: {'h': householdId},
  );
}
