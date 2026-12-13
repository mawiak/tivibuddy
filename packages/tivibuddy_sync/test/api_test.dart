import 'package:test/test.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

void main() {
  test('requests and responses round-trip through JSON', () {
    const register = RegisterRequest(
      username: 'home',
      authKey: 'a',
      salt: 's',
      kdf: KdfParams(),
      wrappedDataKey: 'w',
      deviceName: 'Fire TV',
    );
    final copy = RegisterRequest.fromJson(register.toJson());
    expect(copy.toJson(), register.toJson());
    expect(register.toJson().containsKey('inviteCode'), isFalse);

    const pull = PullResponse(
      records: [
        SyncRecord(
          entity: 'profile',
          id: 'p',
          fields: {'name': SyncField('A', Hlc(1, 0, 'n'))},
        ),
      ],
      cursor: 7,
      hasMore: true,
      serverTime: 99,
    );
    expect(PullResponse.fromJson(pull.toJson()).toJson(), pull.toJson());

    const info = ServerInfo(
      version: '0.1.0',
      registration: RegistrationMode.invite,
      serverTime: 5,
    );
    expect(
      ServerInfo.fromJson(info.toJson()).registration,
      RegistrationMode.invite,
    );
    expect(
      PushResponse.fromJson(const PushResponse(serverTime: 1).toJson())
          .restamped,
      isEmpty,
    );
  });

  test('missing fields are format errors', () {
    expect(
      () => LoginRequest.fromJson({'username': 'x'}),
      throwsFormatException,
    );
    expect(() => PushRequest.fromJson('nope'), throwsFormatException);
  });
}
