import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:postgres/postgres.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

import '../data/device_repository.dart';
import '../data/household_repository.dart';
import '../data/invite_repository.dart';
import '../domain/api_exception.dart';
import '../domain/household.dart';
import 'secrets.dart';

/// Accounts, sign-in and device sessions (SYNC-5, SYNC-8).
final class AuthService {
  AuthService({
    required this._pool,
    required this._households,
    required this._devices,
    required this._invites,
    required this.registration,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Pool<void> _pool;
  final HouseholdRepository _households;
  final DeviceRepository _devices;
  final InviteRepository _invites;
  final RegistrationMode registration;
  final DateTime Function() _now;

  /// Failed sign-ins before the account is locked for a while.
  static const freeAttempts = 5;

  static final _usernamePattern = RegExp(r'^[a-z0-9][a-z0-9._@-]{2,63}$');

  /// Lower case and trimmed, so `Familie` and `familie ` are one account.
  static String normalizeUsername(String username) =>
      username.trim().toLowerCase();

  Future<PreloginResponse> prelogin(PreloginRequest request) async {
    final username = normalizeUsername(request.username);
    final household = await _households.findByUsername(username);
    if (household != null) {
      return PreloginResponse(salt: household.salt, kdf: household.kdf);
    }
    // Stable made-up salt, so unknown names look like known ones.
    final secret = await _households.preloginSecret();
    final fake = Hmac(sha256, secret).convert(utf8.encode(username)).bytes;
    return PreloginResponse(
      salt: base64Encode(fake.sublist(0, 16)),
      kdf: const KdfParams(),
    );
  }

  Future<SessionResponse> register(RegisterRequest request) async {
    if (registration == RegistrationMode.closed) {
      throw const ApiException(403, 'registration_closed');
    }
    final username = normalizeUsername(request.username);
    if (!_usernamePattern.hasMatch(username)) {
      throw const ApiException(400, 'invalid_username');
    }
    final credentials = _credentials(
      authKey: request.authKey,
      salt: request.salt,
      kdf: request.kdf,
      wrappedDataKey: request.wrappedDataKey,
    );
    final deviceName = _deviceName(request.deviceName);
    final inviteCode = normalizeInviteCode(request.inviteCode ?? '');
    if (registration == RegistrationMode.invite && inviteCode.isEmpty) {
      throw const ApiException(403, 'invite_required');
    }

    final token = randomToken();
    final deviceId = await _pool.runTx((tx) async {
      final id = await _households.create(tx, username, credentials);
      if (id == null) throw const ApiException(409, 'username_taken');
      if (registration == RegistrationMode.invite &&
          !await _invites.consume(tx, tokenHash(inviteCode), id)) {
        throw const ApiException(403, 'invalid_invite');
      }
      return _devices.create(
        tx,
        householdId: id,
        name: deviceName,
        tokenHash: tokenHash(token),
      );
    });
    return SessionResponse(
      token: token,
      deviceId: deviceId,
      wrappedDataKey: credentials.wrappedDataKey,
    );
  }

  Future<SessionResponse> login(LoginRequest request) async {
    final household = await _verify(request.username, request.authKey);
    final token = randomToken();
    final deviceId = await _devices.create(
      _pool,
      householdId: household.id,
      name: _deviceName(request.deviceName),
      tokenHash: tokenHash(token),
    );
    return SessionResponse(
      token: token,
      deviceId: deviceId,
      wrappedDataKey: household.wrappedDataKey,
    );
  }

  /// The session behind a bearer [token].
  Future<DeviceSession> authenticate(String? token) async {
    if (token == null || token.isEmpty) {
      throw const ApiException.unauthorized();
    }
    final session = await _devices.findByTokenHash(tokenHash(token));
    if (session == null) throw const ApiException.unauthorized();
    return session;
  }

  Future<void> logout(DeviceSession session) =>
      _devices.delete(session.householdId, session.deviceId);

  Future<void> changePassword(
    DeviceSession session,
    ChangePasswordRequest request,
  ) async {
    final household = await _households.findById(session.householdId);
    if (household == null) throw const ApiException.unauthorized();
    await _verify(household.username, request.currentAuthKey);
    await _households.updateCredentials(
      household.id,
      _credentials(
        authKey: request.authKey,
        salt: request.salt,
        kdf: request.kdf,
        wrappedDataKey: request.wrappedDataKey,
      ),
    );
  }

  Future<List<DeviceInfo>> devices(DeviceSession session) async => [
    for (final device in await _devices.list(session.householdId))
      DeviceInfo(
        id: device.id,
        name: device.name,
        lastSeen: device.lastSeen.millisecondsSinceEpoch,
        current: device.id == session.deviceId,
      ),
  ];

  Future<void> removeDevice(DeviceSession session, String deviceId) async {
    if (!await _devices.delete(session.householdId, deviceId)) {
      throw const ApiException.notFound();
    }
  }

  /// Checks the authentication key with a growing lock after
  /// [freeAttempts] failures (1, 2, 4 ... up to 60 minutes).
  Future<Household> _verify(String username, String authKey) async {
    final household = await _households.findByUsername(
      normalizeUsername(username),
    );
    final key = decodeKey(authKey, 32);
    if (household == null || key == null) {
      throw const ApiException.invalidCredentials();
    }
    final now = _now();
    final lockedUntil = household.lockedUntil;
    if (lockedUntil != null && lockedUntil.isAfter(now)) {
      throw ApiException(
        429,
        'too_many_attempts',
        'Locked until ${lockedUntil.toUtc().toIso8601String()}',
      );
    }
    if (!constantTimeEquals(sha256.convert(key).bytes, household.authHash)) {
      final failures = household.failedLogins + 1;
      final lockMinutes = failures < freeAttempts
          ? 0
          : min(60, 1 << min(6, failures - freeAttempts));
      await _households.recordFailedLogin(
        household.id,
        lockMinutes == 0 ? null : now.add(Duration(minutes: lockMinutes)),
      );
      throw const ApiException.invalidCredentials();
    }
    await _households.clearFailedLogins(household.id);
    return household;
  }

  Credentials _credentials({
    required String authKey,
    required String salt,
    required KdfParams kdf,
    required String wrappedDataKey,
  }) {
    final key = decodeKey(authKey, 32);
    if (key == null) throw const ApiException.badRequest('authKey');
    if (decodeKey(salt, 16) == null) {
      throw const ApiException.badRequest('salt');
    }
    if (!kdf.isAcceptable) throw const ApiException.badRequest('kdf');
    if (wrappedDataKey.isEmpty || wrappedDataKey.length > 200) {
      throw const ApiException.badRequest('wrappedDataKey');
    }
    return Credentials(
      authHash: sha256.convert(key).bytes,
      salt: salt,
      kdf: kdf,
      wrappedDataKey: wrappedDataKey,
    );
  }

  static String _deviceName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Device';
    return trimmed.length > 64 ? trimmed.substring(0, 64) : trimmed;
  }
}
