import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:musify/services/home_song_catalog.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/friday_taste_pair.dart';
import 'package:musify/services/home_seen_ledger.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import 'package:youtube_music_explode_dart/youtube_music_explode_dart.dart';

Video songFixture(
  String id,
  String title, {
  String album = '',
  bool live = false,
}) => Video(
  VideoId(id),
  title,
  'Performer',
  ChannelId('UC0000000000000000000000'),
  null,
  null,
  null,
  album,
  const Duration(minutes: 4),
  ThumbnailSet(id),
  null,
  const Engagement(0, null, null),
  live,
);

Map<String, Object?> searchRow(String id, String title) => {
  'musicResponsiveListItemRenderer': {
    'playlistItemData': {'videoId': id},
    'overlay': {
      'musicItemThumbnailOverlayRenderer': {
        'content': {
          'musicPlayButtonRenderer': {
            'playNavigationEndpoint': {
              'watchEndpoint': {
                'videoId': id,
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
      for (final text in [title, 'Performer • Malayalam soundtrack • 4:00'])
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
    'startup gathers real shelves even when the first song batch is full',
    () async {
      var calls = 0;
      final catalog = HomeSongCatalog(
        ledger: HomeSeenLedger(),
        isOffline: () => false,
        prepareHomeShelves: true,
        initialBatchSize: 2,
        loadPage: (query, _) async {
          calls++;
          final first = query.contains('preferred');
          if (!first)
            await Future<void>.delayed(const Duration(milliseconds: 25));
          return DiscoverySongsPage(
            first
                ? [
                    songFixture('11111111111', 'Malayalam Song One'),
                    songFixture('22222222222', 'Malayalam Song Two'),
                  ]
                : [songFixture('33333333333', 'Malayalam Song Three')],
            albums: first
                ? const {}
                : const {
                    '33333333333': MusicAlbum('realAlbum', 'Malayalam Album'),
                  },
            artists: first
                ? const {}
                : const {
                    '33333333333': [
                      MusicArtist(id: 'realArtist', name: 'Malayalam Artist'),
                    ],
                  },
          );
        },
      );
      addTearDown(catalog.dispose);
      catalog.reset(0, preferredQueries: ['preferred Malayalam songs']);
      await catalog.loadNext(initial: true);
      expect(calls, greaterThan(1));
      expect(catalog.length, 2);
      expect(catalog.hasStartupShelves, isTrue);
      expect(catalog.albums.single.id, 'realAlbum');
      expect(catalog.artists.single.$1.id, 'realArtist');
      expect(catalog.hasMore, isTrue);
    },
  );

  test(
    'Home keeps paging past 50 with stable dedup and reusable shelves',
    () async {
      final calls = <String?>[];
      final ids = List.generate(91, (i) => '${10000000000 + i}');
      final ledger = HomeSeenLedger(
        songs: ids.take(4),
        albums: ['album'],
        artists: ['artist'],
        maxRecentIds: 50,
      );
      final catalog = HomeSongCatalog(
        ledger: ledger,
        recordPageHistory: false,
        recentSongs: ids.take(4).toSet(),
        reuseRecentShelves: true,
        isOffline: () => false,
        initialBatchSize: 50,
        pageBatchSize: 28,
        loadPage: (_, cursor) async {
          calls.add(cursor);
          final tracks = cursor == null ? ids.take(60) : ids.skip(55);
          return DiscoverySongsPage(
            tracks
                .map((id) => songFixture(id, 'Malayalam Song Official Audio'))
                .toList(),
            continuation: cursor == null ? 'page-2' : null,
            artists: {
              for (final id in tracks)
                id: const [MusicArtist(id: 'artist', name: 'Performer')],
            },
            albums: {
              for (final id in tracks)
                id: const MusicAlbum('album', 'Malayalam Album'),
            },
          );
        },
      );
      catalog.reset(1);
      await catalog.loadNext(initial: true);
      expect(catalog.length, 50);
      expect(
        catalog.songs.map((song) => song['ytid']),
        isNot(contains(ids[0])),
      );
      expect(catalog.albums.single.id, 'album');
      expect(catalog.artists.single.$1.id, 'artist');
      await catalog.loadNext();
      expect(catalog.length, 78);
      await catalog.loadNext();
      expect(catalog.length, 91);
      expect(catalog.songs.map((song) => song['ytid']).toSet(), ids.toSet());
      expect(calls, contains('page-2'));
      catalog.dispose();
    },
  );

  test(
    'recent Home history evicts old IDs and writes when length stays fixed',
    () async {
      final saved = <Map<String, List<String>>>[];
      final ledger = HomeSeenLedger(
        songs: ['legacy', 'a', 'b'],
        maxRecentIds: 2,
        write: (ids) async => saved.add(ids),
      );
      expect(ledger.songs, ['a', 'b']);
      await ledger.record(newSongs: ['a', 'c']);
      expect(ledger.songs, ['a', 'c']);
      expect(saved.single['songs'], ['a', 'c']);
    },
  );

  test(
    'paired Home refresh discards unrelated songs and their shelves',
    () async {
      const pair = (
        primaryLanguage: HomeCategory.malayalam,
        style: HomeCategory.hipHop,
      );
      final queries = <String>[];
      final catalog = HomeSongCatalog(
        ledger: HomeSeenLedger(),
        isOffline: () => false,
        initialBatchSize: 4,
        loadPage: (query, _) async {
          queries.add(query);
          final fresh = query.contains('independent');
          return DiscoverySongsPage(
            [
              songFixture('11111111111', 'English Rap Official Audio'),
              songFixture('22222222222', 'Malayalam Melody Original Audio'),
              songFixture('33333333333', 'Unlabelled Rap Official Audio'),
              if (fresh)
                songFixture('55555555555', 'New Malayalam Rap')
              else
                songFixture('44444444444', 'Malayalam Rap Official Audio'),
            ],
            artists: const {
              '11111111111': [
                MusicArtist(id: 'foreign', name: 'Foreign Rapper'),
              ],
              '22222222222': [
                MusicArtist(id: 'melody', name: 'Different Style'),
              ],
              '33333333333': [
                MusicArtist(id: 'unknown', name: 'Unknown Rapper'),
              ],
              '44444444444': [
                MusicArtist(id: 'first', name: 'First Malayalam Rapper'),
              ],
              '55555555555': [
                MusicArtist(id: 'second', name: 'New Malayalam Rapper'),
              ],
            },
            albums: const {
              '11111111111': MusicAlbum('foreign', 'English Rap Album'),
            },
          );
        },
      );
      addTearDown(catalog.dispose);
      for (final edition in [0, 1]) {
        catalog.reset(
          edition,
          pairedQueries: {
            fridayPairQueries([pair], edition).keys.first: pair,
          },
        );
        await catalog.loadNext(initial: true);
        expect(
          catalog.songs.single['ytid'],
          edition == 0 ? '44444444444' : '55555555555',
        );
        expect(catalog.artists.single.$1.id, edition == 0 ? 'first' : 'second');
        expect(catalog.albums, isEmpty);
      }
      expect(queries.toSet(), hasLength(2));
    },
  );

  test(
    'initial 50 and next 28 retain provider overflow without a total cap',
    () async {
      final catalog = HomeSongCatalog(
        ledger: HomeSeenLedger(),
        isOffline: () => false,
        initialBatchSize: 50,
        pageBatchSize: 28,
        loadPage: (_, __) async => DiscoverySongsPage([
          for (var i = 0; i < 100; i++)
            songFixture(i.toString().padLeft(11, '0'), 'Malayalam Track $i'),
        ]),
      )..reset(0);
      addTearDown(catalog.dispose);
      await catalog.loadNext(initial: true);
      expect(catalog.length, 50);
      await catalog.loadNext();
      expect(catalog.length, 78);
      await catalog.loadNext();
      expect(catalog.length, 100);
      expect(catalog.songs.map((song) => song['ytid']).toSet(), hasLength(100));
    },
  );

  test(
    'capped Home rejects extra results and stops requesting pages',
    () async {
      var requests = 0;
      final catalog = HomeSongCatalog(
        ledger: HomeSeenLedger(),
        isOffline: () => false,
        songLimit: 2,
        loadPage: (_, _) async {
          requests++;
          return DiscoverySongsPage([
            songFixture('11111111111', 'Malayalam First'),
            songFixture('22222222222', 'Malayalam Second'),
            songFixture('33333333333', 'Malayalam Third'),
          ]);
        },
      )..reset(0);
      addTearDown(catalog.dispose);
      await catalog.loadNext(initial: true);
      expect(catalog.songs.map((song) => song['ytid']), [
        '11111111111',
        '22222222222',
      ]);
      expect(catalog.hasMore, isFalse);
      final previous = requests;
      await catalog.loadNext(retry: true);
      expect(requests, previous);
      catalog.appendDiscovery([
        {'ytid': '44444444444'},
      ]);
      expect(catalog.length, 2);
    },
  );

  test(
    'Home checks album and channel metadata before publishing tracks',
    () async {
      final catalog = HomeSongCatalog(
        ledger: HomeSeenLedger(),
        isOffline: () => false,
        loadPage: (_, _) async => DiscoverySongsPage(
          [
            songFixture('11111111111', 'Malayalam First'),
            songFixture('22222222222', 'Malayalam Second'),
            songFixture('33333333333', 'Malayalam Official Audio'),
            songFixture('44444444444', 'Malayalam Fourth'),
          ],
          albums: const {
            '11111111111': MusicAlbum('MPREb_1', 'Instrumental collection'),
          },
          artists: const {
            '22222222222': [MusicArtist(id: 'UC_fake', name: 'No Copyright')],
          },
          trackTypes: const {
            '33333333333': 'MUSIC_VIDEO_TYPE_ATV',
            '44444444444': 'MUSIC_VIDEO_TYPE_UGC',
          },
        ),
      )..reset(0);
      addTearDown(catalog.dispose);
      await catalog.loadNext();
      expect(catalog.songs.single['ytid'], '33333333333');
      expect(catalog.songs.single['catalogType'], 'MUSIC_VIDEO_TYPE_ATV');
      expect(catalog.albums, isEmpty);
      expect(catalog.artists, isEmpty);
    },
  );

  test('Echo-style browse only accepts official timed audio rows', () async {
    final trailer = searchRow('03030303030', 'Malayalam trailer');
    final inner = trailer['musicResponsiveListItemRenderer'] as Map;
    inner['overlay']['musicItemThumbnailOverlayRenderer']['content']['musicPlayButtonRenderer']['playNavigationEndpoint']['watchEndpoint']['watchEndpointMusicSupportedConfigs']['watchEndpointMusicConfig']['musicVideoType'] =
        'MUSIC_VIDEO_TYPE_UGC';
    final transport = YoutubeHttpClient(
      MockClient((request) async {
        expect(request.url.path, endsWith('/browse'));
        expect((jsonDecode(request.body) as Map)['browseId'], 'FEmusic_home');
        return http.Response(
          jsonEncode({
            'rows': [
              searchRow('01010101010', 'Malayalam first'),
              searchRow('01010101010', 'Malayalam duplicate'),
              trailer,
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
          request: request,
        );
      }),
    );
    addTearDown(transport.close);
    final result = await MusicClient(transport).getHomeBrowseSongsPage();
    expect(result.tracks.single.id.value, '01010101010');
  });

  test(
    'browse arrives before stalled search, then merges without duplicates',
    () async {
      final browse = Completer<DiscoverySongsPage>();
      final search = Completer<DiscoverySongsPage>();
      final catalog = HomeSongCatalog(
        isOffline: () => false,
        ledger: HomeSeenLedger(),
        loadBrowse: () => browse.future,
        loadPage: (_, _) => search.future,
      );
      addTearDown(catalog.dispose);
      catalog.reset(0);
      final loading = catalog.loadNext(initial: true);
      final one = songFixture('01010101010', 'Malayalam first');
      browse.complete(DiscoverySongsPage([one]));
      await Future<void>.delayed(Duration.zero);
      expect(catalog.length, 1);
      expect(catalog.loading, isTrue);
      search.complete(
        DiscoverySongsPage([
          one,
          songFixture('02020202020', 'Malayalam second'),
        ]),
      );
      await loading;
      expect(catalog.songs.map((song) => song['ytid']), [
        '01010101010',
        '02020202020',
      ]);
      expect(catalog.retryRequired, isFalse);
    },
  );

  test(
    'Music search requests the returned continuation and parses its tracks',
    () async {
      final transport = YoutubeHttpClient(
        MockClient((request) async {
          final token = request.url.queryParameters['continuation'];
          final body = jsonDecode(request.body) as Map;
          expect(body['context']['client']['gl'], 'IN');
          final response = token == null
              ? {
                  'contents': {
                    'musicShelfRenderer': {
                      'contents': [searchRow('01010101010', 'Malayalam first')],
                      'continuations': [
                        {
                          'nextContinuationData': {
                            'continuation': 'first-page-token',
                          },
                        },
                      ],
                    },
                  },
                }
              : {
                  'continuationContents': {
                    'musicShelfContinuation': {
                      'contents': [
                        searchRow('02020202020', 'Malayalam second'),
                      ],
                    },
                  },
                };
          if (token != null) {
            expect(token, 'first-page-token');
            expect(request.url.queryParameters['ctoken'], token);
            expect(body.containsKey('query'), isFalse);
          }
          return http.Response(
            jsonEncode(response),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );
      addTearDown(transport.close);
      final client = MusicClient(transport);
      final first = await client.searchDiscoverySongsPage('Malayalam');
      expect(first.continuation, 'first-page-token');
      expect(first.tracks.single.description, contains('Malayalam soundtrack'));
      expect(first.tracks.single.duration, const Duration(minutes: 4));
      final second = await client.searchDiscoverySongsPage(
        'Malayalam',
        continuation: first.continuation,
      );
      expect(second.tracks.single.id.value, '02020202020');
      expect(second.continuation, isNull);
    },
  );

  test('API preserves canonical album and artist link IDs', () async {
    final row = jsonDecode(
      jsonEncode(searchRow('01010101010', 'Malayalam song')),
    ) as Map;
    final item = row['musicResponsiveListItemRenderer']! as Map;
    item['flexColumns'][1]['musicResponsiveListItemFlexColumnRenderer']['text']['runs'] =
        [
          {
            'text': 'Performer',
            'navigationEndpoint': {
              'browseEndpoint': {
                'browseId': 'UC0000000000000000000000',
                'browseEndpointContextSupportedConfigs': {
                  'browseEndpointContextMusicConfig': {
                    'pageType': 'MUSIC_PAGE_TYPE_ARTIST',
                  },
                },
              },
            },
          },
          {'text': ' • '},
          {
            'text': 'Malayalam Album',
            'navigationEndpoint': {
              'browseEndpoint': {'browseId': 'MPREb_First'},
            },
          },
          {'text': ' • 4:00'},
        ];
    final transport = YoutubeHttpClient(
      MockClient(
        (request) async => http.Response(
          jsonEncode({
            'musicShelfRenderer': {
              'contents': [row],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        ),
      ),
    );
    addTearDown(transport.close);
    final page = await MusicClient(transport)
        .searchDiscoverySongsPage('Malayalam');
    expect(page.albums['01010101010']?.id, 'MPREb_First');
    expect(page.artists['01010101010']?.single.id, 'UC0000000000000000000000');
  });

  test('exact seen sets survive reopening the local Hive box', () async {
    final directory = await Directory.systemTemp.createTemp('lokify-seen-test');
    Hive.init(directory.path);
    addTearDown(() async {
      await Hive.close();
      await directory.delete(recursive: true);
    });
    await Hive.openBox('userNoBackup');
    await HomeSeenLedger.open().record(
      newSongs: ['03030303030'],
      newAlbums: ['MPREb_Persisted'],
      newArtists: ['UC0000000000000000000000'],
    );
    await Hive.close();
    await Hive.openBox('userNoBackup');
    final restored = HomeSeenLedger.open();
    expect(restored.songs, {'03030303030'});
    expect(restored.albums, {'MPREb_Persisted'});
    expect(restored.artists, {'UC0000000000000000000000'});
  });

  test(
    'catalog grows across continuations and queries; filters and deduplicates',
    () async {
      final first = songFixture('11111111111', 'First Malayalam');
      final second = songFixture(
        '22222222222',
        'Second',
        album: 'Malayalam credits',
      );
      final third = songFixture('33333333333', 'Third Malayalam');
      final calls = <(String, String?)>[];
      final catalog = HomeSongCatalog(
        isOffline: () => false,
        loadPage: (query, token) async {
          calls.add((query, token));
          if (calls.length == 1)
            return DiscoverySongsPage([
              first,
              first,
              songFixture('99999999999', 'Unrelated'),
              songFixture('88888888888', 'Malayalam live', live: true),
              songFixture('77777777777', 'Malayalam track Tamil version'),
            ], continuation: 'page-2');
          if (calls.length == 2) return DiscoverySongsPage([first, second]);
          return DiscoverySongsPage([third], continuation: 'following-query');
        },
      )..reset(0);
      addTearDown(catalog.dispose);
      final seedCount = catalog.length;
      await catalog.loadNext();
      await catalog.loadNext();
      await catalog.loadNext();
      expect(catalog.length, seedCount + 3);
      expect(catalog.songAt(seedCount)['id'], '11111111111');
      expect(catalog.songAt(seedCount + 2)['ytid'], '33333333333');
      expect(calls[0].$1, calls[1].$1);
      expect(calls[1].$2, 'page-2');
      expect(calls[2].$1, isNot(calls[1].$1));
      expect(catalog.retryRequired, false);
    },
  );

  test(
    'rapid requests coalesce; refresh discards in-flight old results',
    () async {
      final gates = <Completer<DiscoverySongsPage>>[];
      final catalog = HomeSongCatalog(
        isOffline: () => false,
        loadPage: (_, _) {
          final gate = Completer<DiscoverySongsPage>();
          gates.add(gate);
          return gate.future;
        },
      )..reset(0);
      addTearDown(catalog.dispose);
      final old = catalog.loadNext();
      await catalog.loadNext();
      expect(gates.length, 1);
      catalog.reset(1);
      final current = catalog.loadNext();
      gates.first.complete(
        DiscoverySongsPage([songFixture('11111111111', 'Old Malayalam')]),
      );
      await old;
      expect(catalog.loading, true);
      gates.last.complete(
        DiscoverySongsPage([songFixture('22222222222', 'New Malayalam')]),
      );
      await current;
      expect(catalog.songs.any((s) => s['ytid'] == '11111111111'), false);
      expect(catalog.songs.any((s) => s['ytid'] == '22222222222'), true);
    },
  );

  test('failed connection can restart without clearing the songs', () async {
    var failed = true;
    final catalog = HomeSongCatalog(
      isOffline: () => false,
      loadPage: (_, _) async {
        if (failed) throw StateError('temporary');
        return DiscoverySongsPage([
          songFixture('44444444444', 'Recovered Malayalam'),
        ]);
      },
    )..reset(0);
    addTearDown(catalog.dispose);
    final original = catalog.length;
    await catalog.loadNext();
    expect(catalog.retryRequired, true);
    expect(catalog.length, original);
    failed = false;
    await catalog.loadNext(retry: true);
    expect(catalog.retryRequired, false);
    expect(catalog.length, original + 1);
  });
  test('fresh editions reject persistent song, album and artist ids', () async {
    final downloads = <Map<String, List<String>>>[];
    final ledger = HomeSeenLedger(write: (value) async => downloads.add(value));
    final trackA = songFixture('11111111111', 'Malayalam first');
    final trackB = songFixture('22222222222', 'Malayalam second');
    final trackC = songFixture('33333333333', 'Malayalam third');
    const albumA = MusicAlbum('MPREb_A', 'A');
    const albumB = MusicAlbum('MPREb_B', 'B');
    const artistA = MusicArtist(id: 'UC_A', name: 'Same display name');
    const artistB = MusicArtist(id: 'UC_B', name: 'Same display name');
    var edition = 0;
    final catalog = HomeSongCatalog(
      ledger: ledger,
      isOffline: () => false,
      loadPage: (_, _) async => edition == 0
          ? DiscoverySongsPage(
              [trackA],
              albums: {'11111111111': albumA},
              artists: {
                '11111111111': [artistA],
              },
            )
          : DiscoverySongsPage(
              [trackA, trackB, trackC],
              albums: {'22222222222': albumA, '33333333333': albumB},
              artists: {
                '22222222222': [artistA],
                '33333333333': [artistB],
              },
            ),
    )..reset(0);
    addTearDown(catalog.dispose);
    expect(catalog.length, 0, reason: 'No static fallback');
    await catalog.loadNext(initial: true);
    await catalog.publishShelves();
    expect(downloads.last['songs'], ['11111111111']);
    expect(downloads.last['albums'], ['MPREb_A']);
    expect(downloads.last['artists'], ['UC_A']);
    edition = 1;
    catalog.reset(edition);
    await catalog.loadNext(initial: true);
    expect(catalog.songs.map((song) => song['ytid']), [
      '22222222222',
      '33333333333',
    ]);
    expect(catalog.albums.single.id, 'MPREb_B');
    expect(catalog.artists.single.$1.id, 'UC_B');
    await catalog.publishShelves();
    edition = 2;
    catalog.reset(edition);
    await catalog.loadNext(initial: true);
    expect(
      catalog.songs,
      isEmpty,
      reason: 'Exhaustion never shuffles old picks',
    );
    expect(catalog.albums, isEmpty);
    expect(catalog.artists, isEmpty);
  });

  test('one bad Home query does not prevent fresh other queries', () async {
    final calls = <String>[];
    final catalog = HomeSongCatalog(
      ledger: HomeSeenLedger(songs: ['11111111111']),
      isOffline: () => false,
      loadPage: (query, _) async {
        calls.add(query);
        if (calls.length == 1) throw StateError('unavailable');
        return DiscoverySongsPage([
          songFixture('11111111111', 'Malayalam excluded'),
          songFixture('22222222222', 'Malayalam fresh'),
        ]);
      },
    )..reset(0, preferredQueries: ['Malayalam preference']);
    addTearDown(catalog.dispose);
    await catalog.loadNext(initial: true);
    expect(calls.toSet().length, greaterThan(1));
    expect(catalog.songs.single['ytid'], '22222222222');
    expect(catalog.retryRequired, isFalse);
  });

  test(
    'refresh advances real continuation instead of replaying its first page',
    () async {
      final calls = <(String, String?)>[];
      final catalog = HomeSongCatalog(
        ledger: HomeSeenLedger(),
        isOffline: () => false,
        loadPage: (query, cursor) async {
          calls.add((query, cursor));
          return cursor == null
              ? DiscoverySongsPage([
                  songFixture('11111111111', 'Malayalam first'),
                ], continuation: 'page-two')
              : DiscoverySongsPage([
                  songFixture('22222222222', 'Malayalam second'),
                ]);
        },
      )..reset(0, preferredQueries: ['Malayalam preference']);
      addTearDown(catalog.dispose);
      await catalog.loadNext(initial: true);
      await catalog.publishShelves();
      final before = calls.length;
      catalog.reset(1, preferredQueries: ['Malayalam preference']);
      await catalog.loadNext(initial: true);
      expect(calls[before], ('Malayalam preference', 'page-two'));
      expect(catalog.songs.single['ytid'], '22222222222');
    },
  );
  test(
    'a stale continuation restarts its query without reusing a shown song',
    () async {
      final calls = <(String, String?)>[];
      final first = songFixture('11111111111', 'First Malayalam film song');
      final second = songFixture('22222222222', 'Next Malayalam film song');
      final catalog = HomeSongCatalog(
        ledger: HomeSeenLedger(),
        isOffline: () => false,
        loadPage: (query, cursor) async {
          calls.add((query, cursor));
          if (calls.length == 1) {
            return DiscoverySongsPage([first], continuation: 'stale');
          }
          if (cursor == 'stale') throw StateError('expired pagination token');
          return DiscoverySongsPage([first, second]);
        },
      )..reset(0);
      addTearDown(catalog.dispose);
      await catalog.loadNext();
      await catalog.loadNext();
      expect(calls[1], (calls[0].$1, 'stale'));
      expect(calls[2], (calls[0].$1, null));
      expect(catalog.songs.map((song) => song['ytid']), [
        '11111111111',
        '22222222222',
      ]);
      expect(catalog.retryRequired, isFalse);
    },
  );
  test(
    'All Songs keeps paging after pages yield only one new track each',
    () async {
      final cursors = <String?>[];
      final seen = songFixture('99999999999', 'Previously played Malayalam');
      final catalog = HomeSongCatalog(
        ledger: HomeSeenLedger(songs: [seen.id.value]),
        isOffline: () => false,
        loadPage: (_, cursor) async {
          cursors.add(cursor);
          final n = cursors.length;
          return DiscoverySongsPage([
            seen,
            songFixture(
              n.toString().padLeft(11, '0'),
              'New Malayalam track $n',
            ),
          ], continuation: n == 18 ? null : 'page-${n + 1}');
        },
      )..reset(0);
      addTearDown(catalog.dispose);
      await catalog.loadNext();
      expect(catalog.length, 10);
      expect(cursors[1], 'page-2');
      expect(catalog.hasMore, isTrue);
      await catalog.loadNext();
      expect(catalog.length, greaterThanOrEqualTo(18));
      expect(
        catalog.songs.map((s) => s['ytid']).toSet().length,
        catalog.length,
      );
      expect(catalog.retryRequired, isFalse);
    },
  );

  test(
    'All Songs publishes rows before the next provider page finishes',
    () async {
      final first = DiscoverySongsPage([
        songFixture('11111111111', 'First Malayalam'),
      ], continuation: 'second');
      final second = Completer<DiscoverySongsPage>();
      final catalog = HomeSongCatalog(
        ledger: HomeSeenLedger(),
        isOffline: () => false,
        loadPage: (_, cursor) =>
            cursor == 'second' ? second.future : Future.value(first),
      )..reset(0);
      addTearDown(catalog.dispose);
      final visibleDuringLoad = Completer<void>();
      catalog.addListener(() {
        if (catalog.loading &&
            catalog.length == 1 &&
            !visibleDuringLoad.isCompleted) {
          visibleDuringLoad.complete();
        }
      });
      final pending = catalog.loadNext();
      await visibleDuringLoad.future.timeout(const Duration(seconds: 1));
      expect(catalog.songAt(0)['title'], 'First Malayalam');
      second.complete(
        DiscoverySongsPage([songFixture('22222222222', 'Second Malayalam')]),
      );
      await pending;
      expect(catalog.length, 2);
    },
  );
  test(
    'a later completed search appears while the first is still pending',
    () async {
      final slow = Completer<DiscoverySongsPage>();
      final fast = Completer<DiscoverySongsPage>();
      final catalog = HomeSongCatalog(
        ledger: HomeSeenLedger(),
        isOffline: () => false,
        loadPage: (query, _) {
          if (query == 'മലയാളം സിനിമ ഗാനങ്ങൾ') return slow.future;
          if (query == 'Malayalam original songs Malayalam movie hits') {
            return fast.future;
          }
          return Future.value(const DiscoverySongsPage([]));
        },
      )..reset(0);
      addTearDown(catalog.dispose);
      final visible = Completer<void>();
      catalog.addListener(() {
        if (catalog.loading && catalog.length == 1 && !visible.isCompleted) {
          visible.complete();
        }
      });
      final batch = catalog.loadNext(initial: true);
      fast.complete(
        DiscoverySongsPage([songFixture('22222222222', 'Quick Malayalam')]),
      );
      try {
        await visible.future.timeout(const Duration(milliseconds: 300));
        expect(slow.isCompleted, isFalse);
        expect(catalog.songAt(0)['title'], 'Quick Malayalam');
      } finally {
        slow.complete(
          DiscoverySongsPage([songFixture('11111111111', 'Slow Malayalam')]),
        );
        await batch;
      }
      expect(catalog.songs.map((s) => s['title']), [
        'Quick Malayalam',
        'Slow Malayalam',
      ]);
    },
  );
}
