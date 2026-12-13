import 'package:tivibuddy_sync/tivibuddy_sync.dart';

import '../data/record_repository.dart';
import '../domain/api_exception.dart';
import '../domain/household.dart';
import 'secrets.dart';

/// Push and pull of records (SYNC-2, SYNC-7).
///
/// The server stores records generically: it checks names and sizes, not
/// which fields an entity has, so an older server keeps working with a
/// newer app that synchronizes more.
final class SyncService {
  SyncService(this._records, {HlcClock? clock})
    : _clock = clock ?? HlcClock(node: 'server-${randomToken(4)}');

  final RecordRepository _records;
  final HlcClock _clock;

  static final _namePattern = RegExp(r'^[A-Za-z][A-Za-z0-9]{0,39}$');
  static final _idPattern = RegExp(r'^[A-Za-z0-9-]{1,64}$');
  static const _maxFields = 40;

  /// Server time in milliseconds since the epoch.
  int get serverTime => _clock.wallMillis;

  Future<PushResponse> push(DeviceSession session, PushRequest request) async {
    if (request.records.length > SyncApi.maxBatch) {
      throw const ApiException(413, 'batch_too_large');
    }
    final latestAllowed =
        _clock.wallMillis + SyncApi.maxClockSkew.inMilliseconds;
    final accepted = <SyncRecord>[];
    final restamped = <SyncRecord>[];
    for (final record in request.records) {
      _validate(record);
      final future = {
        for (final MapEntry(:key, :value) in record.fields.entries)
          if (value.stamp.millis > latestAllowed)
            key: SyncField(value.value, _clock.now()),
      };
      if (future.isEmpty) {
        accepted.add(record);
      } else {
        // A device clock far ahead must not win forever: the change counts
        // as made now, and the device takes over the new stamps.
        accepted.add(
          SyncRecord(
            entity: record.entity,
            id: record.id,
            fields: {...record.fields, ...future},
          ),
        );
        restamped.add(
          SyncRecord(entity: record.entity, id: record.id, fields: future),
        );
      }
    }
    await _records.apply(session.householdId, accepted);
    return PushResponse(serverTime: serverTime, restamped: restamped);
  }

  Future<PullResponse> pull(
    DeviceSession session, {
    required int since,
    int limit = SyncApi.maxBatch,
  }) async {
    if (since < 0) throw const ApiException.badRequest('since');
    final page = await _records.pull(
      session.householdId,
      since: since,
      limit: limit.clamp(1, SyncApi.maxBatch),
    );
    return PullResponse(
      records: page.records,
      cursor: page.cursor,
      hasMore: page.hasMore,
      serverTime: serverTime,
    );
  }

  void _validate(SyncRecord record) {
    if (!_namePattern.hasMatch(record.entity)) {
      throw const ApiException.badRequest('entity');
    }
    if (!_idPattern.hasMatch(record.id)) {
      throw const ApiException.badRequest('id');
    }
    if (record.fields.isEmpty || record.fields.length > _maxFields) {
      throw const ApiException.badRequest('fields');
    }
    for (final MapEntry(:key, :value) in record.fields.entries) {
      if (!_namePattern.hasMatch(key)) {
        throw const ApiException.badRequest('field name');
      }
      final text = value.value;
      if (text is String && text.length > SyncApi.maxValueLength) {
        throw const ApiException(413, 'value_too_large');
      }
      if (value.stamp.node.length > 64) {
        throw const ApiException.badRequest('stamp');
      }
    }
  }
}
