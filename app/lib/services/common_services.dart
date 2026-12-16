/*
 *     Copyright (C) 2026 Valeri Gokadze
 *
 *     Musify is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version.
 *
 *     Musify is distributed in the hope that it will be useful,
 *     but WITHOUT ANY WARRANTY; without even the implied warranty of
 *     MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 *     GNU General Public License for more details.
 *
 *     You should have received a copy of the GNU General Public License
 *     along with this program.  If not, see <https://www.gnu.org/licenses/>.
 *
 *
 *     For more information about Musify, including how to contribute,
 *     please visit: https://github.com/gokadzev/Musify
 */

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:musify/constants/clients.dart';
import 'package:musify/main.dart' show logger;
import 'package:musify/services/artist_service.dart' show ytMusicClient;
import 'package:musify/services/data_manager.dart';
import 'package:musify/services/io_service.dart';
import 'package:musify/services/auto_offline_monitor.dart';
import 'package:musify/services/local_files_service.dart';
import 'package:musify/services/lyrics_manager.dart';
import 'package:musify/services/music_search_policy.dart';
import 'package:musify/services/playback_lookup_pool.dart';
import 'package:musify/services/playlists_manager.dart';
import 'package:musify/services/proxy_manager.dart';
import 'package:musify/services/recommendation_taste.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/utilities/app_utils.dart';
import 'package:musify/utilities/atomic_audio_download.dart';
import 'package:musify/utilities/formatter.dart';
import 'package:musify/utilities/map_utils.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

const _autoPickMaxDuration = Duration(minutes: 8);
const _autoPickMinDuration = Duration(seconds: 30);

ValueNotifier<List> userLikedSongsList = ValueNotifier<List>(
  Hive.box('user').get('likedSongs', defaultValue: []),
);

ValueNotifier<List<String>> userLikedRadioStations =
    ValueNotifier<List<String>>(
      List<String>.from(
        Hive.box('user').get('likedRadioStations', defaultValue: []),
      ),
    );

ValueNotifier<List> userRecentlyPlayed = ValueNotifier<List>(
  Hive.box('user').get('recentlyPlayedSongs', defaultValue: []),
);
ValueNotifier<List> userOfflineSongs = ValueNotifier<List>(
  Hive.box('userNoBackup').get('offlineSongs', defaultValue: []),
);

Set<String> _createSongIdCache(ValueNotifier<List> source) {
  final cache = _songIds(source.value);

  source.addListener(() {
    cache
      ..clear()
      ..addAll(_songIds(source.value));
  });

  return cache;
}

Set<String> _songIds(Iterable songs) =>
    songs.whereType<Map>().map(songYtid).whereType<String>().toSet();

final _cachedLikedSongIds = _createSongIdCache(userLikedSongsList);
final _cachedOfflineSongIds = _createSongIdCache(userOfflineSongs);

var _songLikeUpdateToken = 0;
final _latestSongLikeUpdateTokens = <String, int>{};

final lyrics = ValueNotifier<String?>(null);
String? lastFetchedLyrics;

void reloadSongLibraryStateFromStorage() {
  final userBox = Hive.box('user');
  userLikedRadioStations.value = List<String>.from(
    userBox.get('likedRadioStations', defaultValue: []),
  );
  userLikedSongsList.value = List.from(
    userBox.get('likedSongs', defaultValue: []),
  );
  userRecentlyPlayed.value = List.from(
    userBox.get('recentlyPlayedSongs', defaultValue: []),
  );
}

// Timeouts and durations used across manifest fetching and cache validation.
const Duration _manifestTimeout = Duration(seconds: 30);
const Duration _cacheValidationDuration = Duration(hours: 1);
const Duration _urlExpiryMargin = Duration(minutes: 1);

/// Resolve the current provider's audio directly with a short per-client bound.
Future<StreamManifest> _fetchStreamManifest(
  String songId, {
  Uri? failedUrl,
  bool forPlayback = false,
}) => getManifestWithFallback(
  ytClient,
  songId,
  timeout: const Duration(seconds: 12),
  hedgeDelay: const Duration(milliseconds: 1050),
  failedUrl: failedUrl,
  preferAudio: forPlayback ? selectAudioOnlyStreamForQuality : null,
);

