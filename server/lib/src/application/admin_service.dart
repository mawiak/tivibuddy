import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

import '../data/device_repository.dart';
import '../data/household_repository.dart';
import '../data/invite_repository.dart';
import '../domain/household.dart';
import 'auth_service.dart';
import 'secrets.dart';

/// Operator commands of the server binary.
final class AdminService {
  AdminService({
    required this._households,
    required this._devices,
    required this._invites,
  });

  final HouseholdRepository _households;
  final DeviceRepository _devices;
  final InviteRepository _invites;

  /// An invite code for the first household, when the server asks for
  /// codes and has no household yet; null otherwise. Lets the operator
  /// start from the log alone (Portainer, Container Manager), since the
  /// image has no shell to run commands in.
  Future<String?> firstInvite(RegistrationMode registration) async {
    if (registration != RegistrationMode.invite) return null;
    if ((await _households.list()).isNotEmpty) return null;
    return createInvite(const Duration(days: 7));
  }

  /// Creates a one-time invite code valid for [validFor].
  Future<String> createInvite(Duration validFor) async {
    final code = randomInviteCode();
    await _invites.create(
      tokenHash(normalizeInviteCode(code)),
      DateTime.now().add(validFor),
    );
    return code;
  }

  Future<List<({String username, int devices, int records})>> accounts() =>
      _households.list();

  Future<bool> deleteAccount(String username) =>
      _households.delete(AuthService.normalizeUsername(username));

  /// Sets a new password for a household whose password is forgotten.
  /// Profiles, settings and progress stay. The old data key is lost, so all
  /// devices are signed out; when they sign in again they seal the playlist
  /// passwords they still know with the new data key.
  Future<bool> resetPassword(String username, String password) async {
    final household = await _households.findByUsername(
      AuthService.normalizeUsername(username),
    );
    if (household == null) return false;
    final salt = SecretBoxes.newSalt();
    const kdf = KdfParams();
    final keys = await AccountKeys.derive(
      password: password,
      salt: salt,
      params: kdf,
    );
    final wrapped = await SecretBoxes.wrapDataKey(
      SecretBoxes.newDataKey(),
      keys.encryptionKey,
    );
    await _households.updateCredentials(
      household.id,
      Credentials(
        authHash: sha256.convert(keys.authKey).bytes,
        salt: base64Encode(salt),
        kdf: kdf,
        wrappedDataKey: wrapped,
      ),
    );
    await _devices.deleteAll(household.id);
    return true;
  }
}
