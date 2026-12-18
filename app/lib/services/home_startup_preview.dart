// A small metadata-only Home preview. Playback still resolves the normal
// source; expiring media URLs and user listening history are never saved here.
import 'dart:async';

import 'package:hive_ce/hive_ce.dart';
import 'package:musify/services/echo_discovery.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/home_malayalam_seed.dart';
import 'package:musify/services/music_search_policy.dart';
import 'package:youtube_music_explode_dart/youtube_music_explode_dart.dart';

const _prefix = 'friday_home_preview_v1_';
const _lifetime = Duration(hours: 48);
const homeStartupBatchSize = 50;
const _maxSongs = homeStartupBatchSize;
final _openedCategories = <String>{};

/// Warm one likely visible track using the same selection order as Home's
/// first shelf. The injected locator shares its in-flight/cache entry with a
/// subsequent tap. Only metadata stays in memory.
Future<void> primeHomeStartupTrack(
  EchoDiscoveryFeed feed, {
  required bool Function() isOffline,
  required Future<void> Function(String trackId) resolve,
}) async {
  if (isOffline()) return;
  final youtubeId = RegExp(r'^[A-Za-z0-9_-]{11}$');
  final candidates = feed.songs.where((song) {
    final id = song['ytid'];
    return id is String && youtubeId.hasMatch(id) && song['isLive'] != true;
  });
  final first = rankFreshHomeSongs(
    candidates,
    feed.taste,
    limit: 1,
    useTaste: feed.category != HomeCategory.trending,
  ).firstOrNull;
  if (first != null) await resolve(first['ytid'] as String);
}

String _scope(String profile) => profile.isEmpty ? '' : ':paired-v1';

String _slotsKey(HomeCategory category, String profile) =>
    'friday_home_slots_v2_${category.name}${_scope(profile)}';

String _key(HomeCategory category, String profile) =>
    '$_prefix${category.name}${_scope(profile)}';