/// Whether a stream URL's `expire` timestamp (Unix seconds) has passed.
/// URLs without a parsable `expire` are reported as not expired.
bool _isUrlExpired(String url) {
  final expire = int.tryParse(
    Uri.tryParse(url)?.queryParameters['expire'] ?? '',
  );
  if (expire == null) return false;
  final expiresAt = DateTime.fromMillisecondsSinceEpoch(expire * 1000)
      .subtract(_urlExpiryMargin);
  return DateTime.now().isAfter(expiresAt);
}

Future<List> fetchSongsList(String searchQuery) async {
  final query = searchQuery.trim();
  if (query.isEmpty || isBlockedMusicQuery(query) || offlineMode.value) {
    return [];
  }
  // Ask the YouTube Music provider for its dedicated Songs shelf, never
  // generic YouTube video/channel search. An outage is an empty result.
  try {
    final catalog = await ytMusicClient.music
        .searchDiscoverySongs(query)
        .timeout(const Duration(seconds: 6));
    recordFridayMusicReachability();
    final seen = <String>{};
    return [
      for (final video in catalog)
        if (youtubeMusicId.hasMatch(video.id.value) &&
            isMusicSearchCandidate(
              title: video.title,
              author: video.author,
              isLive: video.isLive,
              musicCatalog: true,
              duration: video.duration,
            ) &&
            seen.add(video.id.value))
          _tagCatalogResult(video, query),
    ];
  } catch (e, stackTrace) {
    logger.log('Error in fetchSongsList', error: e, stackTrace: stackTrace);
    return [];
  }
}

Future<List> _getRecommendationsFromSeedSongs(List seedSongs) async {
  final seeds = seedSongs
      .whereType<Map>()
      .where((song) => (song['ytid']?.toString() ?? '').isNotEmpty)
      .toList();
  if (seeds.isEmpty) return [];

  final seedIds = seeds.map((song) => song['ytid'].toString()).toSet();
  final scores = <String, double>{};
  final songMap = <String, Map>{};

  final futures = seeds.asMap().entries.map((entry) async {
    final seedIndex = entry.key;
    final songData = entry.value;
    try {
      await () async {
        final artist = songData['artist']?.toString().trim() ?? '';
        final title = songData['title']?.toString().trim() ?? '';
        final related = await _autoQueueSearch(_relatedQuery(title, artist));
        var rank = 0;
        for (final s in related) {
          if (rank >= 8) break;
          final id = s['ytid']?.toString();
          if (id == null || seedIds.contains(id)) continue;
          final positionWeight = 1.0 - (rank / 8);
          final recencyWeight = 1.0 - (seedIndex / seeds.length);
          scores[id] = (scores[id] ?? 0) + positionWeight * recencyWeight;
          songMap[id] = s;
          rank++;
        }
      }().timeout(const Duration(seconds: 10));
    } catch (e, st) {
      logger.log(
        'related catalog error for ${songData['ytid']}',
        error: e,
        stackTrace: st,
      );
    }
  }).toList();

  await Future.wait(futures);

  final sorted = scores.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return sorted.take(15).map((e) => songMap[e.key]!).toList();
}

/// Number of playlist tracks used to seed recommendations while keeping network cost bounded.
const _playlistRecommendationSeedCount = 5;

/// In-memory recommendations cache keyed by playlist ytid and cleared on app restart.
final Map<String, List> _playlistRecommendationsCache = {};

/// Gets playlist-seeded recommendations, reusing cached results and returning an empty list on failure.
Future<List> getRecommendedSongsForPlaylist(
  String playlistId,
  List playlistSongs,
) async {
  try {
    final existingIds = playlistSongs
        .whereType<Map>()
        .map((song) => song['ytid']?.toString())
        .toSet();

    final cached = _playlistRecommendationsCache[playlistId];
    if (cached != null) {
      final stillFresh = cached
          .where((song) => !existingIds.contains(song['ytid']?.toString()))
          .toList();
      if (stillFresh.isNotEmpty) return stillFresh;
    }

    final seeds = _sampleSeedSongs(
      playlistSongs,
      _playlistRecommendationSeedCount,
    );
    final recommendations = await _getRecommendationsFromSeedSongs(seeds);
    final filtered = recommendations
        .where((song) => !existingIds.contains(song['ytid']?.toString()))
        .toList();

    _playlistRecommendationsCache[playlistId] = filtered;
    return filtered;
  } catch (e, stackTrace) {
    logger.log(
      'Error in getRecommendedSongsForPlaylist',
      error: e,
      stackTrace: stackTrace,
    );
    return [];
  }
}

