/// Stamp of a hybrid logical clock: wall time, counter and node.
///
/// Stamps are totally ordered by [millis], then [counter], then [node], so
/// every device and the server pick the same winner for a field (SYNC-7).
final class Hlc implements Comparable<Hlc> {
  /// Creates a stamp. [counter] must fit into 16 bits.
  const Hlc(this.millis, this.counter, this.node)
    : assert(counter >= 0 && counter <= maxCounter);

  /// Parses the form written by [toString]:
  /// `<millis>-<counter in 4 hex digits>-<node>`.
  factory Hlc.parse(String text) {
    final first = text.indexOf('-');
    final second = first < 0 ? -1 : text.indexOf('-', first + 1);
    if (first <= 0 || second != first + 5 || second == text.length - 1) {
      throw FormatException('Invalid HLC stamp', text);
    }
    final millis = int.tryParse(text.substring(0, first));
    final counter = int.tryParse(text.substring(first + 1, second), radix: 16);
    if (millis == null || millis < 0 || counter == null) {
      throw FormatException('Invalid HLC stamp', text);
    }
    return Hlc(millis, counter, text.substring(second + 1));
  }

  /// Largest counter value; the clock moves to the next millisecond after it.
  static const maxCounter = 0xFFFF;

  /// Milliseconds since the Unix epoch (UTC).
  final int millis;

  /// Orders stamps within the same millisecond.
  final int counter;

  /// Id of the device (or `server`) that made the stamp; breaks exact ties.
  final String node;

  @override
  int compareTo(Hlc other) {
    final byTime = millis.compareTo(other.millis);
    if (byTime != 0) return byTime;
    final byCounter = counter.compareTo(other.counter);
    if (byCounter != 0) return byCounter;
    return node.compareTo(other.node);
  }

  /// Whether this stamp orders after [other].
  bool operator >(Hlc other) => compareTo(other) > 0;

  /// Whether this stamp orders before [other].
  bool operator <(Hlc other) => compareTo(other) < 0;

  @override
  bool operator ==(Object other) =>
      other is Hlc &&
      other.millis == millis &&
      other.counter == counter &&
      other.node == node;

  @override
  int get hashCode => Object.hash(millis, counter, node);

  @override
  String toString() =>
      '$millis-${counter.toRadixString(16).padLeft(4, '0')}-$node';
}

/// Hybrid logical clock of one device.
///
/// Wall time is the device clock plus [offsetMillis], the measured offset
/// to the server clock, so a device with a wrong clock still stamps changes
/// with roughly the real time they were made, even while offline.
final class HlcClock {
  /// Creates a clock for [node]. [last] restores the latest stamp after a
  /// restart so the clock never goes backwards.
  HlcClock({
    required this.node,
    this.offsetMillis = 0,
    Hlc? last,
    int Function()? wallClock,
  }) : _last = last ?? Hlc(0, 0, node),
       _wallClock = wallClock ?? _systemMillis;

  static int _systemMillis() => DateTime.now().millisecondsSinceEpoch;

  /// Device id written into every stamp.
  final String node;

  /// Offset from the device clock to the server clock in milliseconds.
  int offsetMillis;

  final int Function() _wallClock;
  Hlc _last;

  /// Latest stamp made or received; persist it to keep the clock monotonic.
  Hlc get last => _last;

  /// Corrected wall time in milliseconds.
  int get wallMillis => _wallClock() + offsetMillis;

  /// Stamp for a change made now. Always later than every stamp this clock
  /// has made or received.
  Hlc now() => stampAt(_wallClock());

  /// Stamp for a change made at [deviceMillis] on the device clock (the
  /// offset is added). Still later than every earlier stamp, so changes
  /// stamped in the order they happened keep that order.
  Hlc stampAt(int deviceMillis) {
    final wall = deviceMillis + offsetMillis;
    if (wall > _last.millis) {
      _last = Hlc(wall, 0, node);
    } else {
      _last = _next(_last.millis, _last.counter);
    }
    return _last;
  }

  /// Moves the clock past [remote], so the next local change orders after
  /// everything this device has seen.
  void receive(Hlc remote) {
    if (remote.millis > _last.millis ||
        (remote.millis == _last.millis && remote.counter > _last.counter)) {
      _last = Hlc(remote.millis, remote.counter, node);
    }
  }

  Hlc _next(int millis, int counter) => counter < Hlc.maxCounter
      ? Hlc(millis, counter + 1, node)
      : Hlc(millis + 1, 0, node);
}

/// Offset to add to the local clock to get server time, from a request
/// sent at [sentAt], answered at [receivedAt] (both local milliseconds)
/// with the server time [serverMillis]. Assumes symmetric network delay.
int clockOffset({
  required int sentAt,
  required int receivedAt,
  required int serverMillis,
}) => serverMillis - (sentAt + (receivedAt - sentAt) ~/ 2);
