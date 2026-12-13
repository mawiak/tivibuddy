import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Secure storage of the platform (PL-4) with the options all stores share.
///
/// On macOS the login keychain is used instead of the data protection
/// keychain: the latter needs a keychain access group entitlement from a
/// signed developer team and fails with -34018 in other builds.
FlutterSecureStorage appSecureStorage() => const FlutterSecureStorage(
  mOptions: MacOsOptions(usesDataProtectionKeychain: false),
);
