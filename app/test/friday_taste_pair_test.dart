import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:musify/services/friday_local_taste.dart';
import 'package:musify/services/friday_taste_pair.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/recommendation_taste.dart';

void main() {
  const rap = (
    primaryLanguage: HomeCategory.malayalam,
    style: HomeCategory.hipHop,
  );
  const mappila = (
    primaryLanguage: HomeCategory.malayalam,
    style: HomeCategory.islamic,
  );

  test('whole compound queries anchor Rap and Mappila to Malayalam', () {
    expect(parseFridayTastePair('Malayalam Rap'), rap);
    expect(parseFridayTastePair('Arabic Malayalam songs'), mappila);
    expect(parseFridayTastePair('Mappilappattu'), mappila);
    expect(parseFridayTastePair('Rap'), isNull);
    expect(
      parseFridayTastePair('Arabic songs')?.primaryLanguage,
      HomeCategory.arabic,
    );
    expect(
      parseFridayTastePair('English Rap with Malayalam subtitles')
          ?.primaryLanguage,
      HomeCategory.english,
    );
  });

  test('query context cannot reclassify a foreign or unverified result', () {
    final foreign = tagCatalogTaste({
      'title': 'English rap song',
    }, query: 'Malayalam Rap');
    final unknown = tagCatalogTaste({
      'title': 'Unlabelled rap song',
    }, query: 'Malayalam Rap');
    final fusion = tagCatalogTaste({
      'title': 'Mappila Song',
      'artist': 'Artist',
    }, query: 'Arabic Malayalam songs');
    expect(fridayTrackMatchesPair(foreign, rap), isFalse);
    expect(fridayTrackMatchesPair(unknown, rap), isFalse);
    expect(fridayTrackMatchesPair(fusion, mappila), isTrue);
    expect(
      fridayTrackMatchesPair({'title': 'Arabic Nasheed by Fairuz'}, mappila),
      isFalse,
    );
  });

  test(
    'typed searches do not affect scores; qualified pairs are persisted',
    () async {
      final dir = await Directory.systemTemp.createTemp('friday-pairs-');
      Hive.init(dir.path);
      addTearDown(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });
      await Hive.openBox('userNoBackup');
      for (var i = 0; i < 8; i++) {
        recordFridaySearchQuery('Arabic Malayalam songs');
        recordFridaySearchQuery('English Rap');
      }
      expect(getFridayTastePairs(), isEmpty);
      recordFridayPlayedTaste({'title': 'Malayalam Rap'});
      recordFridayPlayedTaste({'title': 'Malayalam Rap', 'artist': 'Fejo'});
      recordFridayPlayedTaste({'title': 'Mappila Song'});
      recordFridayPlayedTaste({'title': 'Arabic Nasheed', 'artist': 'Fairuz'});
      expect(getFridayTastePairs(), [rap, mappila]);
      await Hive.close();
      await Hive.openBox('userNoBackup');
      expect(getFridayTastePairs(), [rap, mappila]);
      await clearFridayPlayedTaste();
      expect(getFridayTastePairs(), isEmpty);
    },
  );

  test('refresh rotates queries without dropping the Malayalam context', () {
    final a = fridayPairQueries([rap, mappila], 0, year: 2026);
    final b = fridayPairQueries([rap, mappila], 1, year: 2026);
    expect(a.keys.first, isNot(b.keys.first));
    expect(
      a.entries.every((entry) => entry.key.startsWith('Malayalam ')),
      isTrue,
    );
    expect(b.values.toSet(), {rap, mappila});
  });
}
