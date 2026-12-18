import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/localization/app_localizations.dart';
import 'package:musify/screens/search_page.dart';
import 'package:musify/services/music_search_policy.dart';
import 'package:musify/services/music_search_results.dart';
import 'package:musify/widgets/custom_search_bar.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import 'package:youtube_music_explode_dart/youtube_music_explode_dart.dart';

Map<String, Object?> _row(
  String id, {
  String? type = 'MUSIC_VIDEO_TYPE_ATV',
  String duration = '5:02',
  String? playlistId,
  String title = 'Asalayavale',
}) => {
  'musicResponsiveListItemRenderer': {
    'playlistItemData': {'videoId': playlistId ?? id},
    'overlay': {
      'musicItemThumbnailOverlayRenderer': {
        'content': {
          'musicPlayButtonRenderer': {
            'playNavigationEndpoint': {
              'watchEndpoint': {
                'videoId': id,
                if (type != null)
                  'watchEndpointMusicSupportedConfigs': {
                    'watchEndpointMusicConfig': {'musicVideoType': type},
                  },
              },
            },
          },
        },
      },
    },
    'flexColumns': [
      for (final text in [title, 'Jakes Bejoy • Khalifa • $duration'])
        {
          'musicResponsiveListItemFlexColumnRenderer': {
            'text': {
              'runs': [
                {'text': text},
              ],
            },
          },
        },
    ],
  },
};

