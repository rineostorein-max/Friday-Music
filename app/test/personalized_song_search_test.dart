import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/listening_completion_profile.dart';
import 'package:musify/services/music_search_results.dart';
import 'package:musify/services/personalized_song_ranking.dart';

Map song(String id, String title, String language, String artist) => {
  'ytid': id,
  'title': title,
  'homeLanguage': language,
  'artist': artist,
  'duration': 180,
  'catalogType': 'MUSIC_VIDEO_TYPE_ATV',
};

void main() {
  const profile = SearchTasteProfile(
    taste: HomeTaste(languages: {'ar': 5}, artists: {'amrdiab': 4}),
    language: HomeCategory.arabic,
    recentIds: {'aaaaaaaaaaa'},
    previousIds: {'bbbbbbbbbbb'},
    artists: ['Amr Diab'],
  );
  final exact = song('aaaaaaaaaaa', 'Exact Request', 'ar', 'Amr Diab');
  final newSong = song('ccccccccccc', 'New Arabic song', 'ar', 'Amr Diab');
  final otherLanguage = song('ddddddddddd', 'Malayalam song', 'ml', 'Other');

  test(
    'taste boosts Arabic; exact intentionally searched song remains first',
    () {
      expect(profile.order([otherLanguage, exact, newSong]).first, newSong);
      expect(
        profile.order([
          otherLanguage,
          newSong,
          exact,
        ], query: 'Exact Request').first,
        exact,
      );
    },
  );

  test(
    'discovery races sources, rejects repeats, beats and off-language rows',
    () async {
      final pending = Completer<List<Map>>();
      final seenAlready = song('bbbbbbbbbbb', 'Known Arabic', 'ar', 'Amr Diab');
      final beat = song('eeeeeeeeeee', 'Arabic Type Beat', 'ar', 'Amr Diab');
      final later = song(
        'fffffffffff',
        'Another Arabic song',
        'ar',
        'Amr Diab',
      );
      var count = 0;
      final first = Completer<List<Map>>();
      final batches = <List<Map>>[];
      final finished =
          discoverFreshSongs(
            profile: profile,
            edition: 0,
            load: (query) {
              expect(query, startsWith('Arabic'));
              return count++ == 0
                  ? pending.future
                  : Future.value([
                      newSong,
                      seenAlready,
                      exact,
                      beat,
                      otherLanguage,
                    ]);
            },
          ).forEach((batch) {
            batches.add(batch);
            if (!first.isCompleted) first.complete(batch);
          });
      expect(await first.future, [newSong]);
      pending.complete([newSong, later]);
      await finished;
      expect(batches, [
        [newSong],
        [later],
      ]);
    },
  );

  test(
    'specific query stays relevant; seen songs do not fill related results',
    () async {
      final played = song(
        'aaaaaaaaaaa',
        'Familiar Arabic Rap',
        'ar',
        'Amr Diab',
      );
      final fresh = {...newSong, 'title': 'Fresh Arabic Rap'};
      final session = MusicSearchSession(
        'Arabic rap',
        (query, _) async =>
            MusicSearchPage(query == 'Arabic rap' ? [] : [played, fresh]),
        profile: profile,
      );
      expect((await session.loadNext()).single['ytid'], 'ccccccccccc');
    },
  );

  test(
    'explicit BGM requests do not turn into unlabeled instrumental results',
    () async {
      var called = false;
      final session = MusicSearchSession('Malayalam BGM', (_, _) async {
        called = true;
        return MusicSearchPage([newSong]);
      });
      expect(await session.loadNext(), isEmpty);
      expect(called, isFalse);
    },
  );

  test(
    'completion is persisted locally from audible time and can be cleared',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'friday-completion',
      );
      Hive.init(directory.path);
      addTearDown(() async {
        await Hive.close();
        await directory.delete(recursive: true);
      });
      await Hive.openBox('userNoBackup');
      rememberListeningCompletion(
        'a',
        const Duration(seconds: 20),
        const Duration(seconds: 100),
      );
      rememberListeningCompletion(
        'a',
        const Duration(seconds: 80),
        const Duration(seconds: 100),
      );
      await Hive.close();
      await Hive.openBox('userNoBackup');
      expect(readListeningCompletion()['a'], closeTo(.41, .001));
      final taste = HomeTaste.fromHistory(
        [
          {...otherLanguage, 'ytid': 'a'},
          {...newSong, 'ytid': 'b'},
        ],
        [],
        completion: {'a': .1, 'b': .95},
      );
      expect(taste.languages['ar'], greaterThan(taste.languages['ml']!));
      await clearListeningCompletion();
      expect(readListeningCompletion(), isEmpty);
    },
  );
}
