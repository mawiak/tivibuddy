import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

import '../domain/sync_remote.dart';

/// [SyncRemote] over HTTPS JSON.
class HttpSyncRemote implements SyncRemote {
  HttpSyncRemote(
    String serverUrl, {
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : _base = Uri.parse(normalizeSyncServerUrl(serverUrl)!),
       _client = client ?? http.Client();

  final Uri _base;
  final http.Client _client;
  final Duration timeout;

  @override
  String? token;

  Uri _uri(String path, [Map<String, String>? query]) =>
      _base.replace(path: '${_base.path}$path', queryParameters: query);

  Map<String, String> get _headers => {
    'content-type': 'application/json',
    'authorization': ?(token == null ? null : 'Bearer $token'),
  };

  Future<Object?> _send(
    Future<http.Response> Function() request, {
    Duration? timeout,
  }) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout ?? this.timeout);
    } on TimeoutException catch (error) {
      throw SyncUnreachableException(error);
    } on SocketException catch (error) {
      throw SyncUnreachableException(error);
    } on http.ClientException catch (error) {
      throw SyncUnreachableException(error);
    } on HandshakeException catch (error) {
      throw SyncUnreachableException(error);
    }
    final status = response.statusCode;
    if (status >= 200 && status < 300) {
      return response.body.isEmpty ? null : jsonDecode(response.body);
    }
    String code;
    try {
      code = ApiError.fromJson(jsonDecode(response.body)).code;
    } on Object {
      // Not our server (a proxy page, another service on that address).
      code = 'http_$status';
    }
    throw SyncRemoteException(status, code);
  }

  Future<Object?> _post(String path, Object? body) => _send(
    () => _client.post(_uri(path), headers: _headers, body: jsonEncode(body)),
  );

  Future<Object?> _get(String path, {Map<String, String>? query}) =>
      _send(() => _client.get(_uri(path, query), headers: _headers));

  @override
  Future<ServerInfo> info() async =>
      ServerInfo.fromJson(await _get(SyncApi.info));

  @override
  Future<PreloginResponse> prelogin(PreloginRequest request) async =>
      PreloginResponse.fromJson(
        await _post(SyncApi.prelogin, request.toJson()),
      );

  @override
  Future<SessionResponse> register(RegisterRequest request) async =>
      SessionResponse.fromJson(await _post(SyncApi.register, request.toJson()));

  @override
  Future<SessionResponse> login(LoginRequest request) async =>
      SessionResponse.fromJson(await _post(SyncApi.login, request.toJson()));

  @override
  Future<void> logout() => _post(SyncApi.logout, null);

  @override
  Future<PushResponse> push(PushRequest request) async =>
      PushResponse.fromJson(await _post(SyncApi.push, request.toJson()));

  @override
  Future<PullResponse> pull({
    required int since,
    int limit = SyncApi.maxBatch,
  }) async => PullResponse.fromJson(
    await _get(SyncApi.pull, query: {'since': '$since', 'limit': '$limit'}),
  );

  @override
  Future<List<DeviceInfo>> devices() async => [
    for (final device in (await _get(SyncApi.devices))! as List<Object?>)
      DeviceInfo.fromJson(device),
  ];

  @override
  Future<void> removeDevice(String id) => _send(
    () => _client.delete(_uri('${SyncApi.devices}/$id'), headers: _headers),
  );
}

/// The server address as typed: `nas:8080` becomes `http://nas:8080`, a
/// trailing slash is dropped. Null when it is not an address.
String? normalizeSyncServerUrl(String input) {
  var text = input.trim();
  if (text.isEmpty) return null;
  if (!text.contains('://')) text = 'http://$text';
  final uri = Uri.tryParse(text);
  if (uri == null ||
      uri.host.isEmpty ||
      (uri.scheme != 'http' && uri.scheme != 'https')) {
    return null;
  }
  final path = uri.path.endsWith('/')
      ? uri.path.substring(0, uri.path.length - 1)
      : uri.path;
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: path,
  ).toString();
}
