import 'dart:async';
import 'dart:math' as math;

import 'package:hive_ce/hive_ce.dart';
import 'package:musify/services/friday_taste_pair.dart';
import 'package:musify/services/home_discovery_policy.dart';

const _boxName = 'userNoBackup';
const _searchKey = 'fridayHomeQueryCounts';
const _pairKey = 'fridayValidPlayPairsV1';
const _languageKey = 'fridayValidPlayLanguageCounts';
const _moodKey = 'fridayValidPlayMoodCounts';
const _artistKey = 'fridayValidPlayArtistCounts';
const _legacyPlayKeys = ['fridayHomeLanguageCounts', 'fridayHomeMoodCounts'];
const _queryLimit = 32;
const _counterLimit = 4096;
const _playFrequencyLimit = 0x7fffffff;
const _playHalfLife = Duration(days: 14);

Map<String, int> _counts(String key) {
  if (!Hive.isBoxOpen(_boxName)) return {};
  final raw = Hive.box(_boxName).get(key);
  if (raw is! Map) return {};
  return {
    for (final MapEntry(:key, :value) in raw.entries)
      if (key is String && value is int && value > 0) key: value,
  };
}

void _incrementSearch(String key, Iterable<String> values) {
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
/// This does not contribute to the listening profile.
void recordFridaySearchQuery(String query) {
  final normalized = query.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  if (normalized.length < 2 || normalized.length > 80) return;
  _incrementSearch(_searchKey, [normalized]);
}

// Persist one compact checkpoint per taste, not a per-track listening log.
// Each new play contributes one point. Decay the existing points only once
// before adding it, so revisiting an old artist never revives old plays.
class _PlaySignal {
  const _PlaySignal(this.frequency, this.weight, this.lastPlayedAtMs);

  final int frequency;
  final double weight;
  final int? lastPlayedAtMs;

  static _PlaySignal? read(Object? raw) {
    if (raw is int && raw > 0) {
      // Counts from 16.0.1 have no timestamp. Retain their frequency and a
      // small prior preference without assigning them false recent plays.
      return _PlaySignal(raw, .5 * raw / (raw + 4), null);
    }
    if (raw is! Map) return null;
    final frequency = raw['frequency'];
    final weight = raw['weight'];
    final lastPlayedAtMs = raw['lastPlayedAtMs'];
    if (frequency is! int ||
        frequency <= 0 ||
        weight is! num ||
        !weight.isFinite ||
        weight <= 0 ||
        lastPlayedAtMs is! int) {
      return null;
    }
    return _PlaySignal(frequency, weight.toDouble(), lastPlayedAtMs);
  }

  double scoreAt(int nowMs) {
    final lastPlayed = lastPlayedAtMs;
    if (lastPlayed == null) return weight;
    final ageMs = math.max(0, nowMs - lastPlayed);
    return weight * math.pow(.5, ageMs / _playHalfLife.inMilliseconds);
  }

  Object toStoredValue() => lastPlayedAtMs == null
      ? frequency
      : {
          'frequency': frequency,
          'weight': weight,
          'lastPlayedAtMs': lastPlayedAtMs,
        };
}

Map<String, _PlaySignal> _playSignals(String key) {
  if (!Hive.isBoxOpen(_boxName)) return {};
  final raw = Hive.box(_boxName).get(key);
  if (raw is! Map) return {};
  return {
    for (final entry in raw.entries)
      if (entry.key is String)
        if (_PlaySignal.read(entry.value) case final signal?)
          entry.key as String: signal,
  };
}

List<MapEntry<String, _PlaySignal>> _rankedPlays(
  Map<String, _PlaySignal> signals,
  int nowMs,
) => signals.entries.toList()
  ..sort((a, b) {
    final byScore = b.value.scoreAt(nowMs).compareTo(a.value.scoreAt(nowMs));
    if (byScore != 0) return byScore;
    final byTime = (b.value.lastPlayedAtMs ?? 0).compareTo(
      a.value.lastPlayedAtMs ?? 0,
    );
    if (byTime != 0) return byTime;
    return a.key.compareTo(b.key);
  });

void _incrementPlays(String key, Iterable<String> values, int nowMs) {
  if (!Hive.isBoxOpen(_boxName) || values.isEmpty) return;
  final signals = _playSignals(key);
  for (final value in values.toSet()) {
    final previous = signals[value];
    signals[value] = _PlaySignal(
      math.min(_playFrequencyLimit, (previous?.frequency ?? 0) + 1),
      (previous?.scoreAt(nowMs) ?? 0) + 1,
      nowMs,
    );
  }
  unawaited(
    Hive.box(_boxName)
        .put(key, {
          for (final entry in _rankedPlays(signals, nowMs).take(_queryLimit))
            entry.key: entry.value.toStoredValue(),
        })
        .catchError((Object _) {}),
  );
}

/// Call only for a 20-second qualified occurrence. All data stays in Hive.
void recordFridayPlayedTaste(Map song, {DateTime? playedAt}) {
  final nowMs = (playedAt ?? DateTime.now()).millisecondsSinceEpoch;
  final pair = fridayPairFromTrack(song);
  if (pair != null) _incrementPlays(_pairKey, [fridayPairKey(pair)], nowMs);
  final artists = <String, String>{};
  for (final artist in homeArtistsOf(song)) {
    if (artist.length > 80) continue;
    final key = homeArtistKey(artist);
    if (key.isNotEmpty && key != 'variousartists' && key != 'unknownartist') {
      artists.putIfAbsent(key, () => artist);
    }
  }
  final existingArtists = {
    for (final artist in _playSignals(_artistKey).keys)
      homeArtistKey(artist): artist,
  };
  _incrementPlays(
    _artistKey,
    artists.entries.map((e) => existingArtists[e.key] ?? e.value),
    nowMs,
  );
}

/// The primary language is selected first by the sum of qualified plays.
/// Genre weight only competes within that language. Older unpaired values
/// are useful only as a language-only prior, never combined with old moods.
List<FridayTastePair> getFridayTastePairs({DateTime? now}) {
  final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
  final signals = _currentPlaySignals(_pairKey);
  final ranked = [
    for (final entry in _rankedPlays(signals, nowMs))
      if (fridayPairFromKey(entry.key) case final pair?) (pair, entry.value),
  ];
  if (ranked.isEmpty) {
    final legacyLanguage = _rankedTaste(_languageKey, now).firstOrNull;
    final language = HomeCategory.values
        .where((c) => c.isLanguage && c.languageCode == legacyLanguage)
        .firstOrNull;
    return language == null ? [] : [(primaryLanguage: language, style: null)];
  }
  final languageScores = <HomeCategory, double>{};
  for (final (pair, signal) in ranked) {
    languageScores.update(
      pair.primaryLanguage,
      (value) => value + signal.scoreAt(nowMs),
      ifAbsent: () => signal.scoreAt(nowMs),
    );
  }
  final primary = languageScores.entries
      .reduce((a, b) => b.value > a.value ? b : a)
      .key;
  final matching = ranked
      .where((row) => row.$1.primaryLanguage == primary)
      .map((row) => row.$1)
      .toList(growable: false);
  // A language-only pair would make the match unconstrained again. Use
  // it only when there is no known genre in the primary language.
  final styled = matching.where((p) => p.style != null).take(3).toList();
  return styled.isEmpty ? matching.take(1).toList() : styled;
}

List<String> _rank(Map<String, int> scores) {
  final entries = scores.entries.toList()
    ..sort((a, b) {
      final byCount = b.value.compareTo(a.value);
      return byCount == 0 ? a.key.compareTo(b.key) : byCount;
    });
  return entries.map((entry) => entry.key).toList(growable: false);
}

Map<String, _PlaySignal> _currentPlaySignals(String key) {
  final signals = _playSignals(key);
  // Use the untimed 16.0.1 counts as a first-session fallback only. Once
  // timestamped plays exist, old unknown-age values must not resurface simply
  // because the new values aged while the app was unused.
  if (signals.values.any((signal) => signal.lastPlayedAtMs != null)) {
    signals.removeWhere((_, signal) => signal.lastPlayedAtMs == null);
  }
  return signals;
}

List<String> _rankedTaste(String key, DateTime? now) => _rankedPlays(
  _currentPlaySignals(key),
  (now ?? DateTime.now()).millisecondsSinceEpoch,
).map((entry) => entry.key).toList(growable: false);

List<String> getFridayTasteArtists({DateTime? now}) =>
    _rankedTaste(_artistKey, now);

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
    await Hive.box(_boxName).deleteAll([
      _pairKey,
      _languageKey,
      _moodKey,
      _artistKey,
      ..._legacyPlayKeys,
    ]);
  }
}