EchoDiscoveryFeed? readHomeStartupPreview(
  HomeCategory category,
  HomeTaste taste, {
  String profile = '',
}) {
  final box = Hive.isBoxOpen('cache') ? Hive.box('cache') : null;
  final key = _key(category, profile);
  final savedAt = box?.get('${key}_date');
  final age = savedAt is DateTime ? DateTime.now().difference(savedAt) : null;
  if (age != null &&
      !age.isNegative &&
      age <= _lifetime &&
      (profile.isEmpty || box?.get('${key}_profile') == profile)) {
    final cached = decodeHomePreview(box?.get(key), category, taste);
    if (cached != null) return cached;
  }
  if (profile.isNotEmpty) return null;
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

/// Only a new process may promote a staged batch. Rebuilding Home or
/// returning from the offline page must not consume tomorrow's list.
EchoDiscoveryFeed? openHomeStartupSession(
  HomeCategory category,
  HomeTaste taste, {
  required void Function(Object) onError,
  void Function()? onPromoted,
  String profile = '',
}) {
  final box = Hive.isBoxOpen('cache') ? Hive.box('cache') : null;
  if (box == null) return null;
  final key = _slotsKey(category, profile);
  final raw = box.get(key);
  final slots = raw is Map && (profile.isEmpty || raw['profile'] == profile)
      ? raw
      : const {};
  final firstOpen = _openedCategories.add(key);
  final next = firstOpen
      ? decodeHomePreview(slots['next'], category, taste)
      : null;
  final current = decodeHomePreview(slots['current'], category, taste);
  if (next != null && next.songs.length == homeStartupBatchSize) {
    final promoted = EchoDiscoveryFeed(
      next.releases.isNotEmpty ? next.releases : current?.releases ?? const [],
      next.songs,
      artists: next.artists.isNotEmpty
          ? next.artists
          : current?.artists ?? const [],
      category: category,
      taste: taste,
    );
    // Hive exposes the new value immediately. Both slots are swapped in one
    // record so a failed write cannot delete the previous usable batch.
    unawaited(
      box
          .put(key, {
            'profile': profile,
            'current': encodeHomePreview(promoted),
          })
          .catchError(onError),
    );
    onPromoted?.call();
    return promoted;
  }
  if (current != null) return current;
  final savedAt = box.get('${_key(category, profile)}_date');
  if (savedAt is! DateTime ||
      (profile.isNotEmpty &&
          box.get('${_key(category, profile)}_profile') != profile))
    return null;
  return decodeHomePreview(box.get(_key(category, profile)), category, taste);
}

/// Rotate the provider query order across restarts as well as refreshes.
int advanceHomeDiscoveryEdition(void Function(Object) onError) {
  if (!Hive.isBoxOpen('cache')) {
    return DateTime.now().millisecondsSinceEpoch ~/ 1000;
  }
  final box = Hive.box('cache');
  const key = 'friday_home_query_edition_v1';
  final previous = box.get(key);
  final next = (previous is int ? previous : 0) + 1;
  unawaited(box.put(key, next).catchError(onError));
  return next;
}

/// Reuse the already prepared batch on a manual refresh without waiting
/// for the provider. Never surface it if it overlaps the visible edition.
EchoDiscoveryFeed? readFreshStagedHomeBatch(
  HomeCategory category,
  HomeTaste taste, {
  required Set<String> exclude,
  String profile = '',
}) {
  final box = Hive.isBoxOpen('cache') ? Hive.box('cache') : null;
  final raw = box?.get(_slotsKey(category, profile));
  if (raw is! Map || (profile.isNotEmpty && raw['profile'] != profile)) {
    return null;
  }
  final feed = decodeHomePreview(raw['next'], category, taste);
  if (feed == null ||
      feed.songs.length != homeStartupBatchSize ||
      feed.songs.any((song) => exclude.contains(song['ytid']))) {
    return null;
  }
  return feed;
}

bool hasStagedHomeStartupBatch(HomeCategory category, {String profile = ''}) {
  if (!Hive.isBoxOpen('cache')) return false;
  final raw = Hive.box('cache').get(_slotsKey(category, profile));
  return raw is Map &&
      (profile.isEmpty || raw['profile'] == profile) &&
      decodeHomePreview(
            raw['next'],
            category,
            const HomeTaste(),
          )?.songs.length ==
          homeStartupBatchSize;
}

Set<String> homeStartupTrackIds(Iterable<Map> songs) =>
    songs.map((song) => song['ytid']).whereType<String>().toSet();

/// Persist only a complete batch of clean, previously unseen metadata.
Future<bool> stageHomeStartupBatch(
  HomeCategory category,
  Iterable<Map> candidates, {
  required EchoDiscoveryFeed? current,
  String profile = '',
  required Set<String> exclude,
  List<MusicAlbum> releases = const [],
  List<(MusicArtist, Map)> artists = const [],
}) async {
  if (!Hive.isBoxOpen('cache')) return false;
  final box = Hive.box('cache');
  final key = _slotsKey(category, profile);
  final raw = box.get(key);
  final slots = raw is Map && (profile.isEmpty || raw['profile'] == profile)
      ? raw
      : const {};
  if (hasStagedHomeStartupBatch(category, profile: profile)) return false;
  final seen = {...exclude, ...homeStartupTrackIds(current?.songs ?? const [])};
  final songs = candidates
      .where(isCleanMusicMap)
      .map(_safeTrack)
      .where((song) {
        final id = song['ytid'];
        return id is String && id.isNotEmpty && seen.add(id);
      })
      .take(homeStartupBatchSize)
      .toList(growable: false);
  if (songs.length != homeStartupBatchSize) return false;
  await box.put(key, {
    'profile': profile,
    if (slots['current'] != null)
      'current': slots['current']
    else if (current != null)
      'current': encodeHomePreview(current),
    'next': encodeHomePreview(
      EchoDiscoveryFeed(
        releases,
        songs,
        artists: artists,
        category: category,
        taste: const HomeTaste(),
      ),
    ),
  });
  return true;
}

Future<void> saveHomeStartupPreview(
  EchoDiscoveryFeed feed, {
  String profile = '',
}) async {
  if (!Hive.isBoxOpen('cache') || feed.songs.isEmpty) return;
  final key = _key(feed.category, profile);
  final box = Hive.box('cache');
  final slotsKey = _slotsKey(feed.category, profile);
  final payload = encodeHomePreview(feed);
  final slots = box.get(slotsKey);
  final staged = readFreshStagedHomeBatch(
    feed.category,
    feed.taste,
    exclude: homeStartupTrackIds(feed.songs),
    profile: profile,
  );
  await box.putAll({
    key: payload,
    slotsKey: {
      'profile': profile,
      'current': payload,
      if (staged != null && slots is Map) 'next': slots['next'],
    },
    '${key}_date': DateTime.now(),
    if (profile.isNotEmpty) '${key}_profile': profile,
  });
}

Map<String, Object> encodeHomePreview(EchoDiscoveryFeed feed) => {
  'songs': feed.songs
      .where(isCleanMusicMap)
      .take(_maxSongs)
      .map(_safeTrack)
      .toList(),
  'albums': [
    for (final album in feed.releases.take(10))
      [album.id, album.title, album.thumbnailUrl, album.type.name, album.year],
  ],
  'artists': [
    for (final (artist, song) in feed.artists.take(10))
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
  'fridayTrackLanguage',
  'fridayTrackStyle',
  'homeSourceCategory',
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
  final seen = <String>{};
  final songs = _list(value['songs'])
      .take(_maxSongs)
      .whereType<Map>()
      .map(_safeTrack)
      .where(isCleanMusicMap)
      .where((song) {
        final id = song['ytid'];
        return id is String && id.isNotEmpty && seen.add(id);
      })
      .toList(growable: false);
  if (songs.isEmpty) return null;
  return EchoDiscoveryFeed(
    [
      for (final row in _list(value['albums']).whereType<List>().take(10))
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
      for (final row in _list(value['artists']).whereType<List>().take(10))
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
