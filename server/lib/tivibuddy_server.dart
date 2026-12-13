/// TiviBuddy sync server. See `docs/sync.md` and `server/README.md`.
library;

import 'dart:io';

import 'package:shelf/shelf_io.dart' as shelf_io;

import 'src/api/router.dart';
import 'src/application/admin_service.dart';
import 'src/application/auth_service.dart';
import 'src/application/sync_service.dart';
import 'src/config.dart';
import 'src/data/database.dart';
import 'src/data/device_repository.dart';
import 'src/data/household_repository.dart';
import 'src/data/invite_repository.dart';
import 'src/data/record_repository.dart';

export 'src/config.dart';
export 'src/version.dart';

/// Services wired to one database.
final class ServerApp {
  ServerApp._(this.database, this.config)
    : auth = AuthService(
        pool: database.pool,
        households: HouseholdRepository(database.pool),
        devices: DeviceRepository(database.pool),
        invites: InviteRepository(database.pool),
        registration: config.registration,
      ),
      sync = SyncService(RecordRepository(database.pool)),
      admin = AdminService(
        households: HouseholdRepository(database.pool),
        devices: DeviceRepository(database.pool),
        invites: InviteRepository(database.pool),
      );

  /// Connects to the database and migrates it.
  static Future<ServerApp> open(ServerConfig config) async =>
      ServerApp._(await Database.open(config.databaseUrl), config);

  final Database database;
  final ServerConfig config;
  final AuthService auth;
  final SyncService sync;
  final AdminService admin;

  /// Serves the API on [ServerConfig.port] (or [port], 0 for any).
  Future<HttpServer> serve({int? port, void Function(String) log = print}) {
    final handler = buildHandler(
      auth: auth,
      sync: sync,
      isHealthy: database.isHealthy,
      log: log,
      trustProxy: config.trustProxy,
    );
    return shelf_io.serve(
      handler,
      InternetAddress.anyIPv4,
      port ?? config.port,
      shared: true,
    );
  }

  Future<void> close() => database.close();
}
