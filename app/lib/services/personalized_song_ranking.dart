import 'dart:async';
import 'dart:math' as math;

import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/friday_taste_pair.dart';
import 'package:musify/services/music_search_policy.dart';

final _word = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);

String searchMatchKey(String text) =>
    text.trim().toLowerCase().replaceAll(_word, ' ').trim();

class SearchTasteProfile {
  const SearchTasteProfile({
    this.taste = const HomeTaste(),
    this.language,
    this.recentIds = const {},
    this.previousIds = const {},
    this.artists = const [],
    this.moods = const [],
    this.pairs = const [],
  });

  final HomeTaste taste;
  final HomeCategory? language;
  final Set<String> recentIds;
  final Set<String> previousIds;
  final List<String> artists;
  final List<String> moods;
  final List<FridayTastePair> pairs;

  bool alreadyKnown(Map song) {
    final id = song['ytid'];
    return recentIds.contains(id) || previousIds.contains(id);
  }

  bool matchesLanguage(Map song, HomeCategory category) =>
      homeSongLanguages(song).contains(category.languageCode) ||
      homeHasLanguage(
        category,
        [
          song['catalogTitle'],
          song['title'],
          song['artist'],
          song['movie'],
          song['catalogCredits'],
          song['searchEvidence'],
        ].whereType<String>().join(' '),
      );

  List<Map> order(Iterable<Map> tracks, {String query = ''}) {
    final queryKey = searchMatchKey(query);
    double weight(Map track) {
      final title = searchMatchKey(track['title']?.toString() ?? '');
      final artist = searchMatchKey(track['artist']?.toString() ?? '');
      final exact =
          queryKey.isNotEmpty && (title == queryKey || artist == queryKey);
      final prefix = queryKey.length >= 4 && title.startsWith('$queryKey ');
      return (exact ? 30 : (prefix ? 4 : 0)) +
          (language != null && matchesLanguage(track, language!) ? 2.5 : 0) +
          math.min(4.0, math.log(1 + taste.score(track))) +
          .3 * musicOfficialPriority(track) -
          (alreadyKnown(track) && !exact ? 5 : 0);
    }

    final ranked =
        [
          for (final (i, track) in tracks.indexed)
            (index: i, song: track, score: weight(track) - i * .14),
        ]..sort((a, b) {
          final byScore = b.score.compareTo(a.score);
          return byScore == 0 ? a.index.compareTo(b.index) : byScore;
        });
    return ranked.map((entry) => entry.song).toList(growable: false);
  }

  HomeCategory get discoveryLanguage => language ?? HomeCategory.malayalam;

  bool matchesDiscovery(Map song) => pairs.isEmpty
      ? matchesLanguage(song, discoveryLanguage)
      : pairs.any((pair) => fridayTrackMatchesPair(song, pair));

  List<String> discoveryQueries(int edition, {int? year}) {
    if (pairs.isNotEmpty) {
      return fridayPairQueries(
        pairs,
        edition,
        year: year,
      ).keys.take(3).toList();
    }
    final label = discoveryLanguage.label;
    final genre = _genre;
    final now = year ?? DateTime.now().year;
    const formats = [
      'new releases',
      'new independent songs',
      'latest hits',
      'new singles',
    ];
    final format = formats[edition % formats.length];
    final artist = artists.isEmpty ? '' : artists[edition % artists.length];
    return [
      '$label $format $now official songs',
      if (genre.isNotEmpty)
        '$label $genre $format official songs'
      else if (artist.isNotEmpty)
        '$label $artist latest songs'
      else
        '$label new vocal songs and singles',
      if (genre.isNotEmpty && artist.isNotEmpty)
        '$label $artist $genre new songs',
    ].where((query) => !isBlockedMusicQuery(query)).toList();
  }

  String get _genre {
    for (final mood in moods) {
      final word = switch (mood) {
        'hipHop' => 'rap',
        'party' => 'dance',
        'melody' || 'sad' => 'melodic',
        'chill' => 'acoustic',
        'workout' => 'upbeat',
        _ => '',
      };
      if (word.isNotEmpty) return word;
    }
    return '';
  }

  /// A typed query keeps its own topic. Only broad searches are extended.
  Iterable<String> expansions(String query) sync* {
    final performer = artists.firstOrNull;
    if (performer != null && performer.isNotEmpty) {
      yield '$query $performer';
    }
    final genre = _genre;
    if (genre.isNotEmpty) yield '$query $genre new songs';
  }
}

/// First eligible source is emitted immediately; no waiting for the slowest.
Stream<List<Map>> discoverFreshSongs({
  required SearchTasteProfile profile,
  required int edition,
  required Future<List<Map>> Function(String) load,
  Set<String> exclude = const {},
  int limit = 18,
}) async* {
  final queries = profile.discoveryQueries(edition);
  final pending = <int, Future<(int, List<Map>)>>{
    for (final (index, query) in queries.indexed)
      index: () async {
        try {
          return (
            index,
            await load(query).timeout(const Duration(seconds: 12)),
          );
        } on Object {
          return (index, const <Map>[]);
        }
      }(),
  };
  final seen = {...exclude};
  var sent = 0;
  while (pending.isNotEmpty && sent < limit) {
    final (index, found) = await Future.any(pending.values);
    pending.remove(index);
    final matches = profile.order(
      found.where(
        (song) =>
            isCleanMusicMap(song) &&
            !profile.alreadyKnown(song) &&
            profile.matchesDiscovery(song),
      ),
    );
    final batch = <Map>[
      for (final song in matches)
        if (song['ytid'] case final String id)
          if (id.isNotEmpty && seen.add(id)) song,
    ].take(limit - sent).toList(growable: false);
    if (batch.isEmpty) continue;
    sent += batch.length;
    yield batch;
  }
}
