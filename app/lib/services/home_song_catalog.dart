import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:musify/services/artist_service.dart' show ytMusicClient;
import 'package:musify/services/auto_offline_monitor.dart';
import 'package:musify/services/echo_discovery.dart';
import 'package:musify/services/home_discovery_policy.dart';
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
  }) : _loadPage = loadPage ?? _fetchPage,
       _loadTrending = loadTrending ?? _fetchTrending,
       _loadBrowse = loadBrowse ?? (loadPage == null ? _fetchBrowse : null),
       _isOffline = isOffline ?? (() => offlineMode.value);

  static const _browseQuery = '#echo-browse';
  final CatalogPageLoader _loadPage;
  final Future<DiscoverySongsPage> Function()? _loadBrowse;
  var _primed = <(String, String?), Future<DiscoverySongsPage?>>{};
  final Future<DiscoverySongsPage> Function() _loadTrending;
  final HomeSeenLedger? ledger;
  final int? songLimit;
  bool get _atSongLimit => songLimit != null && _songs.length >= songLimit!;
  bool get noRepeat => ledger != null;
  final _albums = <String, MusicAlbum>{};
  final _artists = <String, (MusicArtist, Map)>{};
  List<MusicAlbum> get albums =>
      _albums.values.take(12).toList(growable: false);
  List<(MusicArtist, Map)> get artists =>
      _artists.values.take(9).toList(growable: false);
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

  static Future<DiscoverySongsPage> _fetchPage(
    String query,
    String? cursor,
  ) async {
    final page = await ytMusicClient.music.searchDiscoverySongsPage(
      query,
      continuation: cursor,
    );
    recordFridayMusicReachability();
    return page;
  }

  static Future<DiscoverySongsPage> _fetchBrowse() async {
    final page = await ytMusicClient.music.getHomeBrowseSongsPage();
    recordFridayMusicReachability();
    return page;
  }

  static Future<DiscoverySongsPage> _fetchTrending() async {
    final page = await ytMusicClient.music.getTrendingDiscoveryPage();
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
      (_hasQuery || _deferredQueries.isNotEmpty || _failedQueries.isNotEmpty) &&
      !_isOffline();

  void reset(
    int edition, {
    HomeCategory category = HomeCategory.malayalam,
    List<String> preferredQueries = const [],
  }) {
    _category = category;
    final seeds = category == HomeCategory.malayalam
        ? _seedQueries
        : category.queries;
    if (seeds.isEmpty) {
      _queries = noRepeat && category == HomeCategory.trending
          ? ['#trending']
          : const [];
    } else {
      final at = edition % seeds.length;
      final targets = <String>{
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
    _artists.clear();
    loading = false;
    retryRequired = false;
    if (!noRepeat && !_isOffline()) {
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
    for (final album in feed.releases) {
      _albums[album.id] = album;
    }
    for (final entry in feed.artists) {
      _artists[entry.$1.id] = entry;
    }
  }

  int _append(Iterable<Map> songs) {
    final before = _songs.length;
    for (final song in songs) {
      if (_atSongLimit) break;
      final id = song['ytid'];
      if (id is String &&
          id.isNotEmpty &&
          !(ledger?.songs.contains(id) ?? false) &&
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
    _songs
      ..clear()
      ..addAll(ordered);
    notifyListeners();
  }

  Future<void> publishShelves() async {
    await ledger?.record(
      newSongs: _ids,
      newAlbums: albums.map((a) => a.id),
      newArtists: artists.map((a) => a.$1.id),
    );
  }

  Future<void> loadNext({bool retry = false, bool initial = false}) async {
    if (_disposed || loading || !hasMore || (retryRequired && !retry)) return;
    if (!_hasQuery) {
      if (_deferredQueries.isNotEmpty) {
        _queries = _deferredQueries.toList(growable: false);
        _deferredQueries.clear();
        // The resumed batch must page through each source rather than
        // deferring its continuation a second time.
        initial = false;
      } else {
        if (!retry) return;
        _queries = _failedQueries.toList(growable: false);
        _failedQueries.clear();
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
    final target = noRepeat ? (initial ? 16 : 12) : 1;
    final batchAge = Stopwatch()..start();
    const timeBudget = Duration(seconds: 15);
    final retriedFromFirstPage = <String>{};
    // The first queries are independent. Start them together so a slow or
    // sparse search cannot block all later rows in the initial viewport.
    final primed = _primed;
    if (initial && noRepeat && _category != HomeCategory.trending) {
      final queries = _queries.skip(_queryIndex);
      final first = [
        ...queries
            .where((q) => q != _browseQuery)
            .take(_loadBrowse == null ? 3 : 2),
        if (queries.contains(_browseQuery)) _browseQuery,
      ];
      for (final query in first) {
        final cursor = _nextByQuery[query];
        primed[(query, cursor)] = _primePage(query, cursor);
      }
    }
    try {
      for (var i = 0; i < budget && _hasQuery && !_atSongLimit; i++) {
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
          if (added == 0 && failures >= 2 && primed.isEmpty) break;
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
        for (final video in page.tracks) {
          if (_atSongLimit) break;
          final id = video.id.value;
          final album = page.albums[id];
          final creditedArtists = page.artists[id] ?? const <MusicArtist>[];
          final channels = creditedArtists.map((artist) => artist.name);
          final providerType = page.trackTypes[id];
          if (!acceptsHomeVideo(
            video,
            _category,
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
          final song = tagHomeSong(
            tagCatalogTaste(
              {
                ...malayalamSongLayout(video),
                if (album != null) 'movie': album.title,
                if (providerType != null) 'catalogType': providerType,
                if (creditedArtists.isNotEmpty)
                  'catalogChannels': channels.toList(growable: false),
                'catalogCredits': video.description,
              },
              evidence: video.description,
              query: query,
            ),
            _category,
          );
          if (_append([song]) == 0) continue;
          added++;
          if (album != null && !(ledger?.albums.contains(album.id) ?? false)) {
            _albums.putIfAbsent(album.id, () => album);
          }
          for (final artist in creditedArtists) {
            if (!(ledger?.artists.contains(artist.id) ?? false)) {
              _artists.putIfAbsent(artist.id, () => (artist, song));
            }
          }
        }
        if (added > beforePage && noRepeat) notifyListeners();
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
        if (added >= target) break;
      }
      if (noRepeat && !initial && added > 0) await publishShelves();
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

  Future<DiscoverySongsPage?> _primePage(String query, String? cursor) async {
    try {
      return await _requestPage(
        query,
        cursor,
      ).timeout(Duration(seconds: query == _browseQuery ? 10 : 12));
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
    super.dispose();
  }
}
