import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:musify/services/auto_offline_monitor.dart';
import 'package:musify/services/echo_discovery.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/friday_taste_pair.dart';
import 'package:musify/services/home_seen_ledger.dart';
import 'package:musify/services/recommendation_taste.dart' show tagCatalogTaste;
import 'package:musify/services/settings_manager.dart' show offlineMode;
import 'package:youtube_music_explode_dart/youtube_music_explode_dart.dart';

typedef CatalogPageLoader = Future<DiscoverySongsPage> Function(
  String query,
  String? cursor,
);

/// A single, deduplicated catalog behind both Home scroll axes.
/// Reset invalidates responses from the previous edition.
class HomeSongCatalog extends ChangeNotifier {
  HomeSongCatalog({
    CatalogPageLoader? loadPage,
    Future<DiscoverySongsPage> Function()? loadTrending,
    Future<DiscoverySongsPage> Function()? loadBrowse,
    bool Function()? isOffline,
    this.ledger,
    this.songLimit,
    this.reuseRecentShelves = false,
    this.recordPageHistory = true,
    this.recentSongs = const {},
    this.initialTimeBudget = const Duration(seconds: 15),
    this.initialBatchSize,
    this.prepareHomeShelves = false,
    this.pageBatchSize,
  }) : _customPage = loadPage,
       _customTrending = loadTrending,
       _customBrowse = loadBrowse,
       _isOffline = isOffline ?? (() => offlineMode.value);

  static const _browseQuery = '#echo-browse';
  final CatalogPageLoader? _customPage;
  final Future<DiscoverySongsPage> Function()? _customBrowse;
  final Future<DiscoverySongsPage> Function()? _customTrending;
  CatalogPageLoader get _loadPage => _customPage ?? _fetchPage;
  Future<DiscoverySongsPage> Function()? get _loadBrowse =>
      _customBrowse ?? (_customPage == null ? _fetchBrowse : null);
  Future<DiscoverySongsPage> Function() get _loadTrending =>
      _customTrending ?? _fetchTrending;
  YoutubeMusicExplode? _transport;
  MusicClient get _music => (_transport ??= YoutubeMusicExplode()).music;

  void _closeTransport() {
    _transport?.close();
    _transport = null;
  }

  var _primed = <(String, String?), Future<DiscoverySongsPage?>>{};
  final HomeSeenLedger? ledger;
  final int? songLimit;
  final bool reuseRecentShelves;
  final bool recordPageHistory;
  final Set<String> recentSongs;
  final Duration initialTimeBudget;
  final int? initialBatchSize;
  final bool prepareHomeShelves;
  bool get hasStartupShelves => _albums.isNotEmpty && _artists.isNotEmpty;
  final int? pageBatchSize;
  final _pending = <(Map, MusicAlbum?, List<MusicArtist>)>[];
  final _albumSong = <String, Map>{};
  Map<String, HomeCategory> _queryCategories = const {};
  List<HomeCategory> _mixCategories = const [];
  Map<String, FridayTastePair> _pairedQueries = const {};

  List<T> mixShelves<T>(
    Iterable<T> candidates,
    Map Function(T) songOf,
    int limit,
  ) => mixHomeCandidates(candidates, songOf, _mixCategories, limit);

  bool get _atSongLimit => songLimit != null && _songs.length >= songLimit!;
  bool get noRepeat => ledger != null;
  final _albums = <String, MusicAlbum>{};
  final _artists = <String, (MusicArtist, Map)>{};
  List<MusicAlbum> get albums => mixShelves(
    _albums.values,
    (album) => _albumSong[album.id] ?? const {},
    10,
  );
  List<(MusicArtist, Map)> get artists =>
      mixShelves(_artists.values, (artist) => artist.$2, 10);
  final bool Function() _isOffline;
  final _songs = <Map>[];
  final _ids = <String>{};
  final _seenCursors = <String>{};
  final _failedQueries = <String>{};
  final _deferredQueries = <String>{};
  final _nextByQuery = <String, String>{};
  var _queries = const <String>[];
  var _queryIndex = 0;
  var _generation = 0;
  var _category = HomeCategory.malayalam;
  String? _cursor;
  bool _disposed = false;
  bool loading = false;
  bool retryRequired = false;