/// Uniformly samples up to [count] valid songs in one pass without copying or shuffling the playlist.
List<Map> _sampleSeedSongs(List songs, int count) {
  final random = Random();
  final reservoir = <Map>[];
  var seen = 0;

  for (final song in songs) {
    if (song is! Map || (song['ytid']?.toString() ?? '').isEmpty) continue;
    seen++;
    if (reservoir.length < count) {
      reservoir.add(song);
    } else {
      final slot = random.nextInt(seen);
      if (slot < count) reservoir[slot] = song;
    }
  }

  return reservoir;
}

Future<void> updateSongLikeStatus(
  dynamic songId,
  bool add, {
  Map? songData,
}) async {
  final normalizedSongId = songId?.toString().trim() ?? '';
  if (normalizedSongId.isEmpty || isLocalSongId(normalizedSongId)) return;

  final updateToken = ++_songLikeUpdateToken;
  _latestSongLikeUpdateTokens[normalizedSongId] = updateToken;

  try {
    final songToAdd = add
        ? await _resolveSongForLikedStatus(normalizedSongId, songData)
        : null;

    if (_latestSongLikeUpdateTokens[normalizedSongId] != updateToken) {
      return;
    }

    final updatedLikedSongs = _deduplicateLikedSongs(userLikedSongsList.value);

    if (add) {
      if (songToAdd != null &&
          !updatedLikedSongs.any(
            (song) => song['ytid']?.toString() == normalizedSongId,
          )) {
        updatedLikedSongs.insert(0, songToAdd);
      }
    } else {
      updatedLikedSongs.removeWhere(
        (song) => song['ytid']?.toString() == normalizedSongId,
      );
    }

    if (_likedSongIdsAreEqual(userLikedSongsList.value, updatedLikedSongs)) {
      return;
    }

    userLikedSongsList.value = updatedLikedSongs;
    unawaited(
      addOrUpdateData<List>('user', 'likedSongs', userLikedSongsList.value),
    );
  } catch (e, stackTrace) {
    logger.log(
      'Error updating song like status',
      error: e,
      stackTrace: stackTrace,
    );
  } finally {
    // Only the newest request for a song may clear its entry; an older one
    // that finishes late still sees a different token and is ignored above.
    if (_latestSongLikeUpdateTokens[normalizedSongId] == updateToken) {
      _latestSongLikeUpdateTokens.remove(normalizedSongId);
    }
  }
}

Future<Map?> _resolveSongForLikedStatus(String songId, Map? songData) async {
  if (songData?['ytid']?.toString() == songId) {
    return Map<String, dynamic>.from(songData!);
  }

  final cachedSong = findSongByYtid(userLikedSongsList.value, songId);
  if (cachedSong != null) return Map<String, dynamic>.from(cachedSong);

  return getSongDetails(userLikedSongsList.value.length, songId);
}

List _deduplicateLikedSongs(Iterable<dynamic> likedSongs) {
  final seenSongIds = <String>{};
  final deduplicatedSongs = [];

  for (final song in likedSongs) {
    if (song is! Map) {
      deduplicatedSongs.add(song);
      continue;
    }

    final songId = song['ytid']?.toString();
    if (songId == null || songId.isEmpty) {
      deduplicatedSongs.add(song);
      continue;
    }

    if (seenSongIds.add(songId)) {
      deduplicatedSongs.add(song);
    }
  }

  return deduplicatedSongs;
}

bool _likedSongIdsAreEqual(List previous, List updated) {
  if (previous.length != updated.length) return false;

  for (var i = 0; i < previous.length; i++) {
    final previousSong = previous[i];
    final updatedSong = updated[i];
    if (previousSong is! Map || updatedSong is! Map) {
      if (previousSong != updatedSong) return false;
      continue;
    }

    if (previousSong['ytid']?.toString() != updatedSong['ytid']?.toString()) {
      return false;
    }
  }

  return true;
}

Future<void> renameSongInLikedSongs(
  dynamic songId,
  String newTitle,
  String newArtist,
) async {
  try {
    final songIndex = userLikedSongsList.value.indexWhere(
      (song) => song['ytid'] == songId,
    );

    if (songIndex != -1) {
      final updatedList = List.from(userLikedSongsList.value);
      updatedList[songIndex] = Map.from(updatedList[songIndex] as Map)
        ..['title'] = newTitle
        ..['artist'] = newArtist;
      userLikedSongsList.value = updatedList;

      unawaited(
        addOrUpdateData<List>('user', 'likedSongs', userLikedSongsList.value),
      );
    }
  } catch (e, stackTrace) {
    logger.log(
      'Error renaming song in liked songs',
      error: e,
      stackTrace: stackTrace,
    );
    rethrow;
  }
}

