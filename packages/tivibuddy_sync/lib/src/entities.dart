import 'package:uuid/uuid.dart';

/// Kinds of records that are synchronized, with their wire name and the
/// fields a record of that kind may carry (see `docs/sync.md`).
enum SyncEntity {
  /// A user profile of the household.
  profile('profile', {
    'name',
    'avatarPreset',
    'avatarImage',
    'pinHash',
    'sortOrder',
    'deleted',
  }),

  /// A playlist of a profile; `password` is end-to-end encrypted.
  playlist('playlist', {
    'profileId',
    'type',
    'name',
    'serverUrl',
    'username',
    'password',
    'sortOrder',
    'deleted',
  }),

  /// A setting of a profile (SET-2).
  profileSetting('profileSetting', {'profileId', 'key', 'value', 'deleted'}),

  /// Viewing state of a movie.
  movieState('movieState', {
    'profileId',
    'playlistId',
    'streamId',
    'positionSeconds',
    'durationSeconds',
    'watched',
    'favorite',
    'lastWatchedAt',
    'deleted',
  }),

  /// Viewing state of a series as a whole.
  seriesState('seriesState', {
    'profileId',
    'playlistId',
    'seriesId',
    'favorite',
    'lastEpisodeId',
    'lastWatchedAt',
    'deleted',
  }),

  /// Viewing state of an episode.
  episodeState('episodeState', {
    'profileId',
    'playlistId',
    'seriesId',
    'episodeId',
    'positionSeconds',
    'durationSeconds',
    'watched',
    'deleted',
  });

  const SyncEntity(this.wireName, this.fields);

  /// Name used in the API and the server database.
  final String wireName;

  /// Fields a record of this kind may carry.
  final Set<String> fields;

  /// The entity with [wireName], or null for an unknown name (a newer client
  /// may know more entities than this server).
  static SyncEntity? byWireName(String wireName) {
    for (final entity in values) {
      if (entity.wireName == wireName) return entity;
    }
    return null;
  }
}

/// Ids of records that are identified by their content (UUID v5), so two
/// devices that create the same record offline create the same id.
abstract final class ContentIds {
  /// Namespace of all TiviBuddy content ids. Never change it.
  static const namespace = '5c8b2f0e-4f2a-4d3e-9a51-7d1f0c6b9e24';

  static const _uuid = Uuid();

  static String _id(String name) => _uuid.v5(namespace, name);

  /// Id of the viewing state of movie [streamId].
  static String movieState(String profileId, String playlistId, int streamId) =>
      _id('movieState/$profileId/$playlistId/$streamId');

  /// Id of the viewing state of series [seriesId].
  static String seriesState(
    String profileId,
    String playlistId,
    int seriesId,
  ) => _id('seriesState/$profileId/$playlistId/$seriesId');

  /// Id of the viewing state of episode [episodeId].
  static String episodeState(
    String profileId,
    String playlistId,
    int episodeId,
  ) => _id('episodeState/$profileId/$playlistId/$episodeId');

  /// Id of the profile setting [key].
  static String profileSetting(String profileId, String key) =>
      _id('profileSetting/$profileId/$key');
}
