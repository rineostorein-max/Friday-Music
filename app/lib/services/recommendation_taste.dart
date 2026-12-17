// Lokify's recommendation inputs are derived from already-persisted local
// listening counts and likes. Typing queries alone does not alter the profile.
import 'package:musify/services/common_services.dart'
    show userLikedSongsList, userRecentlyPlayed;
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/friday_taste_pair.dart';
import 'package:musify/services/listening_completion_profile.dart';
import 'package:musify/services/settings_manager.dart' show wrappedEnabled;
import 'package:hive_ce/hive_ce.dart';

typedef RecommendationSignals = ({
  List<String> languages,
  List<String> moods,
  List<String> artists,
});

HomeTaste getPlaybackTaste() => HomeTaste.fromHistory(
  userRecentlyPlayed.value.whereType<Map>(),
  userLikedSongsList.value.whereType<Map>(),
  completion: Hive.isBoxOpen('settings') && wrappedEnabled.value
      ? readListeningCompletion()
      : const {},
);

RecommendationSignals getRecommendationSignals() {
  final taste = getPlaybackTaste();
  final names = <String, String>{
    for (final list in [userLikedSongsList.value, userRecentlyPlayed.value])
      for (final song in list.whereType<Map>())
        for (final artist in homeArtistsOf(song)) homeArtistKey(artist): artist,
  };
  return recommendationSignals(taste, names);
}

RecommendationSignals recommendationSignals(
  HomeTaste taste,
  Map<String, String> artistNames,
) {
  List<String> rank(Map<String, double> input) {
    final ranked = input.entries.toList()
      ..sort((a, b) {
        final byScore = b.value.compareTo(a.value);
        return byScore == 0 ? a.key.compareTo(b.key) : byScore;
      });
    return ranked.map((entry) => entry.key).toList(growable: false);
  }

  return (
    languages: rank(taste.languages),
    moods: rank(taste.moods),
    artists: [
      for (final artist in rank(taste.artists))
        if (artistNames[artist] case final String name)
          if (name.isNotEmpty &&
              artist != 'variousartists' &&
              artist != 'unknownartist')
            name,
    ],
  );
}

/// Capture catalog metadata before formatter strips language/mood tokens.
/// A search query is only useful after a result is actually played.
Map<String, dynamic> tagCatalogTaste(
  Map<String, dynamic> song, {
  String evidence = '',
  String query = '',
}) {
  final combined = {...song, 'movie': '${song['movie'] ?? ''} $evidence'};
  final languages = homeSongLanguages(combined);
  final moods = homeSongMoods(combined);
  final queryMoods = homeSongMoods({'title': query});
  if (languages.length == 1) song['homeLanguage'] = languages.single;
  if (moods.length == 1) {
    song['homeMood'] = moods.single;
  } else if (moods.isEmpty && queryMoods.length == 1) {
    song['homeMood'] = queryMoods.single;
  }
  return withFridayTrackPair(song, originalEvidence: evidence, query: query);
}

String? preferenceCatalogQuery(RecommendationSignals signals) {
  HomeCategory? language;
  HomeCategory? mood;
  for (final category in HomeCategory.values) {
    if (category.isLanguage &&
        category.languageCode == signals.languages.firstOrNull) {
      language = category;
    } else if (!category.isLanguage &&
        category != HomeCategory.trending &&
        category.name == signals.moods.firstOrNull) {
      mood = category;
    }
  }
  final parts = [
    if (language != null) language.label,
    if (mood != null) mood.label.replaceAll('/', ' '),
    if (signals.artists.isNotEmpty) signals.artists.first,
  ];
  return parts.isEmpty ? null : '${parts.join(' ')} songs';
}

/// Picks an unseen song, breaking equal scores by provider relevance.
Map<String, dynamic>? pickFreshRecommendation(
  Iterable<Map<String, dynamic>> candidates,
  HomeTaste taste,
  Set<String> excluded, {
  String? preferredLanguage,
}) {
  double? bestScore;
  Map<String, dynamic>? best;
  var bestPreferred = false;
  final seen = {...excluded};
  for (final song in candidates) {
    final id = song['ytid']?.toString() ?? '';
    if (id.isEmpty || !seen.add(id)) continue;
    final preferred =
        preferredLanguage != null &&
        homeSongLanguages(song).contains(preferredLanguage);
    final score = taste.score(song);
    if (bestScore == null ||
        (preferred && !bestPreferred) ||
        (preferred == bestPreferred && score > bestScore)) {
      bestScore = score;
      best = song;
      bestPreferred = preferred;
    }
  }
  return best;
}
