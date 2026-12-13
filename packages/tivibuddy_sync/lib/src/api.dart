import 'account_crypto.dart';
import 'record.dart';

/// Paths and limits of the sync API, version 1.
abstract final class SyncApi {
  /// Prefix of all paths.
  static const base = '/api/v1';

  /// `GET`: [ServerInfo], no authentication.
  static const info = '$base/info';

  /// `POST` [PreloginRequest]: [PreloginResponse].
  static const prelogin = '$base/auth/prelogin';

  /// `POST` [RegisterRequest]: [SessionResponse].
  static const register = '$base/auth/register';

  /// `POST` [LoginRequest]: [SessionResponse].
  static const login = '$base/auth/login';

  /// `POST`: ends the session of the calling device.
  static const logout = '$base/auth/logout';

  /// `POST` [ChangePasswordRequest].
  static const password = '$base/auth/password';

  /// `GET`: list of [DeviceInfo]. `DELETE $devices/<id>` signs one out.
  static const devices = '$base/devices';

  /// `POST` [PushRequest]: [PushResponse].
  static const push = '$base/sync/push';

  /// `GET ?since=<cursor>&limit=<n>`: [PullResponse].
  static const pull = '$base/sync/pull';

  /// Most records in one push or pull.
  static const maxBatch = 500;

  /// Largest field value in characters (an avatar image as base64).
  static const maxValueLength = 512 * 1024;

  /// How far a stamp may lie in the future before the server replaces it.
  static const maxClockSkew = Duration(minutes: 5);
}

/// How new accounts are created on a server (SYNC-8).
enum RegistrationMode {
  /// Anyone who reaches the server can register.
  open,

  /// Registration needs a one-time invite code from the operator.
  invite,

  /// No new accounts.
  closed,
}

String _string(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String) throw FormatException('Missing text "$key"');
  return value;
}

String? _optionalString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value != null && value is! String) {
    throw FormatException('"$key" must be text');
  }
  return value as String?;
}

int _int(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! int) throw FormatException('Missing number "$key"');
  return value;
}

Map<String, Object?> _object(Object? json) {
  if (json is! Map<String, Object?>) {
    throw const FormatException('Expected an object');
  }
  return json;
}

List<SyncRecord> _records(Map<String, Object?> json) {
  final value = json['records'];
  if (value is! List<Object?>) throw const FormatException('Missing records');
  return [for (final record in value) SyncRecord.fromJson(record)];
}

/// Public facts about a server.
final class ServerInfo {
  /// Creates server facts.
  const ServerInfo({
    required this.version,
    required this.registration,
    required this.serverTime,
  });

  /// Reads the wire form.
  factory ServerInfo.fromJson(Object? json) {
    final map = _object(json);
    return ServerInfo(
      version: _string(map, 'version'),
      registration: RegistrationMode.values.byName(
        _string(map, 'registration'),
      ),
      serverTime: _int(map, 'serverTime'),
    );
  }

  /// Server version.
  final String version;

  /// Registration mode.
  final RegistrationMode registration;

  /// Server clock in milliseconds since the epoch.
  final int serverTime;

  /// Wire form.
  Map<String, Object?> toJson() => {
    'version': version,
    'registration': registration.name,
    'serverTime': serverTime,
  };
}

/// Asks for the salt and KDF parameters of an account.
final class PreloginRequest {
  /// Creates a request.
  const PreloginRequest(this.username);

  /// Reads the wire form.
  factory PreloginRequest.fromJson(Object? json) =>
      PreloginRequest(_string(_object(json), 'username'));

  /// Account name.
  final String username;

  /// Wire form.
  Map<String, Object?> toJson() => {'username': username};
}

/// Salt and KDF parameters of an account. The server answers with stable
/// made-up values for unknown names, so names cannot be probed.
final class PreloginResponse {
  /// Creates a response.
  const PreloginResponse({required this.salt, required this.kdf});

  /// Reads the wire form.
  factory PreloginResponse.fromJson(Object? json) {
    final map = _object(json);
    return PreloginResponse(
      salt: _string(map, 'salt'),
      kdf: KdfParams.fromJson(map['kdf']),
    );
  }

  /// Salt, base64.
  final String salt;

  /// Argon2id parameters.
  final KdfParams kdf;

