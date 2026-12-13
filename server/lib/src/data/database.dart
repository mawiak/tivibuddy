import 'package:postgres/postgres.dart';

import 'migrations.dart';

/// Connection pool to PostgreSQL with the schema brought up to date.
final class Database {
  Database._(this.pool);

  /// Opens a pool for [url] and applies pending [migrations]. Several
  /// instances starting at once wait for each other (advisory lock).
  static Future<Database> open(String url, {int maxConnections = 10}) async {
    final separator = url.contains('?') ? '&' : '?';
    final pool = Pool<void>.withUrl(
      url.contains('max_connection_count')
          ? url
          : '$url${separator}max_connection_count=$maxConnections',
    );
    final database = Database._(pool);
    await database._migrate();
    return database;
  }

  final Pool<void> pool;

  Future<void> _migrate() => pool.runTx((tx) async {
    await tx.execute('SELECT pg_advisory_xact_lock(7262840)');
    await tx.execute(
      'CREATE TABLE IF NOT EXISTS schema_migrations '
      '(version integer PRIMARY KEY, applied_at timestamptz DEFAULT now())',
    );
    final rows = await tx.execute(
      'SELECT coalesce(max(version), 0) FROM schema_migrations',
    );
    final current = rows.first.first! as int;
    for (var version = current + 1; version <= migrations.length; version++) {
      await tx.execute(migrations[version - 1], queryMode: QueryMode.simple);
      await tx.execute(
        Sql.named('INSERT INTO schema_migrations (version) VALUES (@v)'),
        parameters: {'v': version},
      );
    }
  });

  /// Whether the database answers.
  Future<bool> isHealthy() async {
    try {
      await pool.execute('SELECT 1');
      return true;
    } on Object {
      return false;
    }
  }

  Future<void> close() => pool.close();
}
