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
      expect(startup.songs.length, 36);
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
}
