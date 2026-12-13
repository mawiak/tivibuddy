import 'dart:math';
import 'dart:typed_data';

import 'package:postgres/postgres.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';
import 'package:uuid/uuid.dart';

import '../domain/household.dart';

/// Household accounts in PostgreSQL.
final class HouseholdRepository {
  HouseholdRepository(this._pool);

  final Pool<void> _pool;
  static const _uuid = Uuid();

  Household _fromRow(ResultRow row) {
    final map = row.toColumnMap();
    return Household(
      id: map['id']! as String,
      username: map['username']! as String,
      authHash: map['auth_hash']! as List<int>,
      salt: map['salt']! as String,
      kdf: KdfParams.fromJson(map['kdf']),
      wrappedDataKey: map['wrapped_data_key']! as String,
      failedLogins: map['failed_logins']! as int,
      lockedUntil: map['locked_until'] as DateTime?,
    );
  }

  Future<Household?> findByUsername(String username) async {
    final rows = await _pool.execute(
      Sql.named('SELECT * FROM households WHERE username = @u'),
      parameters: {'u': username},
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  Future<Household?> findById(String id) async {
    final rows = await _pool.execute(
      Sql.named('SELECT * FROM households WHERE id = @id'),
      parameters: {'id': id},
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  /// Creates a household; null when the name is taken.
  Future<String?> create(
    Session tx,
    String username,
    Credentials credentials,
  ) async {
    final id = _uuid.v7();
    final rows = await tx.execute(
      Sql.named(
        'INSERT INTO households '
        '(id, username, auth_hash, salt, kdf, wrapped_data_key) '
        'VALUES (@id, @u, @hash:bytea, @salt, @kdf:jsonb, @key) '
        'ON CONFLICT (username) DO NOTHING RETURNING id',
      ),
      parameters: {
        'id': id,
        'u': username,
        'hash': Uint8List.fromList(credentials.authHash),
        'salt': credentials.salt,
        'kdf': credentials.kdf.toJson(),
        'key': credentials.wrappedDataKey,
      },
    );
    return rows.isEmpty ? null : id;
  }

  Future<void> updateCredentials(String id, Credentials credentials) =>
      _pool.execute(
        Sql.named(
          'UPDATE households SET auth_hash = @hash:bytea, salt = @salt, '
          'kdf = @kdf:jsonb, wrapped_data_key = @key, failed_logins = 0, '
          'locked_until = NULL WHERE id = @id',
        ),
        parameters: {
          'id': id,
          'hash': Uint8List.fromList(credentials.authHash),
          'salt': credentials.salt,
          'kdf': credentials.kdf.toJson(),
          'key': credentials.wrappedDataKey,
        },
      );

  Future<void> recordFailedLogin(String id, DateTime? lockedUntil) =>
      _pool.execute(
        Sql.named(
          'UPDATE households SET failed_logins = failed_logins + 1, '
          'locked_until = @until:timestamptz WHERE id = @id',
        ),
        parameters: {'id': id, 'until': lockedUntil},
      );

  Future<void> clearFailedLogins(String id) => _pool.execute(
    Sql.named(
      'UPDATE households SET failed_logins = 0, locked_until = NULL '
      'WHERE id = @id AND failed_logins > 0',
    ),
    parameters: {'id': id},
  );

  /// Deletes a household with all its devices and records.
  Future<bool> delete(String username) async {
    final result = await _pool.execute(
      Sql.named('DELETE FROM households WHERE username = @u'),
      parameters: {'u': username},
    );
    return result.affectedRows > 0;
  }

  Future<List<({String username, int devices, int records})>> list() async {
    final rows = await _pool.execute(
      'SELECT h.username, '
      '(SELECT count(*) FROM devices d WHERE d.household_id = h.id), '
      '(SELECT count(*) FROM records r WHERE r.household_id = h.id) '
      'FROM households h ORDER BY h.username',
    );
    return [
      for (final row in rows)
        (
          username: row[0]! as String,
          devices: row[1]! as int,
          records: row[2]! as int,
        ),
    ];
  }

  /// Secret for made-up salts of unknown names; created on first use.
  Future<List<int>> preloginSecret() async {
    final random = Random.secure();
    await _pool.execute(
      Sql.named(
        'INSERT INTO server_secrets (id, prelogin_secret) '
        'VALUES (1, @s:bytea) ON CONFLICT (id) DO NOTHING',
      ),
      parameters: {
        's': Uint8List.fromList(List.generate(32, (_) => random.nextInt(256))),
      },
    );
    final rows = await _pool.execute(
      'SELECT prelogin_secret FROM server_secrets WHERE id = 1',
    );
    return rows.first.first! as List<int>;
  }
}
