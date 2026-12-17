import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:musify/services/friday_local_taste.dart';
import 'package:musify/services/home_discovery_policy.dart';

void main() {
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
      expect(getFridayTasteLanguages(), ['ml']);
      expect(getFridayTasteMoods(), ['islamic', 'melody']);
      expect(getFridayTasteArtists(), ['Artist B', 'Artist A']);
      expect(getFridayTasteQueries(HomeCategory.hindi), ['hindi rap']);
      await box.close();
      box = await Hive.openBox('userNoBackup');
      expect(getFridayTasteLanguages().first, 'ml');
      expect(getFridayTasteArtists().first, 'Artist B');
      await clearFridaySearchTaste();
      expect(getFridayTasteLanguages(), ['ml']);
      expect(getFridayTasteQueries(HomeCategory.hindi), isEmpty);
      await clearFridayPlayedTaste();
      expect(getFridayTasteLanguages(), isEmpty);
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
          'homeMood': 'melody',
          'artist': 'Old Artist',
        }, playedAt: old);
      }
      recordFridaySearchQuery('Hindi melody');
      recordFridayPlayedTaste({
        'homeLanguage': 'ar',
        'genre': 'nasheed',
        'artist': 'Recent Artist',
      }, playedAt: now);
      expect(getFridayTasteLanguages(now: now), ['ar', 'hi']);
      expect(getFridayTasteMoods(now: now), ['islamic', 'melody']);
      expect(getFridayTasteArtists(now: now), ['Recent Artist', 'Old Artist']);
      expect(getFridayTasteCategories(now: now), [
        HomeCategory.arabic,
        HomeCategory.islamic,
        HomeCategory.hindi,
        HomeCategory.melody,
      ]);

      await box.close();
      box = await Hive.openBox('userNoBackup');
      final languages = box.get('fridayValidPlayLanguageCounts') as Map;
      expect(languages['hi'], {
        'frequency': 5,
        'weight': 5.0,
        'lastPlayedAtMs': old.millisecondsSinceEpoch,
      });
      expect(
        (languages['ar'] as Map)['lastPlayedAtMs'],
        now.millisecondsSinceEpoch,
      );
      expect(getFridayTasteLanguages(now: now).first, 'ar');

      // A single new play adds one point to the aged checkpoint rather than
      // restoring the five old plays to full weight.
      recordFridayPlayedTaste({'homeLanguage': 'ar'}, playedAt: now);
      recordFridayPlayedTaste({'homeLanguage': 'hi'}, playedAt: now);
      expect(getFridayTasteLanguages(now: now), ['ar', 'hi']);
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
      expect(getFridayTasteLanguages(now: now), ['ml', 'en']);
      recordFridayPlayedTaste({'homeLanguage': 'ml'}, playedAt: now);
      final data = box.get('fridayValidPlayLanguageCounts') as Map;
      expect((data['ml'] as Map)['frequency'], 101);
      expect((data['ml'] as Map)['lastPlayedAtMs'], now.millisecondsSinceEpoch);
      expect(getFridayTasteLanguages(now: now), ['ml']);
      await clearFridayPlayedTaste();
      expect(getFridayTasteLanguages(now: now), isEmpty);
    },
  );
}
