import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:shelf/shelf.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

import '../domain/api_exception.dart';

/// Largest request body (a full push with avatar images).
const maxBodyBytes = 16 * 1024 * 1024;

Response jsonResponse(Object? body, {int status = 200}) => Response(
  status,
  body: jsonEncode(body),
  headers: {HttpHeaders.contentTypeHeader: 'application/json'},
);

Response errorResponse(int status, String code, [String? message]) =>
    jsonResponse(ApiError(code, message).toJson(), status: status);

/// Reads a JSON body of at most [maxBodyBytes].
Future<Object?> readJson(Request request) async {
  final length = request.contentLength;
  if (length != null && length > maxBodyBytes) {
    throw const ApiException(413, 'body_too_large');
  }
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in request.read()) {
    bytes.add(chunk);
    if (bytes.length > maxBodyBytes) {
      throw const ApiException(413, 'body_too_large');
    }
  }
  try {
    return jsonDecode(utf8.decode(bytes.takeBytes()));
  } on FormatException {
    throw const ApiException.badRequest('Body is not JSON');
  }
}

/// Turns exceptions into JSON errors; never leaks internals.
Middleware errors(void Function(String) log) =>
    (inner) => (request) async {
      try {
        return await inner(request);
      } on ApiException catch (error) {
        return errorResponse(error.status, error.code, error.message);
      } on FormatException catch (error) {
        return errorResponse(400, 'bad_request', error.message);
      } on Object catch (error, stack) {
        log('error ${request.method} /${request.url.path}: $error\n$stack');
        return errorResponse(500, 'internal');
      }
    };

/// One line per request: method, path, status and time. Never headers,
/// bodies or query strings.
Middleware requestLog(void Function(String) log, {required bool trustProxy}) =>
    (inner) => (request) async {
      final watch = Stopwatch()..start();
      final response = await inner(request);
      log(
        '${clientAddress(request, trustProxy: trustProxy)} '
        '${request.method} /${request.url.path} ${response.statusCode} '
        '${watch.elapsedMilliseconds}ms',
      );
      return response;
    };

/// Allows the web app from other origins; it sends only bearer tokens.
Middleware cors() =>
    (inner) => (request) async {
      const headers = {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Methods': 'GET, POST, DELETE, OPTIONS',
        'Access-Control-Allow-Headers': 'Authorization, Content-Type',
        'Access-Control-Max-Age': '86400',
      };
      if (request.method == 'OPTIONS') {
        return Response.ok(null, headers: headers);
      }
      final response = await inner(request);
      return response.change(headers: headers);
    };

/// Address of the client, from `X-Forwarded-For` behind a trusted proxy.
String clientAddress(Request request, {required bool trustProxy}) {
  if (trustProxy) {
    final forwarded = request.headers['x-forwarded-for'];
    if (forwarded != null && forwarded.isNotEmpty) {
      return forwarded.split(',').first.trim();
    }
  }
  final info = request.context['shelf.io.connection_info'];
  return info is HttpConnectionInfo ? info.remoteAddress.address : '-';
}

/// Limits requests per client address within a time window. Kept per
/// instance; the account lock in the database covers several instances.
final class RateLimiter {
  RateLimiter({required this.limit, required this.window});

  final int limit;
  final Duration window;
  final _hits = <String, ({DateTime start, int count})>{};

  bool allow(String key) {
    final now = DateTime.now();
    if (_hits.length > 10000) {
      _hits.removeWhere((_, hit) => now.difference(hit.start) > window);
    }
    final hit = _hits[key];
    if (hit == null || now.difference(hit.start) > window) {
      _hits[key] = (start: now, count: 1);
      return true;
    }
    _hits[key] = (start: hit.start, count: hit.count + 1);
    return hit.count < limit;
  }
}
