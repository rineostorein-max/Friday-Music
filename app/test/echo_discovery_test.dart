import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/localization/app_localizations.dart';
import 'package:musify/services/echo_discovery.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/home_seen_ledger.dart';
import 'package:musify/services/home_song_catalog.dart';
import 'package:musify/widgets/echo_discovery.dart';
import 'package:musify/widgets/song_bar.dart';
import 'package:musify/widgets/song_catalog_rows.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import 'package:youtube_music_explode_dart/youtube_music_explode_dart.dart';

import 'home_song_catalog_test.dart' show songFixture;

Map<String, dynamic> runs(String text) => {
  'runs': [
    {'text': text},
  ],
};

Map<String, dynamic> row(String title, Map<String, Object?> endpoint) => {
  'musicTwoRowItemRenderer': {
    'title': runs(title),
    'subtitle': runs('Single • 2026'),
    'navigationEndpoint': endpoint,
  },
};

void main() {
  test('Home category order and language evidence stay explicit', () {
    expect(HomeCategory.values.map((c) => c.label), [
      'Malayalam',
      'English',
      'Melody',
      'Trending',
      'Rap / Hip-Hop',
      'Tamil',
      'Energy / Party',
      'Hindi',
      'Lo-Fi / Chill',
      'Telugu',
      'Sad / Feel',
      'Kannada',
      'Workout',
      '90s Hits',
      'Arabic',
      'Islamic',
    ]);
    expect(
      homeHasLanguage(HomeCategory.tamil, 'தமிழ் திரைப்பட பாடல்கள்'),
      isTrue,
    );
    expect(
      homeHasLanguage(HomeCategory.english, 'Taylor Swift - Opalite'),
      isTrue,
    );
    expect(homeHasLanguage(HomeCategory.english, 'เพลงรัก'), isFalse);
    expect(
      homeHasLanguage(HomeCategory.malayalam, 'Khalifa (Tamil version)'),
      isFalse,
    );
  });

  test(
    'local repeated listening gives a preference without pinning the feed',
    () {
      final seed = {
        'artist': 'Artist A',
        'homeLanguage': 'ml',
        'homeMood': 'melody',
      };
      final taste = HomeTaste.fromHistory([
        {...seed, 'listeningCount': 40},
      ], const []);
      final candidate = {...seed, 'ytid': '11111111111'};
      final fresh = {
        'ytid': '22222222222',
        'artist': 'Artist B',
        'homeLanguage': 'ta',
        'homeMood': 'workout',
      };
      expect(taste.score(candidate), greaterThan(taste.score(fresh)));
      expect(
        rankHomeSongs(
          [candidate, fresh],
          taste,
          edition: 1,
          previous: {'11111111111'},
        ).first['ytid'],
        '22222222222',
      );
    },
  );

  test(
    'Echo release browse uses the India catalog and deduplicates albums',
    () async {
      final transport = YoutubeHttpClient(
        MockClient((request) async {
          expect(request.url.host, 'music.youtube.com');
          expect(request.url.path, '/youtubei/v1/browse');
          final body = jsonDecode(request.body) as Map;
          expect(body['browseId'], 'FEmusic_new_releases_albums');
          expect(body['context']['client']['gl'], 'IN');
          final release = row('Album one', {
            'browseEndpoint': {'browseId': 'MPREb_good'},
          });
          return http.Response(
            jsonEncode({
              'items': [
                release,
                release,
                row('Not a release', {
                  'browseEndpoint': {'browseId': 'UC_invalid'},
                }),
              ],
            }),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
            request: request,
          );
        }),
      );
      addTearDown(transport.close);
      final releases = await MusicClient(transport).getNewReleaseAlbums();
      expect(releases.single.id, 'MPREb_good');
      expect(releases.single.title, 'Album one');
    },
  );

  test('Echo home browse keeps playable, unique video rows only', () async {
    final transport = YoutubeHttpClient(
      MockClient((request) async {
        expect((jsonDecode(request.body) as Map)['browseId'], 'FEmusic_home');
        return http.Response(
          jsonEncode({
            'items': [
              row('Thooki', {
                'watchEndpoint': {'videoId': '0Et62HWoy7E'},
              }),
              row('Duplicate', {
                'watchEndpoint': {'videoId': '0Et62HWoy7E'},
              }),
              row('Bad', {
                'watchEndpoint': {'videoId': 'four'},
              }),
            ],
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
          request: request,
        );
      }),
    );
    addTearDown(transport.close);
    final tracks = await MusicClient(transport).getDiscoverySongs();
    expect(tracks.single.id.value, '0Et62HWoy7E');
    expect(tracks.single.title, 'Thooki');
  });

  test('editorial mood filters do not change the Malayalam queue', () {
    final all = editorialSongs();
    expect(all.first['title'], 'Thooki');
    expect(all.map((song) => song['ytid']).toSet().length, all.length);
    expect(
      editorialSongs('Melody').every((song) => song['category'] == 'Melody'),
      isTrue,
    );
    expect(
      editorialSongs('Energy').any((song) => song['title'] == 'Ada Bommale'),
      isTrue,
    );
  });

  test('Malayalam shelf does not accept generic global or Tamil results', () {
    expect(hasMalayalamEvidence('പുതിയ പാട്ടുകൾ'), isTrue);
    expect(hasMalayalamEvidence('Asalayavale (From Khalifa)'), isTrue);
    expect(hasMalayalamEvidence('Vellarathaaram (Sarvam Maya)'), isTrue);
    expect(hasMalayalamEvidence('Jailer 2 Tamil'), isFalse);
    expect(hasMalayalamEvidence('Pisteando Con La Regida'), isFalse);
    expect(hasMalayalamEvidence('New York ARM Workout'), isFalse);
    expect(editorialSongs().length, 7);
    expect(selectedReleaseSongs().first['ytid'], '3igIAOJlJ2s');
  });

  test(
    'manual refresh prioritizes unseen Malayalam picks without duplicates',
    () {
      final source = [
        ...selectedReleaseSongs(),
        ...editorialSongs('Malayalam', true),
        ...selectedReleaseSongs(),
      ];
      final first = rotateVisibleMalayalam(source, offset: 0);
      final seen = first.map((song) => song['ytid'] as String).toSet();
      final second = rotateVisibleMalayalam(source, offset: 3, previous: seen);
      expect(first.length, 8);
      expect(second.map((song) => song['ytid']).toSet().length, second.length);
      expect(seen.contains(second.first['ytid']), isFalse);
      expect(rotateVisibleMalayalam(const [], offset: 5), isEmpty);
    },
  );

  test(
    'targeted Malayalam request uses real Music host, region and order',
    () async {
      final transport = YoutubeHttpClient(
        MockClient((request) async {
          expect(request.url.host, 'music.youtube.com');
          expect(request.url.path, '/youtubei/v1/search');
          final body = jsonDecode(request.body) as Map;
          expect(body['context']['client']['gl'], 'IN');
          expect(body['query'], 'Malayalam film songs');
          final result = {
            'musicResponsiveListItemRenderer': {
              'playlistItemData': {'videoId': '3igIAOJlJ2s'},
              'overlay': {
                'musicItemThumbnailOverlayRenderer': {
                  'content': {
                    'musicPlayButtonRenderer': {
                      'playNavigationEndpoint': {
                        'watchEndpoint': {
                          'videoId': '3igIAOJlJ2s',
                          'watchEndpointMusicSupportedConfigs': {
                            'watchEndpointMusicConfig': {
                              'musicVideoType': 'MUSIC_VIDEO_TYPE_ATV',
                            },
                          },
                        },
                      },
                    },
                  },
                },
              },
              'flexColumns': [
                for (final text in [
                  'Asalayavale (From Khalifa)',
                  'Jakes Bejoy • Khalifa • 5:02',
                ])
                  {
                    'musicResponsiveListItemFlexColumnRenderer': {
                      'text': runs(text),
                    },
                  },
              ],
            },
          };
          return http.Response(
            jsonEncode({
              'items': [result, result],
            }),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
            request: request,
          );
        }),
      );
      addTearDown(transport.close);
      final tracks = await MusicClient(transport)
          .searchDiscoverySongs('Malayalam film songs');
      expect(tracks.single.id.value, '3igIAOJlJ2s');
      expect(tracks.single.author, 'Jakes Bejoy');
    },
  );

  test(
    'each fallback refresh changes the first five without overusing taste',
    () {
      final catalog = editorialSongs('Malayalam', true);
      final taste = [
        {'ytid': 'personal-1', 'title': 'Liked'},
        {'ytid': 'personal-2', 'title': 'Played'},
      ];
      var previous = <String>{};
      for (var edition = 0; edition < 12; edition++) {
        final mix = discoverySongMix(
          catalog: catalog,
          taste: edition == 0 ? [] : taste,
          edition: edition,
          previous: previous,
          exclude: {catalog.first['ytid'] as String},
        );
        final ids = mix.map((song) => song['ytid'] as String).toSet();
        expect(mix.length, 5);
        expect(ids.length, 5);
        expect(ids.intersection(previous), isEmpty);
        expect(
          ids.where((id) => id.startsWith('personal')).length,
          lessThanOrEqualTo(1),
        );
        expect(ids.contains(catalog.first['ytid']), isFalse);
        previous = ids;
      }
    },
  );

  testWidgets('bounded Home does not expose a Load more button', (
    tester,
  ) async {
    final catalog = HomeSongCatalog(
      ledger: HomeSeenLedger(),
      songLimit: 50,
      isOffline: () => false,
    )..reset(0);
    expect(catalog.hasMore, isTrue);
    Widget page({required bool paginate}) => MaterialApp(
      home: CustomScrollView(
        slivers: [
          SongCatalogSliver(
            catalog: catalog,
            activeSong: null,
            playing: false,
            allowPagination: paginate,
          ),
        ],
      ),
    );
    await tester.pumpWidget(page(paginate: false));
    expect(find.text('Load more songs'), findsNothing);
    await tester.pumpWidget(page(paginate: true));
    expect(find.text('Load more songs'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    catalog.dispose();
  });

  testWidgets('Immersive Home shows playable preview before live metadata', (
    tester,
  ) async {
    final folder = await tester.runAsync(() async {
      final folder = await Directory.systemTemp.createTemp('friday-fast-home-');
      Hive.init(folder.path);
      for (final box in ['settings', 'user', 'userNoBackup']) {
        await Hive.openBox(box);
      }
      return folder;
    });
    addTearDown(() async {
      await Hive.close();
      await folder?.delete(recursive: true);
    });
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final page = Completer<DiscoverySongsPage>();
    final catalog = HomeSongCatalog(
      ledger: HomeSeenLedger(),
      isOffline: () => false,
      loadPage: (_, _) => page.future,
    )..reset(0);
    addTearDown(catalog.dispose);
    final future = catalog
        .loadNext(initial: true)
        .then((_) => EchoDiscoveryFeed(catalog.albums, catalog.songs.toList()));
    final preview = EchoDiscoveryFeed(const [], [
      for (final song in editorialHomeSongs(HomeCategory.malayalam)) song,
    ]);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: EchoDiscovery(
                  feed: future,
                  startupPreview: preview,
                  immersiveHero: true,
                  onRefresh: () {},
                  catalog: catalog,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    final first = find.byKey(const ValueKey('lokify-feature-0'));
    expect(first, findsOneWidget);
    expect(tester.getSize(first).width, 320);
    expect(
      find.descendant(of: first, matching: find.text('Play')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    final text = find.descendant(of: first, matching: find.byType(Text));
    expect(
      tester.widgetList<Text>(text).map((widget) => widget.data),
      contains(preview.songs.first['title']),
    );
    expect(page.isCompleted, isFalse);

    page.complete(
      DiscoverySongsPage([
        for (var i = 0; i < 18; i++)
          songFixture('${56000000000 + i}', 'Malayalam fresh track $i'),
      ]),
    );
    await tester.pump();
    await tester.pump();
    expect(
      tester.widgetList<Text>(text).map((widget) => widget.data),
      contains(startsWith('Malayalam fresh track')),
    );
  });

  testWidgets(
    'phone-width Home pages across the shelf and list, and returns to the filters',
    (tester) async {
      final folder = await tester.runAsync(() async {
        final directory = Directory.systemTemp.createTempSync(
          'lokify-echo-test-',
        );
        Hive.init(directory.path);
        await Hive.openBox<dynamic>('user');
        await Hive.openBox<dynamic>('userNoBackup');
        await Hive.openBox<dynamic>('settings');
        return directory;
      });
      addTearDown(() async {
        await Hive.close();
        folder?.deleteSync(recursive: true);
      });
      tester.view.physicalSize = const Size(360, 810);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final result = Future.value(const EchoDiscoveryFeed([], []));
      var requests = 0;
      final catalog = HomeSongCatalog(
        isOffline: () => false,
        loadPage: (_, cursor) async {
          requests++;
          return DiscoverySongsPage([
            for (var i = 0; i < 10; i++)
              songFixture(
                (50000000000 + requests * 100 + i).toString(),
                'Malayalam page $requests song $i',
              ),
          ], continuation: 'catalog-page-$requests');
        },
      )..reset(0);
      addTearDown(catalog.dispose);
      var edition = 0;
      String? activeSong;
      late StateSetter redraw;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: CustomScrollView(
              key: const ValueKey('test-home-scroll'),
              slivers: [
                SliverToBoxAdapter(
                  child: StatefulBuilder(
                    builder: (context, setState) {
                      redraw = setState;
                      return EchoDiscovery(
                        feed: result,
                        edition: edition,
                        activeSong: activeSong,
                        playing: activeSong != null,
                        catalog: catalog,
                        onRefresh: () {
                          catalog.reset(edition + 1);
                          setState(() => edition++);
                        },
                      );
                    },
                  ),
                ),
                SongCatalogSliver(
                  catalog: catalog,
                  activeSong: null,
                  playing: false,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Thooki'), findsWidgets);
      expect(find.text('Releases'), findsNothing);
      expect(find.text('Playlists'), findsNothing);
      expect(find.text('More Malayalam songs'), findsOneWidget);
      final hero = find.byKey(const ValueKey('friday-hero-pager'));
      final firstCover = find.byKey(const ValueKey('lokify-feature-0'));
      final categories = find.byKey(const ValueKey('lokify-home-categories'));
      expect(
        tester.getCenter(firstCover).dx,
        closeTo(tester.getCenter(categories).dx, .01),
      );
      expect(
        tester.getTopLeft(firstCover).dy - tester.getBottomLeft(categories).dy,
        inInclusiveRange(0, 4),
      );
      expect(tester.widget<PageView>(hero).pageSnapping, isTrue);
      await tester.drag(hero, const Offset(-245, 0));
      await tester.pumpAndSettle();
      final nextCover = find.byKey(const ValueKey('lokify-feature-1'));
      expect(nextCover, findsOneWidget);
      expect(
        tester.getCenter(nextCover).dx,
        closeTo(tester.getCenter(hero).dx, 1),
      );
      final activeDot = find.byKey(const ValueKey('friday-hero-dot-1'));
      expect(
        tester.widget<AnimatedContainer>(activeDot).constraints?.maxWidth,
        18,
      );
      tester.widget<PageView>(hero).controller!.jumpToPage(0);
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: hero, matching: find.text('Thooki')),
        findsOneWidget,
      );
      redraw(() => activeSong = 'kzpS-A3QJqE');
      await tester.pump();
      expect(
        tester
            .widgetList<SongBar>(find.byType(SongBar))
            .any(
              (bar) => bar.currentlyPlaying && bar.song['ytid'] == activeSong,
            ),
        isTrue,
      );
      final horizontal = find.byKey(const ValueKey('horizontal-song-catalog'));
      expect(tester.widget<PageView>(horizontal).pageSnapping, isTrue);
      expect(find.widgetWithText(ChoiceChip, 'Malayalam'), findsOneWidget);
      expect(find.byKey(const ValueKey('tint-below-categories')), findsNothing);
      await tester.ensureVisible(horizontal);
      expect(requests, 0);
      for (var i = 0; i < 5 && requests == 0; i++) {
        await tester.drag(horizontal, const Offset(-320, 0));
        await tester.pumpAndSettle();
        final shelf = find.descendant(
          of: horizontal,
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(shelf).position;
        expect(
          position.pixels / position.viewportDimension,
          closeTo((position.pixels / position.viewportDimension).round(), .01),
        );
      }
      expect(requests, greaterThan(0));
      expect(
        catalog.songs.any((s) => s['title'] == 'Malayalam page 1 song 0'),
        isTrue,
      );
      final mainScroll = find
          .descendant(
            of: find.byKey(const ValueKey('test-home-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.descendant(
          of: find.byType(SongCatalogSliver),
          matching: find.text('Malayalam page 1 song 0'),
        ),
        360,
        scrollable: mainScroll,
        maxScrolls: 25,
      );
      expect(
        tester
            .getCenter(
              find.descendant(
                of: find.byType(SongCatalogSliver),
                matching: find.text('Malayalam page 1 song 0'),
              ),
            )
            .dy,
        inInclusiveRange(0, 810),
      );
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.byTooltip('Refresh song picks'),
        -430,
        scrollable: mainScroll,
        maxScrolls: 25,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Refresh song picks').hitTestable());
      await tester.pumpAndSettle();
      expect(tester.widget<PageView>(hero).pageSnapping, isTrue);
      await tester.ensureVisible(hero);
      await tester.pumpAndSettle();
      final refreshedTitle = tester
          .widget<Text>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('lokify-feature-0')),
                  matching: find.byType(Text),
                )
                .at(1),
          )
          .data;
      expect(refreshedTitle, isNot('Thooki'));
      expect(find.text('See all'), findsNothing);
      final more = find.byKey(const ValueKey('more-horizontal-song-catalog'));
      await tester.ensureVisible(more);
      await tester.pumpAndSettle();
      final moreList = tester.widget<PageView>(more);
      expect(moreList.scrollDirection, Axis.horizontal);
      redraw(() => edition = 0);
      await tester.pumpAndSettle();
      tester.state<ScrollableState>(mainScroll).position.jumpTo(0);
      await tester.pumpAndSettle();
      final melody = find.widgetWithText(ChoiceChip, 'Melody');
      await tester.ensureVisible(melody);
      await tester.pumpAndSettle();
      await tester.tap(melody);
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('friday-hero-pager')),
          matching: find.text('Kaattuchembakam'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
