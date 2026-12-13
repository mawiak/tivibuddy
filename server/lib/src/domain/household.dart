import 'package:tivibuddy_sync/tivibuddy_sync.dart';

/// A household account (SYNC-5).
final class Household {
  const Household({
    required this.id,
    required this.username,
    required this.authHash,
    required this.salt,
    required this.kdf,
    required this.wrappedDataKey,
    required this.failedLogins,
    required this.lockedUntil,
  });

  final String id;
  final String username;

  /// SHA-256 of the authentication key.
  final List<int> authHash;

  /// Salt for the key derivation, base64.
  final String salt;
  final KdfParams kdf;
  final String wrappedDataKey;

  /// Failed sign-ins since the last successful one.
  final int failedLogins;

  /// No sign-in before this time after too many failures.
  final DateTime? lockedUntil;
}

/// Fields of a new household or of a password change.
final class Credentials {
  const Credentials({
    required this.authHash,
    required this.salt,
    required this.kdf,
    required this.wrappedDataKey,
  });

  final List<int> authHash;
  final String salt;
  final KdfParams kdf;
  final String wrappedDataKey;
}

/// The household and device behind a device token.
final class DeviceSession {
  const DeviceSession({required this.householdId, required this.deviceId});

  final String householdId;
  final String deviceId;
}