bool isSongAlreadyLiked(songIdToCheck) {
  final songId = songIdToCheck?.toString();
  return songId != null && _cachedLikedSongIds.contains(songId);
}

bool isPlaylistAlreadyLiked(playlistIdToCheck) {
  final playlistId = playlistIdToCheck?.toString();
  if (playlistId == null || playlistId.isEmpty) return false;
  return userLikedPlaylists.value.any(
    (playlist) => playlist['ytid']?.toString() == playlistId,
  );
}

bool isRadioStationLiked(String radioStationId) {
  return userLikedRadioStations.value.contains(radioStationId);
}

Future<void> addRadioStationToLiked(String radioStationId) async {
  if (!userLikedRadioStations.value.contains(radioStationId)) {
    final updatedList = List<String>.from(userLikedRadioStations.value)
      ..add(radioStationId);
    userLikedRadioStations.value = updatedList;
    await addOrUpdateData<List<String>>(
      'user',
      'likedRadioStations',
      updatedList,
    );
  }
}

Future<void> removeRadioStationFromLiked(String radioStationId) async {
  if (userLikedRadioStations.value.contains(radioStationId)) {
    final updatedList = List<String>.from(userLikedRadioStations.value)
      ..remove(radioStationId);
    userLikedRadioStations.value = updatedList;
    unawaited(
      addOrUpdateData<List<String>>('user', 'likedRadioStations', updatedList),
    );
  }
}

bool isSongAlreadyOffline(songIdToCheck) {
  final songId = songIdToCheck?.toString();
  return songId != null && _cachedOfflineSongIds.contains(songId);
}

bool isPlaylistFullyOffline(List songs) {
  if (songs.isEmpty) return false;
  return songs.every((s) => _cachedOfflineSongIds.contains(songYtid(s)));
}

Map<String, dynamic> getOfflineSongByYtid(String ytid) {
  try {
    final song = userOfflineSongs.value.firstWhere(
      (s) => s['ytid'] == ytid,
      orElse: () => <String, dynamic>{},
    );
    return Map<String, dynamic>.from(song);
  } catch (_) {
    return <String, dynamic>{};
  }
}

Map<String, dynamic> _tagCatalogResult(Video track, String query) {
  // The Songs shelf already supplies the performer and title independently.
  // Do not interpret a dash in a song title as the artist delimiter.
  final formattedTitle = formatSongTitle(track.title);
  return tagCatalogTaste(
    {
      ...returnSongLayout(0, track),
      'artist': track.author,
      'title': formattedTitle.isEmpty ? track.title : formattedTitle,
    },
    evidence: '${track.title} ${track.author} ${track.description}',
    query: query,
  );
}

Future<List<Map<String, dynamic>>> _autoQueueSearch(String query) async {
  if (query.isEmpty || isBlockedMusicQuery(query)) return [];
  try {
    return (await fetchSongsList(query))
        .whereType<Map<String, dynamic>>()
        .where((track) {
          final seconds = track['duration'];
          return seconds is int &&
              seconds >= _autoPickMinDuration.inSeconds &&
              seconds <= _autoPickMaxDuration.inSeconds;
        })
        .toList();
  } catch (_) {
    return [];
  }
}

String _relatedQuery(String title, String artist) => artist.isEmpty
    ? title
    : '${artist.split(RegExp(r'\s*[·•]\s*')).first.trim()} songs';

/// Extends an exhausted queue only. Explicit user queues remain in order.
Future<Map<String, dynamic>?> getSimilarSong(
  String songYtId, {
  Map? seedSong,
  Set<String> excludedYtIds = const {},
}) async {
  try {
    final taste = getPlaybackTaste();
    final signals = getRecommendationSignals();
    final preferred = preferenceCatalogQuery(signals);
    final preferArabic = signals.languages.firstOrNull == 'ar';
    final artist = seedSong?['artist']?.toString().trim() ?? '';
    final title = seedSong?['title']?.toString().trim() ?? '';
    var seedQuery = _relatedQuery(title, artist);
    if (seedQuery.isEmpty) {
      final song = await ytClient.videos
          .get(songYtId)
          .timeout(const Duration(seconds: 3));
      seedQuery = '${song.author} songs';
    }
    final queries = <String>{
      if (preferred != null) preferred,
      if (preferArabic) 'أغاني عربية',
      seedQuery,
    };
    final results = await Future.wait(queries.map(_autoQueueSearch));
    // Existing queue history includes recent automatic tracks. Local long-term
    // history stops repeated recommendations across launches as well.
    return pickFreshRecommendation(results.expand((songs) => songs), taste, {
      songYtId,
      ...excludedYtIds,
      ..._songIds(userRecentlyPlayed.value),
    }, preferredLanguage: preferArabic ? 'ar' : null);
  } catch (e, stackTrace) {
    logger.log(
      'Error while fetching next similar song:',
      error: e,
      stackTrace: stackTrace,
    );
    return null;
  }
}

