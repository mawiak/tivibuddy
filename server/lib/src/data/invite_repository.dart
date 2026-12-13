import 'dart:typed_data';

import 'package:postgres/postgres.dart';

/// One-time registration codes (SYNC-8).
final class InviteRepository {
  InviteRepository(this._pool);

  final Pool<void> _pool;

  Future<void> create(List<int> codeHash, DateTime expiresAt) => _pool.execute(
    Sql.named(
      'INSERT INTO invites (code_hash, expires_at) '
      'VALUES (@c:bytea, @e:timestamptz)',
    ),
    parameters: {'c': Uint8List.fromList(codeHash), 'e': expiresAt},
  );

  /// Marks the code used by [householdId]; false when it is unknown, used
  /// or expired.
  Future<bool> consume(
    Session tx,
    List<int> codeHash,
    String householdId,
  ) async {
    final result = await tx.execute(
      Sql.named(
        'UPDATE invites SET used_by = @h, used_at = now() '
        'WHERE code_hash = @c:bytea AND used_at IS NULL AND expires_at > now()',
      ),
      parameters: {'c': Uint8List.fromList(codeHash), 'h': householdId},
    );
    return result.affectedRows == 1;
  }
}