  static const _seedQueries = [
    'മലയാളം സിനിമ ഗാനങ്ങൾ',
    'Malayalam original songs Malayalam movie hits',
    'Sushin Shyam Malayalam soundtrack songs',
    'Vineeth Sreenivasan Malayalam film songs',
    'Malayalam movie songs latest Malayalam',
    'trending Malayalam soundtrack songs',
    'മലയാളം പഴയ സിനിമ പാട്ടുകൾ',
    'Sithara Krishnakumar Malayalam songs Kerala',
    'Shaan Rahman Malayalam film soundtrack',
    'Malayalam film songs Aavesham Premalu Manjummel Boys',
    'Malayalam film songs Abraham Ozler Thudarum Aashaan',
    'Malayalam film songs Naran Devadoothan Thanmathra',
    'Malayalam indie songs Kerala',
    'Malayalam melody soundtrack Malayalam',
    'Malayalam dance and folk songs Malayalam',
    'Malayalam 1990s movie songs',
    'Malayalam 2000s movie songs',
    'Malayalam 2010s movie songs',
    'Malayalam 2020s movie songs',
    'Malayalam film songs Sushin Shyam',
    'Malayalam film songs Vineeth Sreenivasan',
    'Malayalam film songs K S Harisankar',
    'Malayalam film songs Sithara Krishnakumar',
    'Malayalam film songs Shaan Rahman',
    'Malayalam film songs Vishnu Vijay',
    'Malayalam film songs K S Chithra',
    'Malayalam film songs K J Yesudas',
    'Malayalam film songs M G Sreekumar',
    'Malayalam film songs Sujatha',
    'Malayalam film songs Shreya Ghoshal',
    'Malayalam film songs evergreen Malayalam',
    'Malayalam songs film album Malayalam',
    'Malayalam acoustic folk Kerala',
  ];

  Future<DiscoverySongsPage> _fetchPage(String query, String? cursor) async {
    final page = await _music.searchDiscoverySongsPage(
      query,
      continuation: cursor,
      maxTracks: null,
      preserveProviderSongs: prepareHomeShelves,
    );
    recordFridayMusicReachability();
    return page;
  }

  Future<DiscoverySongsPage> _fetchBrowse() async {
    final page = await _music.getHomeBrowseSongsPage();
    recordFridayMusicReachability();
    return page;
  }

  Future<DiscoverySongsPage> _fetchTrending() async {
    final page = await _music.getTrendingDiscoveryPage();
    recordFridayMusicReachability();
    return page;
  }

  int get length => _songs.length;
  Map songAt(int index) => _songs[index];
  Iterable<Map> get songs sync* {
    yield* _songs;
  }

  bool get _hasQuery => _queryIndex < _queries.length;
  bool get hasMore =>
      !_atSongLimit &&
      (_pending.isNotEmpty ||
          _hasQuery ||
          _deferredQueries.isNotEmpty ||
          _failedQueries.isNotEmpty) &&
      !_isOffline();

