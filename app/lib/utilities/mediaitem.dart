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

import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:musify/services/common_services.dart';
import 'package:musify/services/local_files_service.dart';
import 'package:musify/utilities/friday_list_artwork.dart';
import 'package:musify/utilities/media_duration.dart';

Map mediaItemToMap(MediaItem mediaItem) {
  final extras = mediaItem.extras;
  return {
    'id': mediaItem.id,
    'ytid': extras?['ytid'],
    'album': mediaItem.album.toString(),
    'artist': mediaItem.artist.toString(),
    'title': mediaItem.title,
    'artistId': extras?['artistId'],
    'videoAuthor': extras?['videoAuthor'],
    if (extras?['homeLanguage'] case final String language)
      'homeLanguage': language,
    if (extras?['homeMood'] case final String mood) 'homeMood': mood,
    if (extras?['movie'] case final String movie) 'movie': movie,
    'highResImage': extras?['highResImage'] ?? mediaItem.artUri?.toString(),
    'lowResImage': extras?['lowResImage'],

    'isLive': extras?['isLive'] ?? false,
    if (mediaItem.duration case final duration?) 'duration': duration.inSeconds,
  };
}

MediaItem mapToMediaItem(Map song) {
  final ytid = song['ytid']?.toString();
  final local = isLocalSongId(ytid);
  final offlineSong = ytid != null && !local
      ? getOfflineSongByYtid(ytid)
      : <String, dynamic>{};

  final highRes = song['highResImage']?.toString();
  final lowRes = listArtworkUrl(song['lowResImage']) ?? listArtworkUrl(highRes);
  final artworkPath = local
      ? localFileArtworkPath(song)
      : offlineSong['artworkPath']?.toString();
  final artUri = artworkPath != null
      ? Uri.file(artworkPath)
      : local || lowRes == null
      ? null
      : Uri.tryParse(lowRes);

  return MediaItem(
    id: (song['id'] ?? song['ytid'] ?? '').toString(),
    artist: song['artist'].toString().trim(),
    title: song['title'].toString(),
    artUri: artUri,
    duration: readMediaDuration(song['duration']),
    extras: {
      'lowResImage': song['lowResImage'],
      'ytid': song['ytid'],
      'artistId': song['artistId'],
      'videoAuthor': song['videoAuthor'],
      if (song['playbackOriginTitle'] case final String title)
        'playbackOriginTitle': title,
      if (song['homeLanguage'] case final String language)
        'homeLanguage': language,
      if (song['homeMood'] case final String mood) 'homeMood': mood,
      if (song['movie'] case final String movie) 'movie': movie,

      'isLive': song['isLive'],
      'highResImage': song['highResImage'],
      'artWorkPath': artworkPath ?? (local ? null : highRes) ?? '',
    },
  );
}

// Publish title/artist now, but keep the system media notification and player
// from fetching network artwork until the selected audio source has loaded.
const _artworkPendingKey = 'fridayArtworkPending';

bool isMediaArtworkPending(MediaItem item) =>
    item.extras?[_artworkPendingKey] == true;

MediaItem deferMediaArtwork(MediaItem item) {
  if (item.artUri?.scheme == 'file' || isMediaArtworkPending(item)) {
    return item;
  }
  return item.copyWith(
    artUri: null,
    extras: {...?item.extras, _artworkPendingKey: true},
  );
}

MediaItem revealLoadedMediaArtwork(MediaItem selected, MediaItem loaded) {
  if (selected.id != loaded.id || !isMediaArtworkPending(selected)) {
    return selected;
  }
  return selected.copyWith(
    artUri: loaded.artUri,
    extras: {...?selected.extras}..remove(_artworkPendingKey),
  );
}

/// Supplies a native path for local files and the URL for online artwork.
String? mediaItemArtworkSource(MediaItem item, {bool fullResolution = false}) {
  if (isMediaArtworkPending(item)) return null;
  final uri = item.artUri;
  if (uri?.scheme == 'file') {
    final path = item.extras?['artWorkPath'];
    if (path is String && path.isNotEmpty) return path;
    return uri!.toFilePath(windows: Platform.isWindows);
  }
  final highRes = item.extras?['highResImage'];
  if (fullResolution &&
      !isLocalSongId(item.extras?['ytid']) &&
      highRes is String &&
      highRes.trim().isNotEmpty) {
    return highRes;
  }
  if (uri == null || uri.toString().isEmpty) return null;
  return listArtworkUrl(uri.toString());
}

/// Compares two Duration objects with tolerance for minor differences.
///
/// This prevents unnecessary updates when duration values have minor variations
/// (e.g., due to buffering or precision differences).
bool durationEquals(Duration? prev, Duration? curr) {
  if (prev == curr) return true;
  if (prev == null || curr == null) return prev == curr;

  // Consider durations equal if they differ by less than 1 second
  return (prev - curr).abs() < const Duration(seconds: 1);
}
