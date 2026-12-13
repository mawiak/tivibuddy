import 'package:test/test.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

void main() {
  group('Hlc', () {
    test('orders by time, then counter, then node', () {
      const a = Hlc(1000, 0, 'b');
      const b = Hlc(1000, 1, 'a');
      const c = Hlc(1001, 0, 'a');
      const d = Hlc(1001, 0, 'b');
      expect([d, c, b, a]..sort(), [a, b, c, d]);
    });

    test('round-trips through text', () {
      const stamp = Hlc(1765612345678, 0x2a, 'node-1');
      expect(stamp.toString(), '1765612345678-002a-node-1');
      expect(Hlc.parse('$stamp'), stamp);
    });

    test('rejects malformed text', () {
      for (final text in ['', '1-0000', 'x-0000-n', '1-00-n', '1-0000-']) {
        expect(() => Hlc.parse(text), throwsFormatException, reason: text);
      }
    });
  });

  group('HlcClock', () {
    test('uses the wall clock when it moves forward', () {
      var wall = 1000;
      final clock = HlcClock(node: 'a', wallClock: () => wall);
      expect(clock.now(), const Hlc(1000, 0, 'a'));
      wall = 1005;
      expect(clock.now(), const Hlc(1005, 0, 'a'));
    });

    test('counts up within a millisecond and when the clock goes back', () {
      var wall = 1000;
      final clock = HlcClock(node: 'a', wallClock: () => wall);
      clock.now();
      expect(clock.now(), const Hlc(1000, 1, 'a'));
      wall = 900;
      expect(clock.now(), const Hlc(1000, 2, 'a'));
    });

    test('moves to the next millisecond when the counter is full', () {
      final clock = HlcClock(
        node: 'a',
        wallClock: () => 1000,
        last: const Hlc(1000, Hlc.maxCounter, 'a'),
      );
      expect(clock.now(), const Hlc(1001, 0, 'a'));
    });

    test('orders after received stamps', () {
      final clock = HlcClock(node: 'a', wallClock: () => 1000);
      clock.receive(const Hlc(5000, 3, 'b'));
      final next = clock.now();
      expect(next > const Hlc(5000, 3, 'b'), isTrue);
      expect(next, const Hlc(5000, 4, 'a'));
    });

    test('ignores older received stamps', () {
      final clock = HlcClock(node: 'a', wallClock: () => 1000)..now();
      clock.receive(const Hlc(500, 9, 'b'));
      expect(clock.now(), const Hlc(1000, 1, 'a'));
    });

    test('stamps a change at the time it happened', () {
      final clock = HlcClock(node: 'a', wallClock: () => 9000, offsetMillis: 5);
      expect(clock.stampAt(1000), const Hlc(1005, 0, 'a'));
      expect(clock.stampAt(900), const Hlc(1005, 1, 'a'));
      expect(clock.now(), const Hlc(9005, 0, 'a'));
    });

    test('applies the server offset', () {
      final clock = HlcClock(
        node: 'a',
        wallClock: () => 1000,
        offsetMillis: 250,
      );
      expect(clock.now().millis, 1250);
    });
  });

  test('clockOffset assumes symmetric delay', () {
    // Sent at 100, answered at 300 local; the server said 10200 halfway.
    expect(
      clockOffset(sentAt: 100, receivedAt: 300, serverMillis: 10200),
      10000,
    );
  });
}