/// In-memory cache of the audio stream picked for a song at the current
/// quality setting. Signed URLs are not persisted: they can be stale, bound
/// to the previous network, or missing their matching client headers.
final Map<String, ({AudioOnlyStreamInfo stream, DateTime resolvedAt})>
_selectedAudioStreams = {};

const _maxSelectedAudioStreams = 50;

var _audioConnectivityEpoch = 0;
final _audioStreamLookups = _makeAudioStreamLookupPool();

PlaybackLookupPool<String, AudioOnlyStreamInfo?> _makeAudioStreamLookupPool() {
  final pool = PlaybackLookupPool<String, AudioOnlyStreamInfo?>();
  // URLs obtained before an offline/reconnect transition may no longer work.
  // Existing loads can finish safely, but their results must not warm the cache.
  offlineMode.addListener(() {
    _audioConnectivityEpoch++;
    _selectedAudioStreams.clear();
    pool.clear();
  });
  return pool;
}

String _selectedAudioStreamKey(String songId, String quality) =>
    '${songId}_$quality';

bool hasFreshSelectedAudioStream(String songId) =>
    _getSelectedAudioStream(
      _selectedAudioStreamKey(songId, audioQualitySetting.value),
    ) !=
    null;

/// Returns the stream resolved earlier for a song, unless it is old enough
/// that its URL may have expired.
AudioOnlyStreamInfo? _getSelectedAudioStream(String key) {
  final entry = _selectedAudioStreams[key];
  if (entry == null) return null;

  if (DateTime.now().difference(entry.resolvedAt) > _cacheValidationDuration ||
      _isUrlExpired(entry.stream.url.toString())) {
    _selectedAudioStreams.remove(key);
    return null;
  }

  return entry.stream;
}

void _cacheSelectedAudioStream(String key, AudioOnlyStreamInfo stream) {
  if (_selectedAudioStreams.length >= _maxSelectedAudioStreams) {
    _selectedAudioStreams.remove(_selectedAudioStreams.keys.first);
  }

  _selectedAudioStreams[key] = (stream: stream, resolvedAt: DateTime.now());
}

/// Resolve the best audio stream, or re-resolve after a load error.
Future<AudioOnlyStreamInfo?> fetchBestAudioStream(
  String? songId, {
  Uri? failedUrl,
  bool forPlayback = false,
}) async {
  try {
    if (songId == null ||
        songId.isEmpty ||
        isLocalSongId(songId) ||
        offlineMode.value) {
      return null;
    }
    final lookups = _audioStreamLookups;
    final connectivityEpoch = _audioConnectivityEpoch;
    final quality = audioQualitySetting.value;
    final cacheKey = _selectedAudioStreamKey(songId, quality);
    final cachedStream = _getSelectedAudioStream(cacheKey);
    if (failedUrl == null && cachedStream != null) return cachedStream;
    if (cachedStream?.url == failedUrl) {
      _selectedAudioStreams.remove(cacheKey);
    }

    final selectedStream = await lookups.resolve(
      cacheKey,
      retryFor: failedUrl,
      load: () async {
        final manifest = await _fetchStreamManifest(
          songId,
          failedUrl: failedUrl,
          forPlayback: forPlayback,
        );
        return selectAudioOnlyStreamForQuality(manifest.audioOnly);
      },
      onCurrentResult: (stream) {
        if (stream != null &&
            !offlineMode.value &&
            quality == audioQualitySetting.value) {
          _cacheSelectedAudioStream(cacheKey, stream);
        }
      },
    );
    if (selectedStream != null) {
      recordFridayMusicReachability();
    } else {
      logger.log(
        'fetchBestAudioStream: no compatible audio stream for $songId',
      );
    }
    return offlineMode.value || connectivityEpoch != _audioConnectivityEpoch
        ? null
        : selectedStream;
  } on TimeoutException catch (_) {
    logger.log('fetchBestAudioStream request timed out for $songId');
    return null;
  } catch (e, stackTrace) {
    logger.log(
      'Error while fetching best audio stream',
      error: e,
      stackTrace: stackTrace,
    );
    return null;
  }
}