  /// Wire form.
  Map<String, Object?> toJson() => {'salt': salt, 'kdf': kdf.toJson()};
}

/// Creates a household account.
final class RegisterRequest {
  /// Creates a request.
  const RegisterRequest({
    required this.username,
    required this.authKey,
    required this.salt,
    required this.kdf,
    required this.wrappedDataKey,
    required this.deviceName,
    this.inviteCode,
  });

  /// Reads the wire form.
  factory RegisterRequest.fromJson(Object? json) {
    final map = _object(json);
    return RegisterRequest(
      username: _string(map, 'username'),
      authKey: _string(map, 'authKey'),
      salt: _string(map, 'salt'),
      kdf: KdfParams.fromJson(map['kdf']),
      wrappedDataKey: _string(map, 'wrappedDataKey'),
      deviceName: _string(map, 'deviceName'),
      inviteCode: _optionalString(map, 'inviteCode'),
    );
  }

  /// Account name.
  final String username;

  /// Authentication key, base64.
  final String authKey;

  /// Salt, base64.
  final String salt;

  /// Argon2id parameters.
  final KdfParams kdf;

  /// Data key wrapped with the encryption key.
  final String wrappedDataKey;

  /// Name of the registering device.
  final String deviceName;

  /// Invite code, when the server asks for one.
  final String? inviteCode;

  /// Wire form.
  Map<String, Object?> toJson() => {
    'username': username,
    'authKey': authKey,
    'salt': salt,
    'kdf': kdf.toJson(),
    'wrappedDataKey': wrappedDataKey,
    'deviceName': deviceName,
    'inviteCode': ?inviteCode,
  };
}

/// Signs a device in.
final class LoginRequest {
  /// Creates a request.
  const LoginRequest({
    required this.username,
    required this.authKey,
    required this.deviceName,
  });

  /// Reads the wire form.
  factory LoginRequest.fromJson(Object? json) {
    final map = _object(json);
    return LoginRequest(
      username: _string(map, 'username'),
      authKey: _string(map, 'authKey'),
      deviceName: _string(map, 'deviceName'),
    );
  }

  /// Account name.
  final String username;

  /// Authentication key, base64.
  final String authKey;

  /// Name of the device.
  final String deviceName;

  /// Wire form.
  Map<String, Object?> toJson() => {
    'username': username,
    'authKey': authKey,
    'deviceName': deviceName,
  };
}

/// A signed-in device session.
final class SessionResponse {
  /// Creates a response.
  const SessionResponse({
    required this.token,
    required this.deviceId,
    required this.wrappedDataKey,
  });

  /// Reads the wire form.
  factory SessionResponse.fromJson(Object? json) {
    final map = _object(json);
    return SessionResponse(
      token: _string(map, 'token'),
      deviceId: _string(map, 'deviceId'),
      wrappedDataKey: _string(map, 'wrappedDataKey'),
    );
  }

  /// Bearer token of the device; keep it in secure storage.
  final String token;

  /// Id of the device session on the server.
  final String deviceId;

  /// Data key wrapped with the encryption key.
  final String wrappedDataKey;

  /// Wire form.
  Map<String, Object?> toJson() => {
    'token': token,
    'deviceId': deviceId,
    'wrappedDataKey': wrappedDataKey,
  };
}

/// Changes the account password. The data key stays the same and is only
/// wrapped again. Needs the current password as well as the session, so a
/// stolen device token cannot lock the household out.
final class ChangePasswordRequest {
  /// Creates a request.
  const ChangePasswordRequest({
    required this.currentAuthKey,
    required this.authKey,
    required this.salt,
    required this.kdf,
    required this.wrappedDataKey,
  });

  /// Reads the wire form.
  factory ChangePasswordRequest.fromJson(Object? json) {
    final map = _object(json);
    return ChangePasswordRequest(
      currentAuthKey: _string(map, 'currentAuthKey'),
      authKey: _string(map, 'authKey'),
      salt: _string(map, 'salt'),
      kdf: KdfParams.fromJson(map['kdf']),
      wrappedDataKey: _string(map, 'wrappedDataKey'),
    );
  }

  /// Authentication key of the current password, base64.
  final String currentAuthKey;

