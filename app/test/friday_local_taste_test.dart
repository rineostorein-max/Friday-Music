import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:musify/services/friday_local_taste.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/friday_taste_pair.dart';

void main() {
  List<String> pairs({DateTime? now}) =>
      getFridayTastePairs(now: now).map(fridayPairKey).toList();

  test(
    'qualified playback ranks independent of search and persists locally',
    () async {
      final directory = await Directory.systemTemp.createTemp('friday_taste_');
      Hive.init(directory.path);
      addTearDown(() async {
        await Hive.close();
        await directory.delete(recursive: true);
      });
      var box = await Hive.openBox('userNoBackup');
      recordFridaySearchQuery('  Hindi    rap  ');
      recordFridaySearchQuery('hindi rap');
      recordFridaySearchQuery('Arabic songs');
      recordFridayPlayedTaste({
        'homeLanguage': 'ml',
        'homeMood': 'melody',
        'genre': 'Islamic',
        'artist': 'Artist B • Artist A',
      });
      recordFridayPlayedTaste({'homeLanguage': 'ml', 'artist': 'artist B'});
      expect(pairs(), ['ml|islamic']);
      expect(getFridayTasteArtists(), ['Artist B', 'Artist A']);
      expect(getFridayTasteQueries(HomeCategory.hindi), ['hindi rap']);
      await box.close();
      box = await Hive.openBox('userNoBackup');
      expect(pairs(), ['ml|islamic']);
      expect(getFridayTasteArtists().first, 'Artist B');
      await clearFridaySearchTaste();
      expect(pairs(), ['ml|islamic']);
      expect(getFridayTasteQueries(HomeCategory.hindi), isEmpty);
      await clearFridayPlayedTaste();
      expect(pairs(), isEmpty);
      expect(getFridayTasteArtists(), isEmpty);
      expect(box.isEmpty, isTrue);
    },
  );

  test(
    'recent qualifying plays outrank older plays and persist checkpoints',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'friday_recency_',
      );
      Hive.init(directory.path);
      addTearDown(() async {
        await Hive.close();
        await directory.delete(recursive: true);
      });
      var box = await Hive.openBox('userNoBackup');
      final now = DateTime.utc(2026, 12, 18);
      final old = now.subtract(const Duration(days: 42));
      for (var i = 0; i < 5; i++) {
        recordFridayPlayedTaste({
          'homeLanguage': 'hi',
          'genre': 'melody',
          'artist': 'Old Artist',
        }, playedAt: old);
      }
      recordFridaySearchQuery('Hindi melody');
      recordFridayPlayedTaste({
        'homeLanguage': 'ar',
        'genre': 'nasheed',
        'artist': 'Recent Artist',
      }, playedAt: now);
      expect(pairs(now: now), ['ar|islamic']);
      expect(getFridayTasteArtists(now: now), ['Recent Artist', 'Old Artist']);
      await box.close();
      box = await Hive.openBox('userNoBackup');
      final storedPairs = box.get('fridayValidPlayPairsV1') as Map;
      expect(storedPairs['hi|melody'], {
        'frequency': 5,
        'weight': 5.0,
        'lastPlayedAtMs': old.millisecondsSinceEpoch,
      });
      expect(
        (storedPairs['ar|islamic'] as Map)['lastPlayedAtMs'],
        now.millisecondsSinceEpoch,
      );
      expect(pairs(now: now), ['ar|islamic']);

      // A single new play adds one point to the aged checkpoint rather than
      // restoring the five old plays to full weight.
      recordFridayPlayedTaste({'homeLanguage': 'ar'}, playedAt: now);
      recordFridayPlayedTaste({
        'homeLanguage': 'hi',
        'genre': 'melody',
      }, playedAt: now);
      expect(pairs(now: now), ['ar|islamic']);
      final updated = box.get('fridayValidPlayPairsV1') as Map;
      expect((updated['hi|melody'] as Map)['weight'], closeTo(1.625, .0001));
    },
  );

  test(
    'integer counts from earlier releases survive without fake timestamps',
    () async {
      final directory = await Directory.systemTemp.createTemp('friday_legacy_');
      Hive.init(directory.path);
      addTearDown(() async {
        await Hive.close();
        await directory.delete(recursive: true);
      });
      final box = await Hive.openBox('userNoBackup');
      final now = DateTime.utc(2026, 12, 18);
      await box.put('fridayValidPlayLanguageCounts', {'ml': 100, 'en': 2});
      await box.put('fridayValidPlayMoodCounts', {'hipHop': 500});
      expect(pairs(now: now), ['ml|']);
      recordFridayPlayedTaste({'homeLanguage': 'ml'}, playedAt: now);
      final data = box.get('fridayValidPlayPairsV1') as Map;
      expect((data['ml|'] as Map)['frequency'], 1);
      expect(
        (data['ml|'] as Map)['lastPlayedAtMs'],
        now.millisecondsSinceEpoch,
      );
      expect(pairs(now: now), ['ml|']);
      await clearFridayPlayedTaste();
      expect(pairs(now: now), isEmpty);
    },
  );
}
