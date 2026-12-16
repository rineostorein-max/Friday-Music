// A small metadata-only Home preview. Playback still resolves the normal
// source; expiring media URLs and user listening history are never saved here.
import 'package:hive_ce/hive_ce.dart';
import 'package:musify/services/echo_discovery.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/home_malayalam_seed.dart';
import 'package:musify/services/music_search_policy.dart';
import 'package:youtube_music_explode_dart/youtube_music_explode_dart.dart';

const _prefix = 'friday_home_preview_v1_';
const _lifetime = Duration(hours: 48);
const _maxSongs = 36;

String _key(HomeCategory category) => '$_prefix${category.name}';

EchoDiscoveryFeed? readHomeStartupPreview(
  HomeCategory category,
  HomeTaste taste,
) {
  final box = Hive.isBoxOpen('cache') ? Hive.box('cache') : null;
  final key = _key(category);
  final savedAt = box?.get('${key}_date');
  final age = savedAt is DateTime ? DateTime.now().difference(savedAt) : null;
  if (age != null && !age.isNegative && age <= _lifetime) {
    final cached = decodeHomePreview(box?.get(key), category, taste);
    if (cached != null) return cached;
  }
  final seeds = editorialHomeSongs(category);
  final reviewedDurations = {
    for (final (id, _, _, _, seconds) in malayalamStartupPicks) id: seconds,
  };
  final editorial = <String, Map>{
    for (final row in seeds)
      if (reviewedDurations[row['ytid']] case final seconds?)
        row['ytid'] as String: {...row, 'duration': seconds},
  };
  if (category == HomeCategory.malayalam) {
    for (final (id, name, artist, album, seconds) in malayalamStartupPicks) {
      editorial.putIfAbsent(
        id,
        () => {
          'ytid': id,
          'title': name,
          'artist': artist,
          'movie': album,
          'duration': seconds,
          'homeLanguage': 'ml',
          'image': 'https://i.ytimg.com/vi/$id/mqdefault.jpg',
          'lowResImage': 'https://i.ytimg.com/vi/$id/mqdefault.jpg',
          'highResImage': 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
        },
      );
    }
  }
  final songs = editorial.values
      .where(isCleanMusicMap)
      .take(_maxSongs)
      .toList(growable: false);
  return songs.isEmpty
      ? null
      : EchoDiscoveryFeed(const [], songs, category: category, taste: taste);
}

Future<void> saveHomeStartupPreview(EchoDiscoveryFeed feed) async {
  if (!Hive.isBoxOpen('cache') || feed.songs.isEmpty) return;
  final key = _key(feed.category);
  await Hive.box('cache')
      .putAll({key: encodeHomePreview(feed), '${key}_date': DateTime.now()});
}

Map<String, Object> encodeHomePreview(EchoDiscoveryFeed feed) => {
  'songs': feed.songs
      .where(isCleanMusicMap)
      .take(_maxSongs)
      .map(_safeTrack)
      .toList(),
  'albums': [
    for (final album in feed.releases.take(12))
      [album.id, album.title, album.thumbnailUrl, album.type.name, album.year],
  ],
  'artists': [
    for (final (artist, song) in feed.artists.take(9))
      if (isCleanMusicMap(song))
        [artist.id, artist.name, artist.thumbnailUrl, _safeTrack(song)],
  ],
};

const _trackFields = {
  'ytid',
  'id',
  'artistId',
  'videoAuthor',
  'title',
  'artist',
  'movie',
  'category',
  'homeLanguage',
  'homeMood',
  'image',
  'lowResImage',
  'highResImage',
  'duration',
  'isLive',
  'catalogTitle',
  'catalogCredits',
  'catalogType',
  'channel',
  'channelName',
  'uploader',
  'album',
  'albumTitle',
};

Map _safeTrack(Map song) => {
  for (final key in _trackFields)
    if (song[key] case final Object value)
      if (value is String || value is num || value is bool) key: value,
  if (song['catalogChannels'] case final List channels)
    'catalogChannels': channels.whereType<String>().take(12).toList(),
};

List _list(Object? value) => value is List ? value : const [];
String? _string(Object? value) => value is String ? value : null;
EchoDiscoveryFeed? decodeHomePreview(
  Object? value,
  HomeCategory category,
  HomeTaste taste,
) {
  if (value is! Map) return null;
  final songs = _list(value['songs'])
      .take(_maxSongs)
      .whereType<Map>()
      .map(_safeTrack)
      .where(isCleanMusicMap)
      .toList(growable: false);
  if (songs.isEmpty) return null;
  return EchoDiscoveryFeed(
    [
      for (final row in _list(value['albums']).whereType<List>().take(12))
        if (row case [
          final String id,
          final String title,
          final art,
          final type,
          final year,
        ])
          MusicAlbum(
            id,
            title,
            thumbnailUrl: _string(art),
            type: MusicReleaseType.values.firstWhere(
              (value) => value.name == type,
              orElse: () => MusicReleaseType.other,
            ),
            year: _string(year),
          ),
    ],
    songs,
    artists: [
      for (final row in _list(value['artists']).whereType<List>().take(9))
        if (row case [
          final String id,
          final String name,
          final art,
          final Map song,
        ])
          if (isCleanMusicMap(song))
            (
              MusicArtist(id: id, name: name, thumbnailUrl: _string(art)),
              _safeTrack(song),
            ),
    ],
    category: category,
    taste: taste,
  );
}