  void reset(
    int edition, {
    HomeCategory category = HomeCategory.malayalam,
    List<String> preferredQueries = const [],
    Map<String, HomeCategory> mixQueries = const {},
    List<HomeCategory> mixCategories = const [],
    Map<String, FridayTastePair> pairedQueries = const {},
  }) {
    _closeTransport();
    _nextByQuery.removeWhere(
      (query, _) => pairedQueries.isNotEmpty
          ? !pairedQueries.containsKey(query)
          : _pairedQueries.containsKey(query),
    );
    _pairedQueries = pairedQueries;
    _category = category;
    _queryCategories = mixQueries;
    _mixCategories = mixCategories;
    final seeds = category == HomeCategory.malayalam
        ? _seedQueries
        : category.queries;
    if (pairedQueries.isNotEmpty) {
      _queries = <String>{
        ...pairedQueries.keys,
        // A sparse taste query must not starve the whole Home screen.
        // Fallbacks stay in the selected language, not an unrelated taste.
        if (prepareHomeShelves && category.isLanguage) ...seeds.take(5),
      }.toList(growable: false);
    } else if (seeds.isEmpty) {
      _queries = noRepeat && category == HomeCategory.trending
          ? ['#trending']
          : const [];
    } else {
      final at = edition % seeds.length;
      final targets = <String>{
        ...mixQueries.keys,
        ...preferredQueries.take(1),
        seeds[at],
        if (noRepeat && _loadBrowse != null && category.isLanguage)
          _browseQuery,
        ...preferredQueries.skip(1),
        ...seeds.skip(at),
        ...seeds.take(at),
        if (noRepeat) ..._explorationQueries(category, edition),
      };
      _queries = targets.toList(growable: false);
    }
    _generation++;
    _primed = {};
    _queryIndex = 0;
    _cursor = null;
    _seenCursors.clear();
    _failedQueries.clear();
    _deferredQueries.clear();
    _songs.clear();
    _ids.clear();
    _albums.clear();
    _albumSong.clear();
    _pending.clear();
    _artists.clear();
    loading = false;
    retryRequired = false;
    if (pairedQueries.isEmpty && !noRepeat && !_isOffline()) {
      _append(
        rotateVisibleMalayalam(
          editorialHomeSongs(category),
          offset: edition * 3,
          limit: 30,
        ),
      );
    }
    notifyListeners();
  }

  /// Seed rows already chosen for this session, even if the seen ledger
  /// contains them. Future pages still deduplicate against these rows.
  void seedStartup(EchoDiscoveryFeed feed) {
    for (final song in feed.songs) {
      if (_atSongLimit) break;
      final id = song['ytid'];
      if (id is String && id.isNotEmpty && _ids.add(id)) _songs.add(song);
    }
    seedShelves(feed);
  }

  void seedShelves(EchoDiscoveryFeed feed, {bool fillOnly = false}) {
    if (!fillOnly || _albums.isEmpty) {
      for (final album in feed.releases) {
        if (album.id.trim().isNotEmpty && album.title.trim().isNotEmpty) {
          _albums[album.id] = album;
        }
      }
    }
    if (!fillOnly || _artists.isEmpty) {
      for (final entry in feed.artists) {
        if (entry.$1.id.trim().isNotEmpty && entry.$1.name.trim().isNotEmpty) {
          _artists[entry.$1.id] = entry;
        }
      }
    }
  }

  int _append(Iterable<Map> songs) {
    final before = _songs.length;
    for (final song in songs) {
      if (_atSongLimit) break;
      final id = song['ytid'];
      if (id is String &&
          id.isNotEmpty &&
          !(recordPageHistory && (ledger?.songs.contains(id) ?? false)) &&
          _ids.add(id)) {
        _songs.add(song);
      }
    }
    return _songs.length - before;
  }

  void appendDiscovery(Iterable<Map> songs) {
    if (!_disposed && !_isOffline() && _append(songs) > 0) notifyListeners();
  }

  void replaceDiscovery(Iterable<Map> songs) {
    if (_disposed || _isOffline()) return;
    _songs.clear();
    _ids.clear();
    _append(songs);
    notifyListeners();
  }

  static Iterable<String> _explorationQueries(
    HomeCategory category,
    int edition,
  ) sync* {
    final label = category.label.replaceAll(' / ', ' ');
    final year = DateTime.now().year;
    // Different real music queries, not a random salt on the same static search.
    for (var i = 0; i < 8; i++) {
      yield '$label songs soundtrack ${year - ((edition * 3 + i) % 45)}';
    }
    yield* [
      '$label acoustic live studio songs',
      '$label independent album songs',
      '$label hidden gems official audio',
      '$label recent releases official audio',
      '$label classic soundtrack artist tracks',
    ];
  }

