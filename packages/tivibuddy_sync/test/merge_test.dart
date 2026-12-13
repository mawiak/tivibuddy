import 'package:test/test.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

SyncField f(Object? value, int millis, [String node = 'n', int counter = 0]) =>
    SyncField(value, Hlc(millis, counter, node));

/// Applies [changes] in order, the way the server or a device does.
Map<String, SyncField> applyAll(List<Map<String, SyncField>> changes) {
  var state = <String, SyncField>{};
  for (final change in changes) {
    state = mergeFields(state, change).fields;
  }
  return state;
}

void main() {
  test('takes fields with a later stamp and keeps the others', () {
    final result = mergeFields(
      {'name': f('Old', 10), 'sortOrder': f(1, 10)},
      {'name': f('New', 20), 'sortOrder': f(5, 5)},
    );
    expect(result.fields, {'name': f('New', 20), 'sortOrder': f(1, 10)});
    expect(result.changed, {'name'});
  });

  test('adds fields the current side does not have', () {
    final result = mergeFields({}, {'name': f('A', 1)});
    expect(result.fields, {'name': f('A', 1)});
    expect(result.hasChanges, isTrue);
  });

  test('ignores an equal stamp', () {
    final result = mergeFields({'name': f('A', 1)}, {'name': f('A', 1)});
    expect(result.hasChanges, isFalse);
  });

  test('breaks exact time ties by node, the same on every side', () {
    final a = {'name': f('from a', 10, 'a')};
    final b = {'name': f('from b', 10, 'b')};
    expect(applyAll([a, b]), applyAll([b, a]));
    expect(applyAll([a, b])['name']!.value, 'from b');
  });

  test('converges whatever order changes arrive in', () {
    final changes = [
      {'name': f('A', 10, 'a'), 'username': f('u1', 10, 'a')},
      {'name': f('B', 30, 'b')},
      {'username': f('u2', 20, 'c'), 'deleted': f(false, 5, 'c')},
      {'deleted': f(true, 40, 'a')},
    ];
    final expected = applyAll(changes);
    for (final order in [
      [3, 2, 1, 0],
      [1, 3, 0, 2],
      [2, 0, 3, 1],
    ]) {
      expect(applyAll([for (final i in order) changes[i]]), expected);
    }
    expect(expected, {
      'name': f('B', 30, 'b'),
      'username': f('u2', 20, 'c'),
      'deleted': f(true, 40, 'a'),
    });
  });

  group('scenarios from docs/sync.md', () {
    test('the episode watched later continues the series, '
        'whatever device syncs first', () {
      // TV A watched episode 1 offline at 10:00, TV B episode 2 at 11:00.
      final fromA = {'lastEpisodeId': f(1, 1000, 'tv-a')};
      final fromB = {'lastEpisodeId': f(2, 2000, 'tv-b')};
      expect(applyAll([fromA, fromB])['lastEpisodeId']!.value, 2);
      expect(applyAll([fromB, fromA])['lastEpisodeId']!.value, 2);
    });

    test('the same field changed on two devices: the later change wins', () {
      final server = {'username': f('old', 1)};
      final fromA = {'username': f('alice', 50, 'tv-a')};
      final fromB = {'username': f('bob', 40, 'tv-b')};
      // B syncs first, A later; A changed it later, so A wins.
      final result = applyAll([server, fromB, fromA]);
      expect(result['username']!.value, 'alice');
      expect(applyAll([server, fromA, fromB]), result);
    });

    test('a rename and a delete: the later one wins', () {
      final rename = {'name': f('Kids', 20, 'tv-b')};
      final delete = {'deleted': f(true, 30, 'tv-a')};
      final result = applyAll([
        {'name': f('Kinder', 1), 'deleted': f(false, 1)},
        delete,
        rename,
      ]);
      expect(result['deleted']!.value, isTrue);
      expect(result['name']!.value, 'Kids');
    });
  });

  test('records round-trip through JSON', () {
    final record = SyncRecord(
      entity: 'profile',
      id: 'p1',
      fields: {'name': f('Anna', 1), 'avatarImage': f(null, 2)},
    );
    final copy = SyncRecord.fromJson(record.toJson());
    expect(copy.entity, 'profile');
    expect(copy.id, 'p1');
    expect(copy.fields, record.fields);
    expect(copy.latestStamp, const Hlc(2, 0, 'n'));
  });

  test('rejects non-scalar values', () {
    expect(
      () => SyncField.fromJson({
        'v': [1],
        't': '1-0000-a',
      }),
      throwsFormatException,
    );
  });
}
