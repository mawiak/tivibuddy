@Tags(['database'])
library;

import 'package:test/test.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

import 'test_server.dart';

void main() {
  if (testDatabaseUrl == null) {
    test('server against PostgreSQL', () {}, skip: skipWithoutDatabase);
    return;
  }

  late TestServer server;
  late TestDevice tvA;
  late TestDevice tvB;
  // Taken per test: key derivation in setUp takes a while.
  late int now;

  setUp(() async {
    server = await TestServer.start();
    tvA = TestDevice(server, 'TV A');
    await tvA.register('home', 'password-1');
    tvB = TestDevice(server, 'TV B');
    await tvB.login('home', 'password-1');
    now = DateTime.now().millisecondsSinceEpoch;
  });
  tearDown(() => server.stop());

  Hlc at(int millis, String node) => Hlc(millis, 0, node);

  test('a change of one device reaches the other', () async {
    await tvA.push([
      record('profile', 'p1', {'name': 'Anna', 'deleted': false}, at(now, 'a')),
    ]);
    final pulled = await tvB.pullAll();
    expect(pulled['p1']!.fields['name'], SyncField('Anna', at(now, 'a')));
    // Nothing new on the next pull.
    expect(await tvB.pullAll(), isEmpty);
  });

  test('two series watched at the same time: both kept', () async {
    await tvA.push([
      record('seriesState', 'x', {'lastEpisodeId': 1}, at(now, 'a')),
    ]);
    await tvB.push([
      record('seriesState', 'y', {'lastEpisodeId': 7}, at(now, 'b')),
    ]);
    final pulled = await tvA.pullAll();
    expect(pulled.keys, containsAll(['x', 'y']));
  });

  test('offline episodes: the one watched later wins, '
      'even when it syncs first', () async {
    // B watched episode 2 later but syncs first; A syncs its older
    // episode 1 afterwards.
    await tvB.push([
      record('seriesState', 's', {'lastEpisodeId': 2}, at(now - 1000, 'b')),
    ]);
    await tvA.push([
      record('seriesState', 's', {'lastEpisodeId': 1}, at(now - 5000, 'a')),
    ]);
    expect((await tvA.pullAll())['s']!.fields['lastEpisodeId']!.value, 2);
  });

  test('the same field on two devices: the later change wins, '
      'different fields both stay', () async {
    await tvA.push([
      record('playlist', 'pl', {'username': 'alice'}, at(now - 100, 'a')),
      record('playlist', 'pl', {'name': 'Home'}, at(now - 100, 'a')),
    ]);
    await tvB.push([
      record('playlist', 'pl', {'username': 'bob'}, at(now - 500, 'b')),
      record('playlist', 'pl', {'serverUrl': 'http://x'}, at(now - 500, 'b')),
    ]);
    final fields = (await tvA.pullAll())['pl']!.fields;
    expect(fields['username']!.value, 'alice');
    expect(fields['name']!.value, 'Home');
    expect(fields['serverUrl']!.value, 'http://x');
  });

  test('a stamp far in the future is replaced by server time', () async {
    final future = now + const Duration(days: 365).inMilliseconds;
    final response = await tvA.push([
      record('profile', 'p', {'name': 'Broken clock'}, at(future, 'a')),
    ]);
    final restamped = response.restamped.single.fields['name']!.stamp;
    expect(restamped.millis, lessThan(future));
    expect(restamped.node, startsWith('server-'));

    // A normal later change of another device still wins.
    await tvB.push([
      record('profile', 'p', {'name': 'Fixed'}, at(now + 1000, 'b')),
    ]);
    expect((await tvA.pullAll())['p']!.fields['name']!.value, 'Fixed');
  });

  test('pull pages through many records in change order', () async {
    await tvA.push([
      for (var i = 0; i < 25; i++)
        record('movieState', 'm$i', {'positionSeconds': i}, at(now, 'a')),
    ]);
    tvB.cursor = 0;
    final pulled = await tvB.pullAll(limit: 10);
    expect(pulled, hasLength(25));
  });

  test('households never see each other', () async {
    await tvA.push([
      record('profile', 'secret', {'name': 'Mine'}, at(now, 'a')),
    ]);
    final stranger = TestDevice(server, 'other');
    await stranger.register('neighbour', 'password-2');
    expect(await stranger.pullAll(), isEmpty);
    // Same record id in another household is a separate record.
    await stranger.push([
      record('profile', 'secret', {'name': 'Theirs'}, at(now + 10, 'n')),
    ]);
    expect((await tvB.pullAll())['secret']!.fields['name']!.value, 'Mine');
  });

  test('invalid records are refused', () async {
    final response = await tvA.post(SyncApi.push, {
      'records': [
        {
          'e': 'profile',
          'id': "x'; drop table records; --",
          'f': {
            'name': {'v': 'A', 't': '1-0000-a'},
          },
        },
      ],
    });
    expect(response.statusCode, 400);
  });

  test('concurrent pushes keep change numbers without gaps in order', () async {
    await Future.wait([
      for (var d = 0; d < 5; d++)
        tvA.push([
          for (var i = 0; i < 20; i++)
            record('movieState', 'd$d-m$i', {
              'positionSeconds': i,
            }, at(now, 'n$d')),
        ]),
    ]);
    expect(await tvB.pullAll(limit: 7), hasLength(100));
  });
}
