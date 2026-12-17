import 'dart:async';

import 'package:hive_ce/hive_ce.dart';
import 'package:musify/services/home_discovery_policy.dart';

const _boxName = 'userNoBackup';
const _searchKey = 'fridayHomeQueryCounts';
const _languageKey = 'fridayValidPlayLanguageCounts';
const _moodKey = 'fridayValidPlayMoodCounts';
const _artistKey = 'fridayValidPlayArtistCounts';
const _legacyPlayKeys = ['fridayHomeLanguageCounts', 'fridayHomeMoodCounts'];
const _queryLimit = 32;
const _counterLimit = 4096;

Map<String, int> _counts(String key) {
  if (!Hive.isBoxOpen(_boxName)) return {};
  final raw = Hive.box(_boxName).get(key);
  if (raw is! Map) return {};
  return {
    for (final MapEntry(:key, :value) in raw.entries)
      if (key is String && value is int && value > 0) key: value,
  };
}

void _increment(String key, Iterable<String> values) {
  if (!Hive.isBoxOpen(_boxName) || values.isEmpty) return;
  final counts = _counts(key);
  for (final value in values.toSet()) {
    if (counts[value] == _counterLimit) {
      // Age old signals instead of letting any one interest stick forever.
      counts.updateAll((_, count) => (count + 1) ~/ 2);
    }
    counts[value] = (counts.remove(value) ?? 0) + 1;
  }
  // Retain frequently searched phrases, preferring newer phrases on ties.
  final ranked = counts.entries.indexed.toList()
    ..sort((a, b) {
      final count = b.$2.value.compareTo(a.$2.value);
      return count != 0 ? count : b.$1.compareTo(a.$1);
    });
  unawaited(
    Hive.box(_boxName)
        .put(
          key,
          Map.fromEntries(
            ranked.take(_queryLimit).toList().reversed.map((e) => e.$2),
          ),
        )
        .catchError((Object _) {}),
  );
}

/// Tracks a committed/debounced search, not the intermediate keystrokes.
/// Only counters live on disk: no timestamps or remote analytics.
void recordFridaySearchQuery(String query) {
  final normalized = query.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  if (normalized.length < 2 || normalized.length > 80) return;
  _increment(_searchKey, [normalized]);
}

/// Keep compact frequency counts from playback metadata already in the app.
void recordFridayPlayedTaste(Map song) {
  final languages = homeSongLanguages(song);
  final moods = homeSongMoods(song);
  if (languages.length == 1) _increment(_languageKey, languages);
  _increment(_moodKey, moods);
  final artists = <String, String>{};
  for (final artist in homeArtistsOf(song)) {
    if (artist.length > 80) continue;
    final key = homeArtistKey(artist);
    if (key.isNotEmpty && key != 'variousartists' && key != 'unknownartist') {
      artists.putIfAbsent(key, () => artist);
    }
  }
  final existingArtists = {
    for (final artist in _counts(_artistKey).keys)
      homeArtistKey(artist): artist,
  };
  _increment(
    _artistKey,
    artists.entries.map((e) => existingArtists[e.key] ?? e.value),
  );
}

List<String> _rank(Map<String, int> scores) {
  final entries = scores.entries.toList()
    ..sort((a, b) {
      final byCount = b.value.compareTo(a.value);
      return byCount == 0 ? a.key.compareTo(b.key) : byCount;
    });
  return entries.map((entry) => entry.key).toList(growable: false);
}

List<String> getFridayTasteLanguages() => _rank(_counts(_languageKey));

List<String> getFridayTasteMoods() => _rank(_counts(_moodKey));

List<String> getFridayTasteArtists() => _rank(_counts(_artistKey));

Iterable<String> getFridayTasteQueries(HomeCategory category) =>
    _rank(_counts(_searchKey)).where((query) {
      if (!category.isLanguage || query == category.label.toLowerCase()) {
        return false;
      }
      final languages = homeSongLanguages({'title': query});
      return languages.isEmpty ||
          (languages.length == 1 && languages.contains(category.languageCode));
    });

Future<void> clearFridaySearchTaste() async {
  if (Hive.isBoxOpen(_boxName)) await Hive.box(_boxName).delete(_searchKey);
}

Future<void> clearFridayPlayedTaste() async {
  if (Hive.isBoxOpen(_boxName)) {
    await Hive.box(_boxName)
        .deleteAll([_languageKey, _moodKey, _artistKey, ..._legacyPlayKeys]);
  }
}
