import 'package:cryptography/cryptography.dart';
import 'package:test/test.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

// Small parameters keep the tests fast; the defaults are checked apart.
const _fast = KdfParams(memoryKib: 64, iterations: 1);

void main() {
  final salt = List<int>.generate(16, (i) => i);

  test('two devices with the same password derive the same keys', () async {
    final tv = await AccountKeys.derive(
      password: 'secret',
      salt: salt,
      params: _fast,
    );
    final phone = await AccountKeys.derive(
      password: 'secret',
      salt: salt,
      params: _fast,
    );
    expect(phone.authKeyBase64, tv.authKeyBase64);
    expect(
      await phone.encryptionKey.extractBytes(),
      await tv.encryptionKey.extractBytes(),
    );
  });

  test('the auth key does not reveal the encryption key', () async {
    final keys = await AccountKeys.derive(
      password: 'secret',
      salt: salt,
      params: _fast,
    );
    expect(keys.authKey, isNot(await keys.encryptionKey.extractBytes()));
  });

  test('another password or salt derives other keys', () async {
    final base = await AccountKeys.derive(
      password: 'secret',
      salt: salt,
      params: _fast,
    );
    final otherPassword = await AccountKeys.derive(
      password: 'Secret',
      salt: salt,
      params: _fast,
    );
    final otherSalt = await AccountKeys.derive(
      password: 'secret',
      salt: [...salt.reversed],
      params: _fast,
    );
    expect(otherPassword.authKeyBase64, isNot(base.authKeyBase64));
    expect(otherSalt.authKeyBase64, isNot(base.authKeyBase64));
  });

  test('a playlist password survives the trip through the server', () async {
    final keys = await AccountKeys.derive(
      password: 'secret',
      salt: salt,
      params: _fast,
    );
    // First device: new data key, wrapped for the server.
    final dataKey = SecretBoxes.newDataKey();
    final wrapped = await SecretBoxes.wrapDataKey(dataKey, keys.encryptionKey);
    final sealed = await SecretBoxes.sealPlaylistPassword('pw', dataKey, 'pl1');
    expect(sealed, isNot(contains('pw')));

    // Second device: same password, unwraps the data key from the server.
    final second = await AccountKeys.derive(
      password: 'secret',
      salt: salt,
      params: _fast,
    );
    final unwrapped = await SecretBoxes.unwrapDataKey(
      wrapped,
      second.encryptionKey,
    );
    expect(
      await SecretBoxes.openPlaylistPassword(sealed, unwrapped, 'pl1'),
      'pw',
    );
  });

  test('a wrong key or another playlist cannot open a password', () async {
    final dataKey = SecretBoxes.newDataKey();
    final sealed = await SecretBoxes.sealPlaylistPassword('pw', dataKey, 'pl1');
    await expectLater(
      SecretBoxes.openPlaylistPassword(sealed, dataKey, 'pl2'),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
    await expectLater(
      SecretBoxes.openPlaylistPassword(sealed, SecretBoxes.newDataKey(), 'pl1'),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
  });

  test('Argon2id matches the reference implementation', () async {
    // Computed with argon2-cffi (libargon2) for the same input.
    final key =
        await Argon2id(
          memory: KdfParams.defaultMemoryKib,
          iterations: 2,
          parallelism: 1,
          hashLength: 32,
        ).deriveKey(
          secretKey: SecretKey('password'.codeUnits),
          nonce: 'somesaltsomesalt'.codeUnits,
        );
    final hex = [
      for (final byte in await key.extractBytes())
        byte.toRadixString(16).padLeft(2, '0'),
    ].join();
    expect(
      hex,
      '2b5dc4054886ec957ef59c73b661c54dd6fb274590b278f657c6d96aac8fa6d1',
    );
  });

  test('devices refuse weak or oversized KDF parameters', () {
    expect(const KdfParams().isAcceptable, isTrue);
    expect(_fast.isAcceptable, isFalse);
    expect(const KdfParams(memoryKib: 1024 * 1024).isAcceptable, isFalse);
    expect(KdfParams.fromJson(const KdfParams().toJson()), const KdfParams());
  });

  test('the default parameters finish in reasonable time', () async {
    final watch = Stopwatch()..start();
    await AccountKeys.derive(
      password: 'secret',
      salt: salt,
      params: const KdfParams(),
    );
    // Logged to compare with the Fire TV; fails only when absurdly slow.
    // ignore: avoid_print
    print('Argon2id with defaults: ${watch.elapsedMilliseconds} ms');
    expect(watch.elapsed, lessThan(const Duration(seconds: 30)));
  });
}
