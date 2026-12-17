import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:musify/services/echo_discovery.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/home_startup_preview.dart';
import 'package:youtube_music_explode_dart/youtube_music_explode_dart.dart';

void main() {
  late Directory temp;
  const taste = HomeTaste();
  const category = HomeCategory.malayalam;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('friday-preview');
    Hive.init(temp.path);
    await Hive.openBox('cache');
  });

  tearDown(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  test(
    'fresh install can show reviewed Malayalam tracks without the network',
    () {
      final startup = readHomeStartupPreview(category, taste)!;
      expect(startup.songs.length, inInclusiveRange(30, 36));
      expect(
        startup.songs.map((track) => track['ytid']).toSet(),
        hasLength(startup.songs.length),
      );
      expect(
        startup.songs.every((track) => track['homeLanguage'] == 'ml'),
        isTrue,
      );
      expect(readHomeStartupPreview(HomeCategory.trending, taste), isNull);
    },
  );

  test(
    'warm Home reads bounded category metadata after reopening storage',
    () async {
      await saveHomeStartupPreview(
        EchoDiscoveryFeed(
          const [MusicAlbum('album', 'Album Name')],
          List.generate(
            50,
            (i) => {
              'ytid': 'trackid${i.toString().padLeft(4, '0')}',
              'title': 'Song $i',
              'artist': 'Artist Name',
              'duration': 201,
              'streamUrl': 'https://example.com/secret',
              'audioPath': '/should/not/persist',
            },
          ),
          artists: const [
            (
              MusicArtist(id: 'artist', name: 'Artist Name'),
              {
                'ytid': 'trackid0000',
                'title': 'Song 0',
                'artist': 'Artist Name',
                'duration': 201,
              },
            ),
          ],
        ),
      );
      await Hive.close();
      await Hive.openBox('cache');
      final startup = readHomeStartupPreview(category, taste)!;
      expect(startup.songs.length, 50);
      expect(startup.songs.first, {
        'ytid': 'trackid0000',
        'title': 'Song 0',
        'artist': 'Artist Name',
        'duration': 201,
      });
      expect(startup.releases.single.title, 'Album Name');
      expect(startup.artists.single.$1.id, 'artist');
      expect(readHomeStartupPreview(HomeCategory.trending, taste), isNull);

      await Hive.box('cache').clear();
      expect(
        readHomeStartupPreview(category, taste)!.songs.first['ytid'],
        isNot('trackid0000'),
      );
    },
  );

  test('only a full unique standby batch is promoted on startup', () async {
    const testCategory = HomeCategory.trending;
    Map<String, Object> track(int i) => {
      'ytid': 'trackid${i.toString().padLeft(4, '0')}',
      'title': 'Song $i',
      'artist': 'Artist Name',
      'duration': 201,
      'streamUrl': 'https://example.com/not-cached',
    };
    final old = EchoDiscoveryFeed(const [], [track(0)], category: testCategory);
    await saveHomeStartupPreview(old);
    final insufficient = List.generate(49, (i) => track(i + 1));
    expect(
      await stageHomeStartupBatch(
        testCategory,
        [track(0), ...insufficient, track(2)],
        current: old,
        exclude: const {},
      ),
      isFalse,
    );
    expect(
      readHomeStartupPreview(testCategory, taste)!.songs.single['ytid'],
      'trackid0000',
    );
    expect(
      await stageHomeStartupBatch(
        testCategory,
        [track(0), ...insufficient, track(2), track(50)],
        current: old,
        exclude: const {},
      ),
      isTrue,
    );
    expect(
      readFreshStagedHomeBatch(
        testCategory,
        taste,
        exclude: const {'trackid0000'},
      )?.songs.length,
      homeStartupBatchSize,
    );
    expect(
      readFreshStagedHomeBatch(
        testCategory,
        taste,
        exclude: const {'trackid0001'},
      ),
      isNull,
    );
    await Hive.close();
    await Hive.openBox('cache');
    final current = openHomeStartupSession(
      testCategory,
      taste,
      onError: (error) => fail('$error'),
    )!;
    await Hive.box('cache').flush();
    expect(current.songs, hasLength(50));
    expect(homeStartupTrackIds(current.songs), hasLength(50));
    expect(homeStartupTrackIds(current.songs), isNot(contains('trackid0000')));
    expect(current.songs.first, isNot(contains('streamUrl')));
    expect(
      await stageHomeStartupBatch(
        testCategory,
        List.generate(50, (i) => track(i + 51)),
        current: current,
        exclude: const {},
      ),
      isTrue,
    );
    expect(
      openHomeStartupSession(
        testCategory,
        taste,
        onError: (error) => fail('$error'),
      )!.songs.first['ytid'],
      'trackid0001',
    );
  });

  test(
    'startup only primes the first likely online track and skips offline',
    () async {
      final feed = EchoDiscoveryFeed(
        const [],
        [
          {'ytid': 'local:001', 'title': 'Local'},
          {'ytid': 'livetrack01', 'title': 'Live', 'isLive': true},
          {'ytid': 'opening0001', 'title': 'Opening track'},
          {'ytid': 'opening0002', 'title': 'Another track'},
        ],
        category: HomeCategory.malayalam,
        taste: const HomeTaste(),
      );
      final requests = <String>[];
      Future<void> resolve(String id) async => requests.add(id);

      await primeHomeStartupTrack(
        feed,
        isOffline: () => true,
        resolve: resolve,
      );
      expect(requests, isEmpty);
      await primeHomeStartupTrack(
        feed,
        isOffline: () => false,
        resolve: resolve,
      );
      expect(requests, ['opening0001']);
    },
  );
}