/// Resolves a playable stream URL for a song (cached when possible).
Future<String?> fetchSongStreamUrl(
  String songId,
  bool isLive, {
  Uri? failedUrl,
}) async {
  if (isLocalSongId(songId) || offlineMode.value) return null;
  try {
    if (songId.isEmpty) {
      logger.log('fetchSongStreamUrl: songId is empty');
      return null;
    }
    if (isLive) {
      final streamInfo = await ytClient.videos.streamsClient
          .getHttpLiveStreamUrl(VideoId(songId))
          .timeout(_manifestTimeout);
      return Uri.tryParse(streamInfo) == failedUrl ? null : streamInfo;
    }

    final selectedStream = await fetchBestAudioStream(
      songId,
      failedUrl: failedUrl,
      forPlayback: true,
    );
    return selectedStream?.url.toString();
  } on TimeoutException catch (_) {
    logger.log('fetchSongStreamUrl request timed out for $songId');
    return null;
  } catch (e, stackTrace) {
    logger.log(
      'Error in fetchSongStreamUrl for $songId:',
      error: e,
      stackTrace: stackTrace,
    );
    return null;
  }
}

Future<Map<String, dynamic>> getSongDetails(
  int songIndex,
  String songId,
) async {
  if (isLocalSongId(songId)) return {};
  try {
    final song = await ytClient.videos.get(songId);
    return returnSongLayout(songIndex, song);
  } catch (e, stackTrace) {
    logger.log(
      'Error while getting song details',
      error: e,
      stackTrace: stackTrace,
    );
    rethrow;
  }
}

String? _currentLyricsKey;
int _lyricsGeneration = 0;

void clearLyricsSelection() {
  _lyricsGeneration++;
  _currentLyricsKey = null;
  lyrics.value = null;
}

String? _lyricsMissKey;
DateTime _lyricsMissAt = DateTime.fromMillisecondsSinceEpoch(0);

Lyrics? _lastLyricsResult;

