@Tags(['database'])
library;

import 'dart:convert';

import 'package:test/test.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

import 'test_server.dart';

void main() {
  if (testDatabaseUrl == null) {
    test('server against PostgreSQL', () {}, skip: skipWithoutDatabase);
    return;
  }

  late TestServer server;

  setUp(() async => server = await TestServer.start());
  tearDown(() => server.stop());

  group('accounts', () {
    test('register on one device, sign in on another, same data key', () async {
      final tv = TestDevice(server, 'Fire TV');
      expect((await tv.register('Familie', 'secret-password')).statusCode, 201);

      final phone = TestDevice(server, 'iPhone');
      // User names ignore case and surrounding spaces.
      expect(
        (await phone.login(' familie ', 'secret-password')).statusCode,
        200,
      );
      expect(
        await phone.dataKey.extractBytes(),
        await tv.dataKey.extractBytes(),
      );

      final devices =
          TestDevice.body(await phone.get(SyncApi.devices))! as List<Object?>;
      expect(devices, hasLength(2));
      expect(
        devices.map(DeviceInfo.fromJson).where((d) => d.current).single.name,
        'iPhone',
      );
    });

    test(
      'a wrong password is refused and locks after repeated tries',
      () async {
        await TestDevice(server, 'tv').register('home', 'right-password');
        final attacker = TestDevice(server, 'x');
        for (var i = 0; i < 5; i++) {
          final response = await attacker.login('home', 'wrong-password');
          expect(response.statusCode, 401);
          expect(
            ApiError.fromJson(TestDevice.body(response)).code,
            'invalid_credentials',
          );
        }
        final locked = await attacker.login('home', 'right-password');
        expect(locked.statusCode, 429);
      },
    );

    test('unknown names get a stable made-up salt', () async {
      final device = TestDevice(server, 'x');
      Future<String> salt(String name) async => PreloginResponse.fromJson(
        TestDevice.body(
          await device.post(SyncApi.prelogin, PreloginRequest(name).toJson()),
        ),
      ).salt;
      expect(await salt('nobody'), await salt('nobody'));
      expect(await salt('nobody'), isNot(await salt('someone')));
    });

    test('a taken name is refused', () async {
      await TestDevice(server, 'a').register('home', 'password-1');
      final second = await TestDevice(
        server,
        'b',
      ).register('HOME', 'password-2');
      expect(second.statusCode, 409);
    });

    test('requests without a valid token are refused', () async {
      final device = TestDevice(server, 'x')..token = 'forged';
      expect((await device.get('${SyncApi.pull}?since=0')).statusCode, 401);
    });

    test('a removed device can no longer sync', () async {
      final tv = TestDevice(server, 'tv');
      await tv.register('home', 'password-1');
      final phone = TestDevice(server, 'phone');
      await phone.login('home', 'password-1');
      final devices =
          (TestDevice.body(await tv.get(SyncApi.devices))! as List<Object?>)
              .map(DeviceInfo.fromJson);
      final phoneId = devices.firstWhere((d) => !d.current).id;
      expect((await tv.delete('${SyncApi.devices}/$phoneId')).statusCode, 204);
      expect((await phone.get('${SyncApi.pull}?since=0')).statusCode, 401);
    });

    test(
      'changing the password keeps the data key and needs the old one',
      () async {
        final tv = TestDevice(server, 'tv');
        await tv.register('home', 'old-password');

        Future<int> change(String currentPassword) async {
          final current = await tv.keysFor('home', currentPassword);
          final salt = SecretBoxes.newSalt();
          final next = await AccountKeys.derive(
            password: 'new-password',
            salt: salt,
            params: const KdfParams(),
          );
          final response = await tv.post(
            SyncApi.password,
            ChangePasswordRequest(
              currentAuthKey: current.authKeyBase64,
              authKey: next.authKeyBase64,
              salt: base64.encode(salt),
              kdf: const KdfParams(),
              wrappedDataKey: await SecretBoxes.wrapDataKey(
                tv.dataKey,
                next.encryptionKey,
              ),
            ).toJson(),
          );
          return response.statusCode;
        }

        expect(await change('guessed'), 401);
        expect(await change('old-password'), 204);

        final phone = TestDevice(server, 'phone');
        expect((await phone.login('home', 'old-password')).statusCode, 401);
        expect((await phone.login('home', 'new-password')).statusCode, 200);
        expect(
          await phone.dataKey.extractBytes(),
          await tv.dataKey.extractBytes(),
        );
      },
    );

    test('operator reset signs devices out and gives a new data key', () async {
      final tv = TestDevice(server, 'tv');
      await tv.register('home', 'forgotten');
      await tv.push([
        record('profile', 'p1', {'name': 'Anna'}, const Hlc(1000, 0, 'tv')),
      ]);
      expect(
        await server.app.admin.resetPassword('Home', 'new-password'),
        isTrue,
      );
      expect((await tv.get('${SyncApi.pull}?since=0')).statusCode, 401);

      final phone = TestDevice(server, 'phone');
      expect((await phone.login('home', 'new-password')).statusCode, 200);
      expect(
        await phone.dataKey.extractBytes(),
        isNot(await tv.dataKey.extractBytes()),
      );
      // Profiles and progress stay.
      expect((await phone.pullAll())['p1']!.fields['name']!.value, 'Anna');
    });
  });

  group('registration modes', () {
    test('invite mode needs a valid, unused code', () async {
      await server.stop();
      server = await TestServer.start(registration: RegistrationMode.invite);
      final code = await server.app.admin.createInvite(const Duration(days: 1));
      expect(code, matches(RegExp(r'^[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$')));

      Future<String?> register(String name, String? invite) async {
        final response = await TestDevice(
          server,
          'tv',
        ).register(name, 'password-1', invite: invite);
        return response.statusCode == 201
            ? null
            : ApiError.fromJson(TestDevice.body(response)).code;
      }

      expect(await register('abc', null), 'invite_required');
      expect(await register('aaa', 'WRONG-CODE-XXXX'), 'invalid_invite');
      // Typed in lower case and without dashes is fine.
      expect(
        await register('home', code.toLowerCase().replaceAll('-', '')),
        isNull,
      );
      expect(await register('other', code), 'invalid_invite');
    });

    test('a server without households hands out a first invite', () async {
      await server.stop();
      server = await TestServer.start(registration: RegistrationMode.invite);
      final admin = server.app.admin;
      final code = await admin.firstInvite(RegistrationMode.invite);
      expect(code, isNotNull);
      expect(await admin.firstInvite(RegistrationMode.open), isNull);
      final response = await TestDevice(
        server,
        'tv',
      ).register('home', 'password-1', invite: code);
      expect(response.statusCode, 201);
      expect(await admin.firstInvite(RegistrationMode.invite), isNull);
    });

    test('closed mode refuses registration', () async {
      await server.stop();
      server = await TestServer.start(registration: RegistrationMode.closed);
      final response = await TestDevice(
        server,
        'tv',
      ).register('home', 'pw-12345');
      expect(response.statusCode, 403);
    });
  });

  test('info reports version, mode and time', () async {
    final info = ServerInfo.fromJson(
      TestDevice.body(await TestDevice(server, 'x').get(SyncApi.info)),
    );
    expect(info.registration, RegistrationMode.open);
    expect(
      (info.serverTime - DateTime.now().millisecondsSinceEpoch).abs(),
      lessThan(5000),
    );
  });
}
