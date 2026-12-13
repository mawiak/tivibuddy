import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:tivibuddy_server/tivibuddy_server.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

/// PostgreSQL for the integration tests, for example
/// `postgres://postgres:test@localhost:55432/tivibuddy_test?sslmode=disable`.
String? get testDatabaseUrl => Platform.environment['TEST_DATABASE_URL'];

const skipWithoutDatabase =
    'Set TEST_DATABASE_URL to run the server tests against PostgreSQL';

/// Empties the test database.
Future<void> resetDatabase(String url) async {
  final connection = await Connection.openFromUrl(url);
  try {
    await connection.execute(
      'DROP SCHEMA public CASCADE; CREATE SCHEMA public',
      queryMode: QueryMode.simple,
    );
  } finally {
    await connection.close();
  }
}

/// A running server with a fresh database.
final class TestServer {
  TestServer._(this.app, this.http_);

  static Future<TestServer> start({
    RegistrationMode registration = RegistrationMode.open,
  }) async {
    final url = testDatabaseUrl!;
    await resetDatabase(url);
    final app = await ServerApp.open(
      ServerConfig(databaseUrl: url, registration: registration),
    );
    final server = await app.serve(port: 0, log: (_) {});
    return TestServer._(app, server);
  }

  final ServerApp app;
  final HttpServer http_;

  Uri uri(String path) => Uri.parse('http://localhost:${http_.port}$path');

  Future<void> stop() async {
    await http_.close(force: true);
    await app.close();
  }
}

/// What an app does against the API, without the app.
final class TestDevice {
  TestDevice(this.server, this.name);

  final TestServer server;
  final String name;
  String? token;
  late SecretKey dataKey;
  int cursor = 0;

  Map<String, String> get _headers => {
    'content-type': 'application/json',
    if (token != null) 'authorization': 'Bearer $token',
  };

  Future<http.Response> post(String path, Object? body) =>
      http.post(server.uri(path), headers: _headers, body: jsonEncode(body));

  Future<http.Response> get(String path) =>
      http.get(server.uri(path), headers: _headers);

  Future<http.Response> delete(String path) =>
      http.delete(server.uri(path), headers: _headers);

  static Object? body(http.Response response) => jsonDecode(response.body);

  Future<http.Response> register(
    String username,
    String password, {
    String? invite,
  }) async {
    final salt = SecretBoxes.newSalt();
    final keys = await AccountKeys.derive(
      password: password,
      salt: salt,
      params: const KdfParams(),
    );
    dataKey = SecretBoxes.newDataKey();
    final response = await post(
      SyncApi.register,
      RegisterRequest(
        username: username,
        authKey: keys.authKeyBase64,
        salt: base64Encode(salt),
        kdf: const KdfParams(),
        wrappedDataKey: await SecretBoxes.wrapDataKey(
          dataKey,
          keys.encryptionKey,
        ),
        deviceName: name,
        inviteCode: invite,
      ).toJson(),
    );
    if (response.statusCode == 201) {
      token = SessionResponse.fromJson(body(response)).token;
    }
    return response;
  }

  Future<AccountKeys> keysFor(String username, String password) async {
    final pre = PreloginResponse.fromJson(
      body(await post(SyncApi.prelogin, PreloginRequest(username).toJson())),
    );
    return AccountKeys.derive(
      password: password,
      salt: base64Decode(pre.salt),
      params: pre.kdf,
    );
  }

  Future<http.Response> login(String username, String password) async {
    final keys = await keysFor(username, password);
    final response = await post(
      SyncApi.login,
      LoginRequest(
        username: username,
        authKey: keys.authKeyBase64,
        deviceName: name,
      ).toJson(),
    );
    if (response.statusCode == 200) {
      final session = SessionResponse.fromJson(body(response));
      token = session.token;
      dataKey = await SecretBoxes.unwrapDataKey(
        session.wrappedDataKey,
        keys.encryptionKey,
      );
    }
    return response;
  }

  Future<PushResponse> push(List<SyncRecord> records) async {
    final response = await post(SyncApi.push, PushRequest(records).toJson());
    if (response.statusCode != 200) {
      throw StateError('push ${response.statusCode} ${response.body}');
    }
    return PushResponse.fromJson(body(response));
  }

  /// Pulls everything new and returns the records by id.
  Future<Map<String, SyncRecord>> pullAll({int limit = 500}) async {
    final records = <String, SyncRecord>{};
    while (true) {
      final response = await get('${SyncApi.pull}?since=$cursor&limit=$limit');
      if (response.statusCode != 200) {
        throw StateError('pull ${response.statusCode} ${response.body}');
      }
      final page = PullResponse.fromJson(body(response));
      for (final record in page.records) {
        records[record.id] = record;
      }
      cursor = page.cursor;
      if (!page.hasMore) return records;
    }
  }
}

SyncRecord record(
  String entity,
  String id,
  Map<String, Object?> values,
  Hlc stamp,
) => SyncRecord(
  entity: entity,
  id: id,
  fields: {
    for (final MapEntry(:key, :value) in values.entries)
      key: SyncField(value, stamp),
  },
);
