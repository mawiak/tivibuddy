import 'package:tivibuddy_sync/tivibuddy_sync.dart';

/// Server settings from environment variables (see `server/README.md`).
final class ServerConfig {
  const ServerConfig({
    required this.databaseUrl,
    this.port = 8080,
    this.registration = RegistrationMode.invite,
    this.trustProxy = false,
  });

  /// Reads the settings; throws [FormatException] with a readable message.
  factory ServerConfig.fromEnvironment(Map<String, String> env) {
    final url = env['DATABASE_URL'] ?? _urlFromParts(env);
    final port = int.tryParse(env['PORT'] ?? '8080');
    if (port == null || port <= 0 || port > 65535) {
      throw const FormatException('PORT must be a port number');
    }
    final mode = env['REGISTRATION'] ?? 'invite';
    final registration = RegistrationMode.values
        .where((value) => value.name == mode)
        .firstOrNull;
    if (registration == null) {
      throw const FormatException(
        'REGISTRATION must be open, invite or closed',
      );
    }
    return ServerConfig(
      databaseUrl: url,
      port: port,
      registration: registration,
      trustProxy: env['TRUST_PROXY'] == 'true',
    );
  }

  static String _urlFromParts(Map<String, String> env) {
    final password = env['POSTGRES_PASSWORD'];
    if (password == null) {
      throw const FormatException(
        'Set DATABASE_URL or POSTGRES_HOST, POSTGRES_USER, POSTGRES_PASSWORD',
      );
    }
    final user = Uri.encodeComponent(env['POSTGRES_USER'] ?? 'tivibuddy');
    final host = env['POSTGRES_HOST'] ?? 'localhost';
    final port = env['POSTGRES_PORT'] ?? '5432';
    final db = Uri.encodeComponent(env['POSTGRES_DB'] ?? 'tivibuddy');
    final ssl = env['POSTGRES_SSLMODE'] ?? 'disable';
    return 'postgres://$user:${Uri.encodeComponent(password)}@$host:$port/$db'
        '?sslmode=$ssl';
  }

  final String databaseUrl;
  final int port;
  final RegistrationMode registration;

  /// Whether to log the client address from `X-Forwarded-For`.
  final bool trustProxy;
}
