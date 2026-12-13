import 'package:test/test.dart';
import 'package:tivibuddy_sync/tivibuddy_sync.dart';

void main() {
  test('content ids are stable and distinct per kind', () {
    final movie = ContentIds.movieState('p', 'l', 42);
    expect(ContentIds.movieState('p', 'l', 42), movie);
    // Fixed forever: changing it would duplicate every synced state.
    expect(movie, '5a0777b8-af1f-555c-b7a8-f3acc8f8caba');
    expect(ContentIds.episodeState('p', 'l', 42), isNot(movie));
    expect(ContentIds.seriesState('p', 'l', 42), isNot(movie));
    expect(ContentIds.movieState('p', 'l', 43), isNot(movie));
    expect(ContentIds.profileSetting('p', 'language'), hasLength(36));
  });

  test('entities are found by wire name', () {
    for (final entity in SyncEntity.values) {
      expect(SyncEntity.byWireName(entity.wireName), entity);
      expect(entity.fields, contains('deleted'));
    }
    expect(SyncEntity.byWireName('channelState'), isNull);
  });
}