/// Plain-text version of [result] as shown for unsynced lyrics.
String formatPlainLyrics(Lyrics result) {
  final text = result.text
      .replaceAll('\r\n', '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
  return '$text\n\n© ${result.source}';
}

/// Fetches lyrics for a song, keeping timestamps when the provider has them.
Future<Lyrics?> getSongLyricsResult(
  String? artist,
  String title, {
  Duration? duration,
  String? album,
  String? videoId,
}) async {
  final key = '$artist - $title|${videoId ?? ''}|${duration?.inSeconds ?? 0}';
  if (_currentLyricsKey != key) {
    clearLyricsSelection();
    _currentLyricsKey = key;
  }
  final generation = _lyricsGeneration;
  if (lastFetchedLyrics == key) return _lastLyricsResult;
  if (_lyricsMissKey == key &&
      DateTime.now().difference(_lyricsMissAt) < const Duration(minutes: 5)) {
    return null;
  }

  final result = await LyricsManager().fetchLyricsResult(
    TrackInfo(
      title: title,
      artist: artist ?? '',
      album: album,
      duration: duration,
      videoId: videoId,
    ),
  );

  // The result belongs to this track's keyed FutureBuilder. It ignores an
  // old future after switching tracks. Only the shared legacy selection is
  // generation-gated; discarding the actual result could freeze a still
  // visible Full Lyrics view after optimistic queue changes clear the cache.
  if (generation != _lyricsGeneration || _currentLyricsKey != key) {
    return result;
  }

  if (result == null) {
    _lyricsMissKey = key;
    _lyricsMissAt = DateTime.now();
    return null;
  }

  _lastLyricsResult = result;
  lyrics.value = formatPlainLyrics(result);
  lastFetchedLyrics = key;
  return result;
}

final _pendingOfflineSongs = <String, Future<bool>>{};

Future<bool> makeSongOffline(dynamic song) async {
  final id = song is Map ? song['ytid'] : null;
  if (id is! String || id.isEmpty || isLocalSongId(id)) return false;
  final pending = _pendingOfflineSongs[id];
  if (pending != null) return pending;
  final task = _pendingOfflineSongs.putIfAbsent(
    id,
    () => _makeSongOffline(song as Map, id),
  );
  try {
    return await task;
  } finally {
    _pendingOfflineSongs.removeWhere((key, _) => key == id);
  }
}

Future<bool> _makeSongOffline(Map song, String ytid) async {
  try {
    if (isSongAlreadyOffline(ytid)) {
      final existingPath = FilePaths.getAudioPath(ytid);
      if (await File(existingPath).exists()) {
        return true;
      }
    }

    final offlineSong = Map<String, dynamic>.from(song);

    final audioPath = FilePaths.getAudioPath(ytid);
    final audioFile = File(audioPath);
    final artworkPath = FilePaths.getArtworkPath(ytid);

    await audioFile.parent.create(recursive: true);

    int? audioBitrateKbps;
    String? audioCodec;
    try {
      final audioManifest = await fetchBestAudioStream(ytid);
      if (audioManifest == null) return false;
      audioBitrateKbps = audioManifest.bitrate.kiloBitsPerSecond.round();
      audioCodec = audioManifest.audioCodec;
      await writeAudioDownload(
        audioFile,
        ytClient.videos.streamsClient.get(audioManifest),
      );
    } catch (error, stackTrace) {
      logger.log(
        'Error downloading audio file',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }

    try {
      if (offlineSong['highResImage'] != null &&
          offlineSong['highResImage'].toString().isNotEmpty) {
        final _artworkFile = await _downloadAndSaveArtworkFile(
          offlineSong['highResImage'],
          artworkPath,
        );

        if (_artworkFile != null && await _artworkFile.exists()) {
          offlineSong['artworkPath'] = artworkPath;
        } else {
          logger.log(
            'Artwork download failed or file does not exist for $ytid',
          );
          offlineSong['artworkPath'] = null;
        }
      }
    } catch (e, stackTrace) {
      logger.log('Error downloading artwork', error: e, stackTrace: stackTrace);
      offlineSong['artworkPath'] = null;
    }

    offlineSong['audioPath'] = audioFile.path;
    offlineSong['audioBitrateKbps'] = audioBitrateKbps;
    offlineSong['audioCodec'] = audioCodec;
    offlineSong['dateAdded'] = DateTime.now().millisecondsSinceEpoch;

    try {
      final existingIndex = userOfflineSongs.value.indexWhere(
        (s) => s['ytid'] == ytid,
      );

      final updatedOfflineSongs = List.from(userOfflineSongs.value);
      if (existingIndex != -1) {
        updatedOfflineSongs[existingIndex] = offlineSong;
      } else {
        updatedOfflineSongs.add(offlineSong);
      }
      userOfflineSongs.value = updatedOfflineSongs;

      unawaited(
        addOrUpdateData<List>(
          'userNoBackup',
          'offlineSongs',
          userOfflineSongs.value,
        ),
      );
    } catch (e, st) {
      logger.log(
        'Error updating global offline songs list',
        error: e,
        stackTrace: st,
      );
    }

    return true;
  } catch (e, stackTrace) {
    logger.log('Error making song offline', error: e, stackTrace: stackTrace);
    return false;
  }
}

Future<void> _deleteFileIfExists(File file, String errorDescription) async {
  try {
    if (await file.exists()) {
      await file.delete(recursive: true);
    }
  } catch (e, stackTrace) {
    logger.log(
      'Error deleting $errorDescription',
      error: e,
      stackTrace: stackTrace,
    );
  }
}

Future<bool> removeSongFromOffline(dynamic songId) async {
  try {
    final audioPath = FilePaths.getAudioPath(songId);
    final artworkPath = FilePaths.getArtworkPath(songId);

    await Future.wait([
      _deleteFileIfExists(File(audioPath), 'audio file'),
      _deleteFileIfExists(File(artworkPath), 'artwork file'),
    ]);

    try {
      userOfflineSongs.value = List.from(userOfflineSongs.value)
        ..removeWhere((song) => song['ytid'] == songId);
      unawaited(
        addOrUpdateData<List>(
          'userNoBackup',
          'offlineSongs',
          userOfflineSongs.value,
        ),
      );
    } catch (e, st) {
      logger.log(
        'Error updating offline songs registry after removal',
        error: e,
        stackTrace: st,
      );
    }

    return true;
  } catch (e, stackTrace) {
    logger.log(
      'Error removing song from offline storage',
      error: e,
      stackTrace: stackTrace,
    );
    return false;
  }
}

Future<File?> _downloadAndSaveArtworkFile(String url, String filePath) async {
  try {
    final response = await ProxyManager().getProxiedResponse(Uri.parse(url));

    if (response.statusCode == 200) {
      final file = File(filePath);
      await file.parent.create(recursive: true);
      await file.writeAsBytes(response.bodyBytes);

      // Validate that the file was actually written
      if (await file.exists() && await file.length() > 0) {
        return file;
      } else {
        logger.log('Artwork file was not written properly: $filePath');
        return null;
      }
    } else {
      logger.log(
        'Failed to download file. Status code: ${response.statusCode}',
      );
    }
  } catch (e, stackTrace) {
    logger.log(
      'Error downloading and saving file',
      error: e,
      stackTrace: stackTrace,
    );
  }

  return null;
}

const recentlyPlayedSongsLimit = 100;

/// Updates the recently played list and listening count for [songId].
///
/// When [songFallback] is provided, its metadata is used to seed the history
/// entry if the song has never been played before. This avoids a network
/// request when registering offline songs whose metadata is already available
/// locally (e.g. from [userOfflineSongs]).
Future<void> updateRecentlyPlayed(dynamic songId, {Map? songFallback}) async {
  if (isLocalSongId(songId)) return;
  try {
    final now = DateTime.now();

    // Preserve Home labels for scoring on the next launch, even if the song
    // already had an older history entry from generic search.
    void saveHomeTags(Map record) {
      for (final tag in const ['homeLanguage', 'homeMood', 'movie']) {
        final value = songFallback?[tag];
        if (value is String && value.isNotEmpty) record[tag] = value;
      }
    }

    if (userRecentlyPlayed.value.isNotEmpty &&
        userRecentlyPlayed.value[0]['ytid'] == songId) {
      final updatedList = List.from(userRecentlyPlayed.value);
      final existing = Map.from(updatedList[0] as Map);
      existing['listeningCount'] = (existing['listeningCount'] ?? 0) + 1;
      existing['lastPlayed'] = now;
      saveHomeTags(existing);
      updatedList[0] = existing;
      userRecentlyPlayed.value = updatedList;
      unawaited(
        addOrUpdateData<List>(
          'user',
          'recentlyPlayedSongs',
          userRecentlyPlayed.value,
        ),
      );
      return;
    }

    final existingIndex = userRecentlyPlayed.value.indexWhere(
      (song) => song['ytid'] == songId,
    );

    final updatedList = List.from(userRecentlyPlayed.value);

    if (existingIndex == -1 && updatedList.length >= recentlyPlayedSongsLimit) {
      updatedList.removeLast();
    }

    if (existingIndex != -1) {
      final song = Map.from(updatedList.removeAt(existingIndex) as Map);
      song['listeningCount'] = (song['listeningCount'] ?? 0) + 1;
      song['lastPlayed'] = now;
      saveHomeTags(song);
      updatedList.insert(0, song);
    } else {
      final dynamic fetchedSongDetails = songFallback != null
          ? Map<String, dynamic>.from(songFallback)
          : await getSongDetails(0, songId);

      if (fetchedSongDetails is! Map) {
        logger.log('Failed to update recently played: invalid song details');
        return;
      }

      final newSongDetails = Map<String, dynamic>.from(fetchedSongDetails);
      newSongDetails['ytid'] ??= songId;
      newSongDetails['listeningCount'] = 1;
      newSongDetails['lastPlayed'] = now;
      updatedList.insert(0, newSongDetails);
    }

    userRecentlyPlayed.value = updatedList;
    unawaited(
      addOrUpdateData<List>(
        'user',
        'recentlyPlayedSongs',
        userRecentlyPlayed.value,
      ),
    );
  } catch (e, stackTrace) {
    logger.log(
      'Error updating recently played',
      error: e,
      stackTrace: stackTrace,
    );
  }
}

Future<void> removeFromRecentlyPlayed(dynamic songId) async {
  if (userRecentlyPlayed.value.any((song) => song['ytid'] == songId)) {
    userRecentlyPlayed.value = List.from(userRecentlyPlayed.value)
      ..removeWhere((song) => song['ytid'] == songId);
    unawaited(
      addOrUpdateData<List>(
        'user',
        'recentlyPlayedSongs',
        userRecentlyPlayed.value,
      ),
    );
  }
}
