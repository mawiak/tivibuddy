import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Argon2id parameters of an account. Stored by the server and handed to
/// every device that signs in, so all devices derive the same keys.
final class KdfParams {
  /// Creates parameters.
  const KdfParams({
    this.memoryKib = defaultMemoryKib,
    this.iterations = defaultIterations,
    this.parallelism = 1,
  });

  /// Reads the wire form.
  factory KdfParams.fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw const FormatException('KDF parameters must be an object');
    }
    final memory = json['m'];
    final iterations = json['t'];
    final parallelism = json['p'];
    if (memory is! int || iterations is! int || parallelism is! int) {
      throw const FormatException('KDF parameters need m, t and p');
    }
    return KdfParams(
      memoryKib: memory,
      iterations: iterations,
      parallelism: parallelism,
    );
  }

  /// OWASP minimum for Argon2id; small enough for a 1 GB Fire TV Stick.
  static const defaultMemoryKib = 19 * 1024;

  /// Passes over the memory.
  static const defaultIterations = 2;

  /// Memory in KiB.
  final int memoryKib;

  /// Number of passes.
  final int iterations;

  /// Number of lanes.
  final int parallelism;

  /// Whether the parameters are strong enough and small enough for the
  /// weakest device. Devices refuse others, so a server cannot weaken or
  /// exhaust them.
  bool get isAcceptable =>
      memoryKib >= defaultMemoryKib &&
      memoryKib <= 128 * 1024 &&
      iterations >= defaultIterations &&
      iterations <= 10 &&
      parallelism >= 1 &&
      parallelism <= 4;

  /// Wire form.
  Map<String, Object?> toJson() => {
    'm': memoryKib,
    't': iterations,
    'p': parallelism,
  };

  @override
  bool operator ==(Object other) =>
      other is KdfParams &&
      other.memoryKib == memoryKib &&
      other.iterations == iterations &&
      other.parallelism == parallelism;

  @override
  int get hashCode => Object.hash(memoryKib, iterations, parallelism);
}

/// Keys derived from the account password on a device (SYNC-6).
///
/// The password never leaves the device. [authKey] proves the password to
/// the server; [encryptionKey] never leaves the device and wraps the data
/// key that encrypts playlist passwords.
final class AccountKeys {
  const AccountKeys._(this.authKey, this.encryptionKey);

  /// Derives the keys from [password] and the account [salt]. Slow on
  /// purpose (Argon2id); run it off the UI isolate.
  static Future<AccountKeys> derive({
    required String password,
    required List<int> salt,
    required KdfParams params,
  }) async {
    final argon = Argon2id(
      memory: params.memoryKib,
      iterations: params.iterations,
      parallelism: params.parallelism,
      hashLength: 32,
    );
    final master = await argon.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    final auth = await hkdf.deriveKey(
      secretKey: master,
      info: utf8.encode('tivibuddy/auth'),
    );
    final encryption = await hkdf.deriveKey(
      secretKey: master,
      info: utf8.encode('tivibuddy/encryption'),
    );
    return AccountKeys._(
      Uint8List.fromList(await auth.extractBytes()),
      encryption,
    );
  }

  /// Sent to the server at sign-in; the server stores only a hash of it.
  final Uint8List authKey;

  /// Wraps the data key. Never sent anywhere.
  final SecretKey encryptionKey;

  /// [authKey] as base64 for the API.
  String get authKeyBase64 => base64Encode(authKey);
}

/// Encrypts and decrypts secrets with AES-256-GCM.
abstract final class SecretBoxes {
  static final _aes = AesGcm.with256bits();
  static final _random = Random.secure();

  /// Random bytes, for salts and data keys.
  static Uint8List randomBytes(int length) =>
      Uint8List.fromList(List.generate(length, (_) => _random.nextInt(256)));

  /// New random salt for an account.
  static Uint8List newSalt() => randomBytes(16);

  /// New random data key for an account.
  static SecretKey newDataKey() => SecretKey(randomBytes(32));

  /// Encrypts [plain] with [key]; [context] is bound to the result (for
  /// example the playlist id), so a ciphertext cannot be moved elsewhere.
  /// Returns base64 of nonce, ciphertext and tag.
  static Future<String> seal(
    List<int> plain,
    SecretKey key, {
    required String context,
  }) async {
    final box = await _aes.encrypt(
      plain,
      secretKey: key,
      aad: utf8.encode(context),
    );
    return base64Encode(box.concatenation());
  }

  /// Reverses [seal]. Throws [SecretBoxAuthenticationError] for a wrong key
  /// or context, or changed data.
  static Future<List<int>> open(
    String sealed,
    SecretKey key, {
    required String context,
  }) {
    final box = SecretBox.fromConcatenation(
      base64Decode(sealed),
      nonceLength: _aes.nonceLength,
      macLength: _aes.macAlgorithm.macLength,
    );
    return _aes.decrypt(box, secretKey: key, aad: utf8.encode(context));
  }

  /// Wraps [dataKey] with the account [encryptionKey] for the server.
  static Future<String> wrapDataKey(
    SecretKey dataKey,
    SecretKey encryptionKey,
  ) async =>
      seal(await dataKey.extractBytes(), encryptionKey, context: 'data-key');

  /// Unwraps a data key wrapped by [wrapDataKey].
  static Future<SecretKey> unwrapDataKey(
    String wrapped,
    SecretKey encryptionKey,
  ) async => SecretKey(await open(wrapped, encryptionKey, context: 'data-key'));

  /// Encrypts the password of playlist [playlistId].
  static Future<String> sealPlaylistPassword(
    String password,
    SecretKey dataKey,
    String playlistId,
  ) => seal(utf8.encode(password), dataKey, context: 'playlist/$playlistId');

  /// Decrypts a password sealed by [sealPlaylistPassword].
  static Future<String> openPlaylistPassword(
    String sealed,
    SecretKey dataKey,
    String playlistId,
  ) async =>
      utf8.decode(await open(sealed, dataKey, context: 'playlist/$playlistId'));
}
