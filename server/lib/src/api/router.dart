import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

import '../application/auth_service.dart';
import '../application/sync_service.dart';
import '../domain/api_exception.dart';
import '../domain/household.dart';
import '../version.dart';
import 'middleware.dart';

/// HTTP API version 1 (see `SyncApi` and `docs/sync.md`).
Handler buildHandler({
  required AuthService auth,
  required SyncService sync,
  required Future<bool> Function() isHealthy,
  void Function(String) log = print,
  bool trustProxy = false,
}) {
  final authLimiter = RateLimiter(
    limit: 30,
    window: const Duration(minutes: 1),
  );

  Future<DeviceSession> session(Request request) {
    final header = request.headers['authorization'];
    final token = header != null && header.startsWith('Bearer ')
        ? header.substring(7).trim()
        : null;
    return auth.authenticate(token);
  }

  void limitAuth(Request request) {
    if (!authLimiter.allow(clientAddress(request, trustProxy: trustProxy))) {
      throw const ApiException(429, 'too_many_requests');
    }
  }

  final router = Router()
    ..get('/health', (Request request) async {
      return await isHealthy()
          ? Response.ok('ok')
          : Response(503, body: 'database unavailable');
    })
    ..get(SyncApi.info, (Request request) {
      return jsonResponse(
        ServerInfo(
          version: serverVersion,
          registration: auth.registration,
          serverTime: sync.serverTime,
        ).toJson(),
      );
    })
    ..post(SyncApi.prelogin, (Request request) async {
      limitAuth(request);
      final body = PreloginRequest.fromJson(await readJson(request));
      return jsonResponse((await auth.prelogin(body)).toJson());
    })
    ..post(SyncApi.register, (Request request) async {
      limitAuth(request);
      final body = RegisterRequest.fromJson(await readJson(request));
      return jsonResponse((await auth.register(body)).toJson(), status: 201);
    })
    ..post(SyncApi.login, (Request request) async {
      limitAuth(request);
      final body = LoginRequest.fromJson(await readJson(request));
      return jsonResponse((await auth.login(body)).toJson());
    })
    ..post(SyncApi.logout, (Request request) async {
      await auth.logout(await session(request));
      return Response(204);
    })
    ..post(SyncApi.password, (Request request) async {
      limitAuth(request);
      final current = await session(request);
      final body = ChangePasswordRequest.fromJson(await readJson(request));
      await auth.changePassword(current, body);
      return Response(204);
    })
    ..get(SyncApi.devices, (Request request) async {
      final devices = await auth.devices(await session(request));
      return jsonResponse([for (final device in devices) device.toJson()]);
    })
    ..delete('${SyncApi.devices}/<id>', (Request request, String id) async {
      await auth.removeDevice(await session(request), id);
      return Response(204);
    })
    ..post(SyncApi.push, (Request request) async {
      final current = await session(request);
      final body = PushRequest.fromJson(await readJson(request));
      return jsonResponse((await sync.push(current, body)).toJson());
    })
    ..get(SyncApi.pull, (Request request) async {
      final current = await session(request);
      final query = request.url.queryParameters;
      final since = int.tryParse(query['since'] ?? '0');
      final limit = int.tryParse(query['limit'] ?? '${SyncApi.maxBatch}');
      if (since == null || limit == null) {
        throw const ApiException.badRequest('since and limit are numbers');
      }
      return jsonResponse(
        (await sync.pull(current, since: since, limit: limit)).toJson(),
      );
    });

  return const Pipeline()
      .addMiddleware(requestLog(log, trustProxy: trustProxy))
      .addMiddleware(cors())
      .addMiddleware(errors(log))
      .addHandler(router.call);
}
