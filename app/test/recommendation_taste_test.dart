import 'package:flutter_test/flutter_test.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/recommendation_taste.dart';

void main() {
  const english = {
    'ytid': 'english-1',
    'title': 'An English ballad',
    'artist': 'Adele',
    'homeLanguage': 'en',
    'homeMood': 'melody',
    'listeningCount': 25,
  };
  const malayalam = {
    'ytid': 'malayalam-1',
    'title': 'June',
    'artist': 'Singer',
    'homeLanguage': 'ml',
    'listeningCount': 1,
  };

  test('Local play frequency ranks language, mood and named artists', () {
    final taste = HomeTaste.fromHistory([malayalam, english], []);
    final signals = recommendationSignals(taste, {
      'adele': 'Adele',
      'singer': 'Singer',
    });
    expect(signals.languages.first, 'en');
    expect(signals.artists.first, 'Adele');
    expect(signals.moods.first, 'melody');
    expect(preferenceCatalogQuery(signals), 'English Melody Adele songs');
  });

  test('Playback recommendations respect taste and exclude heard IDs', () {
    final taste = HomeTaste.fromHistory([english, malayalam], []);
    final unheard = {...english, 'ytid': 'english-2'};
    expect(
      pickFreshRecommendation(
        [english, malayalam, unheard],
        taste,
        {'english-1'},
      ),
      unheard,
    );
    expect(pickFreshRecommendation([english], taste, {'english-1'}), isNull);
  });

  test('Search language comes from metadata, mood can come from query', () {
    expect(
      tagCatalogTaste(
        {'title': 'Song', 'artist': 'Singer'},
        evidence: 'Tamil soundtrack',
        query: 'Malayalam melody songs',
      ),
      containsPair('homeLanguage', 'ta'),
    );
    expect(
      tagCatalogTaste({'title': 'Song'}, query: 'Melody songs'),
      containsPair('homeMood', 'melody'),
    );
    expect(
      tagCatalogTaste({'title': 'Song'}, query: 'Tamil songs'),
      isNot(contains('homeLanguage')),
    );
  });
  test(
    'Arabic is learned from real evidence, not the script or typed query',
    () {
      const arabic = {
        'title': 'تملي معاك',
        'artist': 'عمرو دياب',
        'listeningCount': 30,
      };
      expect(homeSongLanguages(arabic), {'ar'});
      final taste = HomeTaste.fromHistory([arabic, malayalam], []);
      final signals = recommendationSignals(taste, {'عمرو_دياب': 'عمرو دياب'});
      expect(signals.languages.first, 'ar');
      expect(preferenceCatalogQuery(signals), startsWith('Arabic '));
      expect(
        tagCatalogTaste({'title': 'Ya Tabtab', 'artist': 'Nancy Ajram'}),
        containsPair('homeLanguage', 'ar'),
      );
      expect(
        tagCatalogTaste({'title': 'Unknown'}, query: 'Arabic songs'),
        isNot(contains('homeLanguage')),
      );
      expect(HomeTaste.fromHistory([], []).languages, isEmpty);
    },
  );

  test(
    'Persian, Urdu, Arabic subtitles and ambiguous script are not Arabic',
    () {
      for (final name in [
        'حبیبی • Persian pop',
        'می‌خواهم بروم',
        'دل سے تیری نگاہ • Urdu',
        'Pashto song with Arabic captions',
        'Track with Arabic subtitles',
        'سلام',
        'عمرو دياب • Tamil version',
      ]) {
        expect(
          homeHasLanguage(HomeCategory.arabic, name),
          isFalse,
          reason: name,
        );
      }
    },
  );

  test('subtitle credit does not disqualify an Arabic recording', () {
    expect(
      homeHasLanguage(HomeCategory.arabic, 'تملي معاك • English subtitles'),
      isTrue,
    );
    expect(
      homeHasLanguage(HomeCategory.arabic, 'Taa • Al Shami • Urdu translation'),
      isTrue,
    );
  });

  test(
    'automatic Arabic suggestion favors a new Arabic track but can fall back',
    () {
      const arabic = {'ytid': 'arabic-1', 'title': 'قلبي', 'artist': 'Fairuz'};
      final taste = HomeTaste.fromHistory([english], []);
      expect(
        pickFreshRecommendation(
          [english, arabic],
          taste,
          {},
          preferredLanguage: 'ar',
        ),
        arabic,
      );
      expect(
        pickFreshRecommendation(
          [english, arabic],
          taste,
          {'arabic-1'},
          preferredLanguage: 'ar',
        ),
        english,
      );
    },
  );
}