  /// New authentication key, base64.
  final String authKey;

  /// New salt, base64.
  final String salt;

  /// Argon2id parameters.
  final KdfParams kdf;

  /// Data key wrapped with the new encryption key.
  final String wrappedDataKey;

  /// Wire form.
  Map<String, Object?> toJson() => {
    'currentAuthKey': currentAuthKey,
    'authKey': authKey,
    'salt': salt,
    'kdf': kdf.toJson(),
    'wrappedDataKey': wrappedDataKey,
  };
}

/// A device signed in to the account.
final class DeviceInfo {
  /// Creates device facts.
  const DeviceInfo({
    required this.id,
    required this.name,
    required this.lastSeen,
    required this.current,
  });

  /// Reads the wire form.
  factory DeviceInfo.fromJson(Object? json) {
    final map = _object(json);
    return DeviceInfo(
      id: _string(map, 'id'),
      name: _string(map, 'name'),
      lastSeen: _int(map, 'lastSeen'),
      current: map['current'] == true,
    );
  }

  /// Session id.
  final String id;

  /// Device name given at sign-in.
  final String name;

  /// Last request, milliseconds since the epoch.
  final int lastSeen;

  /// Whether this is the asking device.
  final bool current;

  /// Wire form.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'lastSeen': lastSeen,
    'current': current,
  };
}

/// Changed records of a device.
final class PushRequest {
  /// Creates a request.
  const PushRequest(this.records);

  /// Reads the wire form.
  factory PushRequest.fromJson(Object? json) =>
      PushRequest(_records(_object(json)));

  /// Records with the changed fields only.
  final List<SyncRecord> records;

  /// Wire form.
  Map<String, Object?> toJson() => {
    'records': [for (final record in records) record.toJson()],
  };
}

/// Answer to a push.
final class PushResponse {
  /// Creates a response.
  const PushResponse({required this.serverTime, this.restamped = const []});

  /// Reads the wire form.
  factory PushResponse.fromJson(Object? json) {
    final map = _object(json);
    return PushResponse(
      serverTime: _int(map, 'serverTime'),
      restamped: map.containsKey('records') ? _records(map) : const [],
    );
  }

  /// Server clock in milliseconds since the epoch.
  final int serverTime;

  /// Fields whose stamp lay too far in the future and was replaced by the
  /// server. The device must take these stamps as they are.
  final List<SyncRecord> restamped;

  /// Wire form.
  Map<String, Object?> toJson() => {
    'serverTime': serverTime,
    if (restamped.isNotEmpty)
      'records': [for (final record in restamped) record.toJson()],
  };
}

/// Records changed after a cursor.
final class PullResponse {
  /// Creates a response.
  const PullResponse({
    required this.records,
    required this.cursor,
    required this.hasMore,
    required this.serverTime,
  });

  /// Reads the wire form.
  factory PullResponse.fromJson(Object? json) {
    final map = _object(json);
    return PullResponse(
      records: _records(map),
      cursor: _int(map, 'cursor'),
      hasMore: map['hasMore'] == true,
      serverTime: _int(map, 'serverTime'),
    );
  }

  /// Changed records with all fields.
  final List<SyncRecord> records;

  /// Pass as `since` in the next pull.
  final int cursor;

  /// Whether another pull would return more records right away.
  final bool hasMore;

  /// Server clock in milliseconds since the epoch.
  final int serverTime;

  /// Wire form.
  Map<String, Object?> toJson() => {
    'records': [for (final record in records) record.toJson()],
    'cursor': cursor,
    'hasMore': hasMore,
    'serverTime': serverTime,
  };
}

/// Error body of every failed request.
final class ApiError {
  /// Creates an error.
  const ApiError(this.code, [this.message]);

  /// Reads the wire form.
  factory ApiError.fromJson(Object? json) {
    final map = _object(json);
    return ApiError(_string(map, 'code'), _optionalString(map, 'message'));
  }

  /// Stable machine-readable code, for example `invalid_credentials`.
  final String code;

  /// Explanation for logs; never shown as UI text.
  final String? message;

  /// Wire form.
  Map<String, Object?> toJson() => {'code': code, 'message': ?message};

  @override
  String toString() => 'ApiError($code${message == null ? '' : ': $message'})';
}