  void rankInitialSongs(HomeTaste taste) {
    final ordered = rankFreshHomeSongs(
      _songs,
      taste,
      useTaste: _category != HomeCategory.trending,
    );
    final mixed = mixShelves(ordered, (song) => song, ordered.length);
    _songs
      ..clear()
      ..addAll(mixed);
    notifyListeners();
  }

  Future<void> publishShelves() async {
    await ledger?.record(
      newSongs: recordPageHistory ? _ids : _ids.take(50),
      newAlbums: albums.map((a) => a.id),
      newArtists: artists.map((a) => a.$1.id),
    );
  }

  Future<void> loadNext({bool retry = false, bool initial = false}) async {
    final avoidRecent = initial && recentSongs.isNotEmpty;
    final needsShelves = initial && prepareHomeShelves;
    bool missingShelves() => needsShelves && !hasStartupShelves;
    if (_disposed || loading || !hasMore || (retryRequired && !retry)) return;
    if (!_hasQuery) {
      if (_deferredQueries.isNotEmpty) {
        _queries = _deferredQueries.toList(growable: false);
        _deferredQueries.clear();
        // The resumed batch must page through each source rather than
        // deferring its continuation a second time.
        initial = false;
      } else if (retry) {
        _queries = _failedQueries.toList(growable: false);
        _failedQueries.clear();
      } else if (_pending.isEmpty) {
        return;
      } else {
        _queries = const [];
      }
      _queryIndex = 0;
      _cursor = null;
      _seenCursors.clear();
    }
    final generation = _generation;
    loading = true;
    retryRequired = false;
    notifyListeners();
    var added = 0;
    var failures = 0;
    // A single accepted song is not a full page. Most provider rows are
    // discarded by the language and music-only filters, so keep looking.
    final budget = noRepeat ? (initial ? 9 : 10) : (initial ? 4 : 3);
    final target = noRepeat
        ? (initial ? initialBatchSize ?? 16 : pageBatchSize ?? 12)
        : 1;
    final bounded = initial ? initialBatchSize != null : pageBatchSize != null;
    final mixedInitial = initial && bounded && _mixCategories.isNotEmpty;
    final quota = [(target * .60).round(), (target * .25).round()];
    quota.add(target - quota[0] - quota[1]);
    final used = [0, 0, 0];
    int drain({bool fill = false, bool reuse = false}) {
      var count = 0;
      final remaining = <(Map, MusicAlbum?, List<MusicArtist>)>[];
      for (final row in _pending) {
        final (song, album, artists) = row;
        final source = song['homeSourceCategory'];
        final preference = _mixCategories.indexWhere((c) => c.name == source);
        final group = preference < 0
            ? 2
            : preference == 0
            ? 0
            : 1;
        if (_atSongLimit) break;
        if ((bounded && added + count >= target) ||
            (mixedInitial && !fill && used[group] >= quota[group])) {
          remaining.add(row);
          continue;
        }
        if (avoidRecent && !reuse && recentSongs.contains(song['ytid'])) {
          remaining.add(row);
          continue;
        }
        if (_append([song]) == 0) continue;
        count++;
        used[group]++;
        _addShelves(song, album, artists);
      }
      _pending
        ..clear()
        ..addAll(_atSongLimit ? const [] : remaining);
      return count;
    }

    added += drain();
    if (added > 0) notifyListeners();
    final batchAge = Stopwatch()..start();
    final timeBudget = initial
        ? initialTimeBudget
        : const Duration(seconds: 15);
    final retriedFromFirstPage = <String>{};
    // The first queries are independent. Start them together so a slow or
    // sparse search cannot block all later rows in the initial viewport.
    final primed = _primed;
    if (initial &&
        added < target &&
        noRepeat &&
        _category != HomeCategory.trending) {
      final queries = _queries.skip(_queryIndex);
      final first = [
        ...queries
            .where((q) => q != _browseQuery)
            .take(
              _queryCategories.isNotEmpty || _pairedQueries.isNotEmpty
                  ? 4
                  : _loadBrowse == null
                  ? 3
                  : 2,
            ),
        if (_queryCategories.isEmpty && queries.contains(_browseQuery))
          _browseQuery,
      ];
      for (final query in first) {
        final cursor = _nextByQuery[query];
        primed[(query, cursor)] = _primePage(query, cursor, timeBudget);
      }
    }
    try {
      for (
        var i = 0;
        i < budget &&
            _hasQuery &&
            !_atSongLimit &&
            (added < target || missingShelves());
        i++
      ) {
        final remaining = timeBudget - batchAge.elapsed;
        if (i != 0 && remaining <= const Duration(milliseconds: 350)) break;
        final timeout = noRepeat && remaining < const Duration(seconds: 8)
            ? remaining
            : const Duration(seconds: 8);
        var query = _queries[_queryIndex];
        var cursor = _cursor ?? (noRepeat ? _nextByQuery[query] : null);
        DiscoverySongsPage page;
        try {
          if (primed.isNotEmpty) {
            // Publish whichever independent search returns first. Awaiting
            // the first *submitted* request hid successful results behind
            // its timeout when that first source was slow.
            final (key, result) = await Future.any(
              primed.entries.map(
                (entry) async => (entry.key, await entry.value),
              ),
            );
            if (_disposed || generation != _generation || _isOffline()) return;
            primed.remove(key);
            final (readyQuery, readyCursor) = key;
            final at = _queries.indexOf(readyQuery, _queryIndex);
            if (at < _queryIndex) continue;
            if (at != _queryIndex) {
              _queries = _queries.toList()
                ..removeAt(at)
                ..insert(_queryIndex, readyQuery);
            }
            query = readyQuery;
            cursor = readyCursor;
            if (result == null) throw StateError('Catalog page unavailable');
            page = result;
          } else {
            page =
                await (query == '#trending'
                        ? _loadTrending()
                        : _requestPage(query, cursor))
                    .timeout(timeout);
          }
        } on Object {
          if (_disposed || generation != _generation) return;
          if (query == _browseQuery) {
            _advance();
            continue;
          }
          failures++;
          if (!noRepeat) break;
          _nextByQuery.remove(query);
          _cursor = null;
          _seenCursors.clear();
          if (cursor != null && retriedFromFirstPage.add(query)) continue;
          _failedQueries.add(query);
          _advance();
          if (added == 0 && failures >= 2 && primed.isEmpty && !needsShelves)
            break;
          continue;
        }
        if (_disposed || generation != _generation || _isOffline()) return;
        final next = page.continuation;
        if (next != null &&
            next.isNotEmpty &&
            next != cursor &&
            _seenCursors.add(next)) {
          _cursor = next;
          if (noRepeat) _nextByQuery[query] = next;
          // Visit a fresh query on the initial pass, but retain the real
          // continuation for later pagination and subsequent refreshes.
          if (initial && noRepeat && query != '#trending') {
            _deferredQueries.add(query);
            _advance();
          }
        } else {
          _nextByQuery.remove(query);
          _advance();
        }
        final beforePage = added;
        final pair = _pairedQueries[query];
        final sourceCategory =
            pair?.primaryLanguage ?? _queryCategories[query] ?? _category;
        for (final video in page.tracks) {
          if (_atSongLimit) break;
          final id = video.id.value;
          final album = page.albums[id];
          final creditedArtists = page.artists[id] ?? const <MusicArtist>[];
          final channels = creditedArtists.map((artist) => artist.name);
          final providerType = page.trackTypes[id];
          if (!acceptsHomeVideo(
            video,
            pair == null ? sourceCategory : HomeCategory.trending,
            album: album?.title,
            channels: channels,
            providerType: providerType,
            musicMetadata: [
              if (album != null) album.title,
              ...channels,
            ].join(' '),
          )) {
            continue;
          }
          final rawSong = tagCatalogTaste(
            {
              ...malayalamSongLayout(video),
              if (album != null) 'movie': album.title,
              if (providerType != null) 'catalogType': providerType,
              if (creditedArtists.isNotEmpty)
                'catalogChannels': channels.toList(growable: false),
              'catalogCredits': video.description,
              'catalogTitle': video.title,
            },
            evidence: video.description,
            query: query,
          );
          if (pair != null &&
              (rawSong['fridayTrackLanguage'] == null ||
                  !fridayTrackMatchesPair(rawSong, pair)))
            continue;
          final song = tagHomeSong(rawSong, sourceCategory);
          final row = {...song, 'homeSourceCategory': sourceCategory.name};
          // The shelves must not depend on whether a track fits this song
          // batch (or whether it was already shown in a previous edition).
          if (prepareHomeShelves) _addShelves(row, album, creditedArtists);
          _pending.add((row, album, creditedArtists));
        }
        added += drain();
        if ((added > beforePage || prepareHomeShelves) && noRepeat)
          notifyListeners();
        // Let a batch cross the last search into saved continuation pages
        // without requiring a fresh swipe to cross that boundary.
        if (!_hasQuery && _deferredQueries.isNotEmpty && added < target) {
          _queries = _deferredQueries.toList(growable: false);
          _deferredQueries.clear();
          _queryIndex = 0;
          _cursor = null;
          _seenCursors.clear();
          initial = false;
        }
        if (added >= target && !missingShelves()) break;
      }
      if (mixedInitial &&
          added < target &&
          !_disposed &&
          generation == _generation &&
          !_isOffline()) {
        added += drain(fill: true);
      }
      // Reuse recently shown tracks only if the provider has no fresh track
      // at all. They remain available in All songs after the first page.
      if (avoidRecent &&
          added == 0 &&
          !_disposed &&
          generation == _generation &&
          !_isOffline() &&
          _pending.isNotEmpty) {
        added += drain(fill: true, reuse: true);
      }
      if (noRepeat && recordPageHistory && !initial && added > 0) {
        await publishShelves();
      }
      if (generation == _generation) {
        retryRequired = !noRepeat
            ? failures > 0 && added == 0
            : (added == 0 && failures >= 2) ||
                  (!_hasQuery &&
                      _deferredQueries.isEmpty &&
                      _failedQueries.isNotEmpty);
      }
    } finally {
      if (!_disposed && generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  void _addShelves(Map song, MusicAlbum? album, List<MusicArtist> artists) {
    if (album != null &&
        album.id.trim().isNotEmpty &&
        album.title.trim().isNotEmpty &&
        (reuseRecentShelves || !(ledger?.albums.contains(album.id) ?? false))) {
      _albums.putIfAbsent(album.id, () => album);
      _albumSong.putIfAbsent(album.id, () => song);
    }
    for (final artist in artists) {
      if (artist.id.trim().isEmpty ||
          artist.name.trim().isEmpty ||
          (!reuseRecentShelves &&
              (ledger?.artists.contains(artist.id) ?? false)))
        continue;
      _artists.putIfAbsent(artist.id, () => (artist, song));
    }
  }

  Future<DiscoverySongsPage?> _primePage(
    String query,
    String? cursor,
    Duration budget,
  ) async {
    try {
      return await _requestPage(query, cursor).timeout(
        budget < const Duration(seconds: 10)
            ? budget
            : Duration(seconds: query == _browseQuery ? 10 : 12),
      );
    } on Object {
      return null;
    }
  }

  Future<DiscoverySongsPage> _requestPage(String query, String? cursor) =>
      query == _browseQuery ? _loadBrowse!() : _loadPage(query, cursor);

  void _advance() {
    _queryIndex++;
    _cursor = null;
    _seenCursors.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    _closeTransport();
    _primed.clear();
    _pending.clear();
    super.dispose();
  }
}
