import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:tivibuddy_server/tivibuddy_server.dart';

const _usage =
    '''
TiviBuddy sync server $serverVersion

Usage: tivibuddy-server [command]

  serve                    Run the API (default).
  healthcheck              Exit 0 when the local server answers (Docker).
  invite [days]            Create a one-time invite code (valid 7 days).
  accounts                 List households.
  reset-password <user>    Set a new password (read from stdin). Devices are
                           signed out; playlist passwords are sealed again
                           when a device that still knows them signs in.
  delete-account <user>    Delete a household with all its data.

Configuration through environment variables, see server/README.md.''';

Future<void> main(List<String> args) async {
  final command = args.isEmpty ? 'serve' : args.first;
  if (command == 'help' || command == '--help' || command == '-h') {
    stdout.writeln(_usage);
    return;
  }

  if (command == 'healthcheck') {
    exitCode = await _healthcheck();
    return;
  }

  final ServerConfig config;
  try {
    config = ServerConfig.fromEnvironment(Platform.environment);
  } on FormatException catch (error) {
    stderr.writeln('Configuration error: ${error.message}');
    exitCode = 64;
    return;
  }

  final app = await ServerApp.open(config);
  try {
    switch (command) {
      case 'serve':
        await _serve(app);
      case 'invite':
        final days = args.length > 1 ? int.tryParse(args[1]) : 7;
        if (days == null || days <= 0) {
          stderr.writeln('days must be a positive number');
          exitCode = 64;
          return;
        }
        stdout.writeln(await app.admin.createInvite(Duration(days: days)));
      case 'accounts':
        for (final account in await app.admin.accounts()) {
          stdout.writeln(
            '${account.username}\t${account.devices} devices\t'
            '${account.records} records',
          );
        }
      case 'reset-password' when args.length == 2:
        stdout.write('New password: ');
        final password = stdin.readLineSync(encoding: utf8)?.trim() ?? '';
        if (password.length < 8) {
          stderr.writeln('The password needs at least 8 characters');
          exitCode = 64;
          return;
        }
        final done = await app.admin.resetPassword(args[1], password);
        stdout.writeln(done ? 'Password changed' : 'No such account');
        if (!done) exitCode = 1;
      case 'delete-account' when args.length == 2:
        final done = await app.admin.deleteAccount(args[1]);
        stdout.writeln(done ? 'Account deleted' : 'No such account');
        if (!done) exitCode = 1;
      default:
        stderr.writeln(_usage);
        exitCode = 64;
    }
  } finally {
    if (command != 'serve') await app.close();
  }
}

Future<void> _serve(ServerApp app) async {
  final server = await app.serve();
  stdout.writeln(
    'TiviBuddy sync server $serverVersion on port ${server.port}, '
    'registration ${app.config.registration.name}',
  );
  final invite = await app.admin.firstInvite(app.config.registration);
  if (invite != null) {
    stdout.writeln(
      'No household yet. Invite code for the first one (valid 7 days): '
      '$invite',
    );
  }
  final done = Completer<void>();
  Future<void> stop(ProcessSignal signal) async {
    if (done.isCompleted) return;
    stdout.writeln('Stopping (${signal.name})');
    await server.close();
    await app.close();
    done.complete();
  }

  ProcessSignal.sigint.watch().listen(stop);
  if (!Platform.isWindows) ProcessSignal.sigterm.watch().listen(stop);
  await done.future;
}

/// Asks the server in this container; the image has no curl.
Future<int> _healthcheck() async {
  final port = Platform.environment['PORT'] ?? '8080';
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final request = await client.get('127.0.0.1', int.parse(port), '/health');
    final response = await request.close().timeout(const Duration(seconds: 5));
    await response.drain<void>();
    return response.statusCode == 200 ? 0 : 1;
  } on Object {
    return 1;
  } finally {
    client.close(force: true);
  }
}