void main() {
  test(
    'blocked phrases normalize punctuation without blocking music terms',
    () {
      for (final query in [
        'Full-movie',
        'movie scene',
        'comedy scenes',
        'TRAILER',
        'teaser',
        'short-film',
        'web series',
        'serial',
        'daily vlog',
        'prank',
        'unboxing',
        'review',
        'reaction',
        'interview',
        'news',
        'gameplay',
        'tutorial',
        'cooking',
        'recipe',
        ' Malayalam • teaser ',
      ]) {
        expect(isBlockedMusicQuery(query), isTrue, reason: query);
      }
      for (final query in [
        'Movie song',
        'Album song',
        'BGM',
        'നെഞ്ചാടിയേ',
        'Newsboys song',
      ]) {
        expect(isBlockedMusicQuery(query), isFalse, reason: query);
      }
    },
  );

  test('catalog candidates reject unknown, live, long and raw results', () {
    bool allowed({
      String title = 'Nee Thanne',
      String author = 'Artist',
      bool music = true,
      bool live = false,
      int? seconds = 180,
    }) => isMusicSearchCandidate(
      title: title,
      author: author,
      isLive: live,
      musicCatalog: music,
      duration: seconds == null ? null : Duration(seconds: seconds),
    );

    expect(allowed(), isTrue);
    expect(allowed(seconds: 3600), isTrue);
    expect(allowed(seconds: 3601), isFalse);
    expect(allowed(seconds: null), isFalse);
    expect(allowed(seconds: 0), isFalse);
    expect(allowed(live: true), isFalse);
    expect(allowed(music: false, title: 'Official video song'), isFalse);
    expect(allowed(title: 'Artist interview'), isFalse);
    expect(allowed(author: ''), isFalse);
  });

  test('clean pre-filter uses lyrics and metadata rather than substrings', () {
    const base = {
      'ytid': '3igIAOJlJ2s',
      'title': 'Asalayavale',
      'artist': 'Jakes Bejoy',
      'duration': 60,
      'catalogType': 'MUSIC_VIDEO_TYPE_ATV',
    };
    expect(isCleanMusicMap(base), isTrue);
    expect(isCleanMusicMap({...base, 'artist': 'The Beatles'}), isTrue);
    expect(isCleanMusicMap({...base, 'title': 'Reverberations'}), isTrue);
    expect(isCleanMusicMap({...base, 'duration': 59}), isFalse);
    expect(isCleanMusicMap({...base, 'duration': null}), isFalse);
    expect(
      isCleanMusicMap({...base, 'catalogType': 'MUSIC_VIDEO_TYPE_UGC'}),
      isFalse,
    );
    expect(
      isCleanMusicMap({...base, 'catalogType': 'MUSIC_VIDEO_TYPE_OMV'}),
      isTrue,
    );
    expect(
      isCleanMusicMap({...base, 'catalogTitle': 'Asalayavale (Slowed)'}),
      isFalse,
    );
    expect(
      isCleanMusicMap({
        ...base,
        'catalogChannels': ['No Copyright'],
      }),
      isFalse,
    );
    expect(
      isCleanMusicMap({...base, 'videoAuthor': 'Karaoke Channel'}),
      isFalse,
    );
    expect(isCleanMusicMap({...base, 'album': 'Film BGM'}), isFalse);
    expect(
      isCleanMusicMap({
        ...base,
        'movie': 'Film Themes',
        'albumTitle': 'Instrumental',
      }),
      isFalse,
    );
    expect(
      isCleanMusicMap({...base, 'catalogCredits': 'Jakes • Dance Beat • 3:00'}),
      isFalse,
    );
    for (final term in [
      'Beat',
      'TYPE–BEAT',
      'Instrumental',
      'Karaoke',
      'BGM',
      'Ringtone',
      'Slowed',
      'Reverb',
      'Lo-fi beat',
      'No Copyright',
      'Prod. by',
    ]) {
      for (final key in ['title', 'movie', 'channel']) {
        expect(
          isCleanMusicMap({...base, key: 'Track — $term'}),
          isFalse,
          reason: '$key / $term',
        );
      }
    }
    expect(musicOfficialPriority(base), 1);
    expect(
      musicOfficialPriority({
        ...base,
        'catalogTitle': 'Asalayavale (Official Audio)',
      }),
      2,
    );
    expect(
      musicOfficialPriority({...base, 'catalogTitle': 'Asalayavale Lyrical'}),
      2,
    );
    expect(
      musicOfficialPriority({...base, 'channel': 'Jakes Bejoy - Topic'}),
      2,
    );
  });

  test(
    'Songs endpoint parsing requires official audio type and duration',
    () async {
      final transport = YoutubeHttpClient(
        MockClient((request) async {
          expect(request.url.host, 'music.youtube.com');
          expect(request.url.path, '/youtubei/v1/search');
          final body = jsonDecode(request.body) as Map;
          expect(body['query'], 'Asalayavale');
          expect(body['context']['client']['clientName'], 'WEB_REMIX');
          expect(body['params'], 'EgWKAQIIAWoMEA4QChADEAQQCRAF');
          return http.Response(
            jsonEncode({
              'items': [
                _row('3igIAOJlJ2s'),
                _row('3igIAOJlJ2s'),
                _row('12345678901', type: 'MUSIC_VIDEO_TYPE_UGC'),
                _row('23456789012', type: 'MUSIC_VIDEO_TYPE_OMV'),
                _row('34567890123', type: null),
                _row('45678901234', duration: '1:00:01'),
                _row('56789012345', duration: 'not shown'),
                _row('86012345678', duration: '0:59'),
                _row('67890123456', duration: '3:73'),
                _row('78901234567', playlistId: '98765432109'),
                {
                  'musicResponsiveListItemRenderer': {
                    'navigationEndpoint': {
                      'browseEndpoint': {'browseId': 'UC_artist'},
                    },
                  },
                },
              ],
            }),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
            request: request,
          );
        }),
      );
      addTearDown(transport.close);
      final songs = await MusicClient(transport)
          .searchDiscoverySongs('Asalayavale');
      expect(songs.single.id.value, '3igIAOJlJ2s');
      expect(songs.single.duration, const Duration(minutes: 5, seconds: 2));
    },
  );

  test(
    'interactive search decodes every official track in a provider page',
    () async {
      final transport = YoutubeHttpClient(
        MockClient(
          (request) async => http.Response(
            jsonEncode({
              'items': [
                for (var i = 0; i < 45; i++)
                  _row('track${i.toString().padLeft(6, '0')}'),
                {
                  'nextContinuationData': {
                    'continuation': 'next-official-songs',
                  },
                },
              ],
            }),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
            request: request,
          ),
        ),
      );
      addTearDown(transport.close);
      final api = MusicClient(transport);
      final regular = await api.searchDiscoverySongsPage('Asalayavale');
      final full = await api.searchDiscoverySongsPage(
        'Asalayavale',
        maxTracks: null,
      );
      expect(regular.tracks.length, 30);
      expect(full.tracks.length, 45);
      expect(full.continuation, 'next-official-songs');
    },
  );

  test(
    'provider-ranked mode keeps official songs without duration limits',
    () async {
      final transport = YoutubeHttpClient(
        MockClient((request) async {
          expect(
            (jsonDecode(request.body) as Map)['query'],
            'Islamic Arabic songs',
          );
          return http.Response(
            jsonEncode({
              'items': [
                _row(
                  '10000000000',
                  type: 'MUSIC_VIDEO_TYPE_OMV',
                  duration: '0:53',
                ),
                _row('20000000000', duration: 'not shown'),
                _row(
                  '30000000000',
                  type: 'MUSIC_VIDEO_TYPE_UGC',
                  title: 'Daily vlog',
                ),
                _row(
                  '40000000000',
                  type: 'MUSIC_VIDEO_TYPE_SHORTS',
                  title: 'Short',
                ),
                _row('50000000000', type: null),
                _row('60000000000', duration: '1:01:00'),
              ],
              'nextContinuationData': {'continuation': 'next'},
            }),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
            request: request,
          );
        }),
      );
      addTearDown(transport.close);
      final page = await MusicClient(transport).searchDiscoverySongsPage(
        'Islamic Arabic songs',
        preserveProviderSongs: true,
        maxTracks: null,
      );
      expect(page.tracks.map((track) => track.id.value), [
        '10000000000',
        '20000000000',
        '60000000000',
      ]);
      expect(page.continuation, 'next');
    },
  );

  testWidgets('interactive query reaches provider unchanged after debounce', (
    tester,
  ) async {
    final storage = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('lokify-search-');
      Hive.init(dir.path);
      await Hive.openBox<dynamic>('user');
      return dir;
    });
    addTearDown(() async {
      await Hive.close();
      await storage!.delete(recursive: true);
    });
    final queries = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SearchPage(
          loadSongs: (query) async {
            queries.add(query);
            return [];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.enterText(field, 'Mov');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(field, 'Movie song');
    await tester.pump(const Duration(milliseconds: 299));
    expect(queries, isEmpty);
    final search = tester.widget<CustomSearchBar>(find.byType(CustomSearchBar));
    await tester.runAsync(() async {
      final box = Hive.box<dynamic>('user');
      final written = box.watch(key: 'searchHistory').first;
      search.onSubmitted('Movie song');
      await written.timeout(const Duration(seconds: 3));
      await box.flush();
    });
    await tester.pumpAndSettle();
    expect(queries, ['Movie song']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('song rows stay in provider order and append a continuation', (
    tester,
  ) async {
    final storage = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('lokify-paged-search-');
      Hive.init(dir.path);
      for (final name in ['user', 'settings', 'userNoBackup', 'cache']) {
        await Hive.openBox<dynamic>(name);
      }
      return dir;
    });
    addTearDown(() async {
      await Hive.close();
      await storage!.delete(recursive: true);
    });
    tester.view.physicalSize = const Size(430, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final cursors = <String?>[];
    final next = Completer<MusicSearchPage>();
    searchHistoryNotifier.value = ['Rap keyword from history'];
    Map track(int number) => {
      'ytid': '$number',
      'title': 'Rap $number',
      'artist': 'Artist',
      'duration': 180,
    };
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SearchPage(
          loadPage: (_, cursor) async {
            cursors.add(cursor);
            return cursor == null
                ? MusicSearchPage([
                    {...track(0), 'title': 'Unrelated Ballad'},
                    for (var i = 1; i <= 25; i++) track(i),
                  ], cursor: 'next')
                : next.future;
          },
        ),
      ),
    );
    expect(find.text('Rap keyword from history'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Rap');
    await tester.pump();
    expect(find.text('Rap keyword from history'), findsNothing);
    final search = tester.widget<CustomSearchBar>(find.byType(CustomSearchBar));
    await tester.runAsync(() async {
      final box = Hive.box<dynamic>('user');
      final written = box.watch(key: 'searchHistory').first;
      search.onSubmitted('Rap');
      await written.timeout(const Duration(seconds: 3));
      await box.flush();
    });
    await tester.pumpAndSettle();
    expect(find.text('Rap 1'), findsOneWidget);
    expect(find.text('Unrelated Ballad'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Unrelated Ballad')).dy,
      lessThan(tester.getTopLeft(find.text('Rap 1')).dy),
    );
    final scrollView = find
        .descendant(
          of: find.byKey(const ValueKey('music-search-scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    final position = tester.state<ScrollableState>(scrollView).position;
    position.jumpTo(position.maxScrollExtent * .50);
    await tester.pump();
    expect(cursors, [null]);
    position.jumpTo(position.maxScrollExtent * .64);
    await tester.pump();
    expect(cursors, [null, 'next']);
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    expect(find.text('Loading songs…'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    next.complete(
      MusicSearchPage([
        track(25),
        {...track(27), 'title': 'Unrelated Jazz'},
        track(26),
      ]),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Loading songs…'), findsNothing);
    position.jumpTo(position.maxScrollExtent * .64);
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Rap 20'),
      300,
      scrollable: scrollView,
    );
    expect(find.text('Rap 20'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Rap 26'),
      300,
      scrollable: scrollView,
    );
    expect(find.text('Rap 26'), findsOneWidget);
    expect(find.text('Unrelated Jazz'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Unrelated Jazz')).dy,
      lessThan(tester.getTopLeft(find.text('Rap 26')).dy),
    );
    expect(find.text('Rap 25'), findsOneWidget);
    expect(cursors.take(2), [null, 'next']);
    await tester.pumpWidget(const SizedBox.shrink());
    // Song titles can schedule a delayed marquee start; drain that delay
    // after disposal so it cannot outlive the fake widget-test clock.
    await tester.pump(const Duration(seconds: 2));
  });
}
