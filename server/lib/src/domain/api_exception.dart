/// A request that cannot be served; becomes an `ApiError` response.
final class ApiException implements Exception {
  const ApiException(this.status, this.code, [this.message]);

  const ApiException.badRequest(String message)
    : this(400, 'bad_request', message);

  const ApiException.unauthorized()
    : this(401, 'unauthorized', 'Missing or invalid device token');

  const ApiException.invalidCredentials()
    : this(401, 'invalid_credentials', 'Wrong user name or password');

  const ApiException.notFound() : this(404, 'not_found');

  /// HTTP status.
  final int status;

  /// Stable machine-readable code for the app.
  final String code;

  /// Explanation for logs.
  final String? message;

  @override
  String toString() => 'ApiException($status $code: $message)';
}
