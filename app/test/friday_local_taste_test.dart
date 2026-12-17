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
}
