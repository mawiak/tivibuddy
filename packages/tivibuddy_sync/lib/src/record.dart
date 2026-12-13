import 'hlc.dart';

/// Value of one field with the stamp of the change that set it.
///
/// Values are JSON scalars: string, int, double, bool or null. Binary data
/// (an avatar image) is sent as base64 text.
final class SyncField {
  /// Creates a field value.
  const SyncField(this.value, this.stamp);

  /// Reads the wire form `{"v": value, "t": stamp}`.
  factory SyncField.fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw const FormatException('Field must be an object');
    }
    final value = json['v'];
    if (!isScalar(value)) {
      throw const FormatException('Field value must be a JSON scalar');
    }
    final stamp = json['t'];
    if (stamp is! String) throw const FormatException('Field needs a stamp');
    return SyncField(value, Hlc.parse(stamp));
  }

  /// Whether [value] may be stored in a field.
  static bool isScalar(Object? value) =>
      value == null ||
      value is String ||
      value is int ||
      value is double ||
      value is bool;

  /// The value.
  final Object? value;

  /// When the value was set.
  final Hlc stamp;

  /// Wire form.
  Map<String, Object?> toJson() => {'v': value, 't': '$stamp'};

  @override
  bool operator ==(Object other) =>
      other is SyncField && other.value == value && other.stamp == stamp;

  @override
  int get hashCode => Object.hash(value, stamp);

  @override
  String toString() => 'SyncField($value @ $stamp)';
}

/// A synchronized record: its kind, id and some or all of its fields.
///
/// A push carries only the changed fields; a pull carries all fields.
final class SyncRecord {
  /// Creates a record.
  const SyncRecord({
    required this.entity,
    required this.id,
    required this.fields,
  });

  /// Reads the wire form `{"e": entity, "id": id, "f": {name: field}}`.
  factory SyncRecord.fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw const FormatException('Record must be an object');
    }
    final entity = json['e'];
    final id = json['id'];
    final fields = json['f'];
    if (entity is! String || id is! String || fields is! Map<String, Object?>) {
      throw const FormatException('Record needs e, id and f');
    }
    return SyncRecord(
      entity: entity,
      id: id,
      fields: {
        for (final MapEntry(:key, :value) in fields.entries)
          key: SyncField.fromJson(value),
      },
    );
  }

  /// Wire name of the entity (see `SyncEntity`).
  final String entity;

  /// UUID of the record.
  final String id;

  /// Fields by name.
  final Map<String, SyncField> fields;

  /// Latest stamp of all fields, or null without fields.
  Hlc? get latestStamp {
    Hlc? latest;
    for (final field in fields.values) {
      if (latest == null || field.stamp > latest) latest = field.stamp;
    }
    return latest;
  }

  /// Wire form.
  Map<String, Object?> toJson() => {
    'e': entity,
    'id': id,
    'f': {
      for (final MapEntry(:key, :value) in fields.entries) key: value.toJson(),
    },
  };

  @override
  String toString() => 'SyncRecord($entity/$id, $fields)';
}

/// Outcome of [mergeFields].
final class MergeResult {
  /// Creates a result.
  const MergeResult(this.fields, this.changed);

  /// All fields after the merge.
  final Map<String, SyncField> fields;

  /// Names of the fields taken from the incoming side.
  final Set<String> changed;

  /// Whether the incoming side changed anything.
  bool get hasChanges => changed.isNotEmpty;
}

/// Merges [incoming] fields into [current] fields: per field, the value
/// with the later stamp wins (SYNC-7). The result does not depend on the
/// order in which changes arrive, so server and devices converge.
MergeResult mergeFields(
  Map<String, SyncField> current,
  Map<String, SyncField> incoming,
) {
  final merged = Map<String, SyncField>.of(current);
  final changed = <String>{};
  for (final MapEntry(key: name, value: field) in incoming.entries) {
    final existing = merged[name];
    if (existing == null || field.stamp > existing.stamp) {
      merged[name] = field;
      changed.add(name);
    }
  }
  return MergeResult(merged, changed);
}
