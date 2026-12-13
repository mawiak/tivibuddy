import 'package:tivibuddy_sync/tivibuddy_sync.dart';

/// The sync server as the app sees it (SYNC-4). Calls that need a session
/// use the token set with [token].
abstract interface class SyncRemote {
  /// Device token of the signed-in account.
  abstract String? token;

  Future<ServerInfo> info();

  Future<PreloginResponse> prelogin(PreloginRequest request);

  Future<SessionResponse> register(RegisterRequest request);

  Future<SessionResponse> login(LoginRequest request);

  Future<void> logout();

  Future<PushResponse> push(PushRequest request);

  Future<PullResponse> pull({required int since, int limit});

  Future<List<DeviceInfo>> devices();

  Future<void> removeDevice(String id);
}

/// The server answered with an error.
final class SyncRemoteException implements Exception {
  const SyncRemoteException(this.status, this.code);

  final int status;

  /// `ApiError.code`, for example `invalid_credentials`.
  final String code;

  /// The session is gone (device removed, password reset).
  bool get isUnauthorized => status == 401 && code == 'unauthorized';

  @override
  String toString() => 'SyncRemoteException($status $code)';
}

/// The server could not be reached (offline, wrong address, timeout).
final class SyncUnreachableException implements Exception {
  const SyncUnreachableException(this.cause);

  final Object cause;

  @override
  String toString() => 'SyncUnreachableException($cause)';
}
