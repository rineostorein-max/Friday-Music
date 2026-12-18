import 'package:musify/services/artist_service.dart' show ytMusicClient;
import 'package:musify/services/auto_offline_monitor.dart';
import 'package:musify/services/friday_taste_pair.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/music_search_policy.dart';
import 'package:musify/services/personalized_song_ranking.dart';
import 'package:musify/services/recommendation_taste.dart' show tagCatalogTaste;
import 'package:musify/services/settings_manager.dart' show offlineMode;
import 'package:musify/utilities/formatter.dart';
import 'package:youtube_music_explode_dart/youtube_music_explode_dart.dart'
    show MusicClient;

class MusicSearchPage {
  const MusicSearchPage(this.songs, {this.cursor});

  final List<Map> songs;
  final String? cursor;
}

typedef MusicSearchPageLoader = Future<MusicSearchPage> Function(
  String query,
  String? cursor,
);

Future<MusicSearchPage> fetchProviderRankedSearchPage(
  String query,
  String? cursor, {
  MusicClient? client,
}) => fetchMusicSearchPage(
  query,
  cursor,
  client: client,
  preserveProviderOrder: true,
);

Future<MusicSearchPage> fetchMusicSearchPage(
  String query,
  String? cursor, {
  MusicClient? client,
  bool preserveProviderOrder = false,
}) async {
  if (query.isEmpty ||
      (!preserveProviderOrder && isBlockedVocalSearch(query))) {
    return const MusicSearchPage([]);
  }
  if (offlineMode.value) throw StateError('Music search is offline');
  final page = await (client ?? ytMusicClient.music)
      .searchDiscoverySongsPage(
        query,
        continuation: cursor,
        maxTracks: null,
        preserveProviderSongs: preserveProviderOrder,
      )
      .timeout(const Duration(seconds: 11));
  recordFridayMusicReachability();
  final songs = <Map<String, dynamic>>[];
  for (final track in page.tracks) {
    final id = track.id.value;
    final album = page.albums[id]?.title;
    final channels =
        page.artists[id]
            ?.map((artist) => artist.name)
            .toList(growable: false) ??
        const <String>[];
    final providerType = page.trackTypes[id];
    if (preserveProviderOrder) {
      songs.add({
        ...returnSongLayout(0, track),
        'title': track.title,
        'artist': track.author,
        if (album != null) 'movie': album,
      });
      continue;
    }
    if (!youtubeMusicId.hasMatch(id) ||
        !isMusicSearchCandidate(
          title: track.title,
          author: track.author,
          isLive: track.isLive,
          musicCatalog: true,
          duration: track.duration,
          album: album,
          channels: channels,
          credits: track.description,
          providerType: providerType,
        )) {
      continue;
    }
    final formattedTitle = formatSongTitle(track.title);
    songs.add(
      tagCatalogTaste({
        ...returnSongLayout(0, track),
        'artist': track.author,
        'title': formattedTitle.isEmpty ? track.title : formattedTitle,
        'catalogTitle': track.title,
        'catalogCredits': track.description,
        if (channels.isNotEmpty) 'catalogChannels': channels,
        if (providerType != null) 'catalogType': providerType,
        if (album != null) 'movie': album,
        'searchEvidence': '${track.title} ${track.author} ${track.description}',
      }, evidence: track.description),
    );
  }
  if (preserveProviderOrder) {
    return MusicSearchPage(songs, cursor: page.continuation);
  }
  // Keep the provider's relative order within each priority tier.
  final order = songs.indexed.toList()
    ..sort((a, b) {
      final official = musicOfficialPriority(b.$2)
          .compareTo(musicOfficialPriority(a.$2));
      return official == 0 ? a.$1.compareTo(b.$1) : official;
    });
  return MusicSearchPage(
    order.map((entry) => entry.$2).toList(growable: false),
    cursor: page.continuation,
  );
}

final _tokenPattern = RegExp(r'[\p{L}\p{M}\p{N}]+', unicode: true);
final _trend = RegExp(
  r'\b(?:trending|trend|viral|chart|charts)\b|ട്രെൻഡിങ്|ട്രെൻഡിംഗ്|വൈറൽ',
);
final _mood = <String, RegExp>{
  'rap': RegExp(r'\b(?:rap|hip[ -]?hop)\b|റാപ്പ്'),
  'melody': RegExp(r'\b(?:melody|melodic|ballad)\b|മെലഡി'),
  'chill': RegExp(r'\b(?:chill|lo[ -]?fi)\b'),
  'dance': RegExp(r'\b(?:dance|party|kuthu)\b'),
  'sad': RegExp(r'\b(?:sad|heartbreak)\b'),
  'workout': RegExp(r'\b(?:gym|workout)\b'),
};
const _nonAnchorWords = {
  'song',
  'songs',
  'music',
  'audio',
  'video',
  'official',
  'new',
  'latest',
  'hits',
  'top',
  'best',
  'trend',
  'chart',
  'charts',
  'the',
  'and',
  'for',
  'malayalam',
  'tamil',
  'english',
  'hindi',
  'telugu',
  'kannada',
  'arabic',
  'rap',
  'hip',
  'hop',
  'trending',
  'viral',
  'remix',
  'melody',
  'dance',
  'party',
  'sad',
  'gym',
  'workout',
  'chill',
  'lofi',
  'melodic',
  'ballad',
  'heartbreak',
  'kuthu',
  'lo',
  'fi',
  'islamic',
  'mappila',
  'mappilapattu',
  'nasheed',
  'nasheeds',
  'മാപ്പിളപ്പാട്ട്',
  'മാപ്പിള',
  'ഇസ്ലാമിക്',
  'മെലഡി',
  'മലയാളം',
  'പാട്ട്',
  'പാട്ടുകൾ',
  'സോങ്',
  'സോങ്ങ്',
  'റാപ്പ്',
  'ട്രെൻഡിംഗ്',
  'ട്രെൻഡിങ്',
  'ട്രെൻഡിങ്ങ്',
  'വൈറൽ',
  'മലയാളത്തിലെ',
  'മലയാളത്തിൽ',
};

Iterable<String> _tokens(String text) =>
    _tokenPattern.allMatches(text.toLowerCase()).map((m) => m.group(0)!);

Set<String> _anchors(String text) =>
    _tokens(text)
        .where((token) => token.length > 1 && !_nonAnchorWords.contains(token))
        .toSet();

/// Append only refinements tied to the submitted search. In particular,
/// a language/genre discovery search never silently becomes a global search.
class _MusicSearchIntent {
  _MusicSearchIntent(this.original)
    : lower = original.toLowerCase(),
      languages = HomeCategory.values
          .where(
            (category) =>
                category.isLanguage &&
                (category == HomeCategory.malayalam
                    ? RegExp(r'\bmalayalam\b|മലയാള(?:ം|ത്തിലെ|ത്തിൽ)')
                          .hasMatch(original.toLowerCase())
                    : homeHasLanguage(category, original)),
          )
          .toList(growable: false),
      anchors = _anchors(original);

  final String original;
  final String lower;
  final List<HomeCategory> languages;
  final Set<String> anchors;

  late final FridayTastePair? pair = parseFridayTastePair(original);

  bool get trending => _trend.hasMatch(lower);
  late final List<String> moods = _mood.keys
      .where((key) => _mood[key]!.hasMatch(lower))
      .toList(growable: false);

  List<String> get queries {
    final language =
        pair?.primaryLanguage.label ??
        (languages.length == 1 ? languages.single.label : '');
    final broadIntent =
        anchors.isEmpty &&
        (language.isNotEmpty || moods.isNotEmpty || trending);
    final topic = [
      if (language.isNotEmpty) language,
      if (pair?.style == HomeCategory.islamic) 'Mappila Islamic',
      ...moods,
    ].join(' ');
    final candidates = <String>{
      original,
      '$original official audio',
      if (broadIntent && trending) ...[
        '$topic viral songs',
        '$topic popular songs this week',
        '$topic current chart hits',
      ],
      if (broadIntent && !trending && topic.isNotEmpty) ...[
        '$topic new songs',
        '$topic soundtrack songs',
        '$topic independent artists songs',
      ],
      if (!broadIntent) '$original song',
      if (!broadIntent) '$original soundtrack',
    };
    return candidates.map((q) => q.trim()).where((q) => q.isNotEmpty).toList();
  }

  bool accepts(Map song, {required bool refinement}) {
    final identity = [
      song['catalogTitle'] ?? song['title'],
      song['artist'],
      song['movie'],
    ].whereType<String>().join(' ');
    final evidence = [
      identity,
      song['searchEvidence'],
      song['catalogCredits'],
      song['genre'],
    ].whereType<String>().join(' ');
    final actual = fridayPairFromTrack(song);
    final explicitLanguage =
        pair?.primaryLanguage ??
        (languages.length == 1 ? languages.single : null);
    if (explicitLanguage != null) {
      final matches = actual == null
          ? homeHasLanguage(explicitLanguage, identity)
          : actual.primaryLanguage == explicitLanguage;
      final conflict =
          actual != null && actual.primaryLanguage != explicitLanguage ||
          HomeCategory.values.any(
            (category) =>
                category != explicitLanguage &&
                category.isLanguage &&
                homeHasLanguage(category, identity),
          );
      // A language-only/genre browse needs evidence even on page one. Allow
      // missing language only for a literal title/artist search, never a
      // confirmed mismatch or an alternate provider query.
      if (!matches && (anchors.isEmpty || refinement || conflict)) return false;
    }
    if (pair?.style == HomeCategory.islamic &&
        actual?.style != HomeCategory.islamic) {
      return false;
    }
    if (moods.isNotEmpty &&
        !moods.every((key) {
          if (key == 'rap') {
            return actual?.style == HomeCategory.hipHop ||
                _mood[key]!.hasMatch(evidence.toLowerCase()) ||
                homeSongMoods({'title': identity, 'genre': song['genre']})
                    .contains('hipHop');
          }
          return _mood[key]!.hasMatch(evidence.toLowerCase());
        })) {
      return false;
    }
    if (anchors.isEmpty) return true;
    // Keep named searches tied to their track, album or artist, not keyword
    // stuffing in a description. Prefixes support partially typed names.
    final words = _tokens(identity).toSet();
    return anchors.every(
      (anchor) =>
          words.contains(anchor) ||
          (anchor.length >= 3 && words.any((word) => word.startsWith(anchor))),
    );
  }
}

/// Each instance belongs to a submitted query. Only commit a valid provider
/// response, continue through duplicate-only pages, and guard repeated cursors.
class MusicSearchSession {
  MusicSearchSession(
    String query,
    this._load, {
    this.refinements = true,
    this.preserveProviderOrder = false,
    this.profile = const SearchTasteProfile(),
  }) : _intent = _MusicSearchIntent(query.trim()) {
    if (preserveProviderOrder) {
      _queries = _intent.original.isEmpty ? [] : [_intent.original];
      return;
    }
    final additions =
        _intent.anchors.isEmpty &&
            (_intent.languages.isEmpty ||
                _intent.languages.contains(profile.language))
        ? profile
              .expansions(_intent.original)
              .where((q) => !isBlockedVocalSearch(q))
        : const <String>[];
    _queries = query.trim().isEmpty || isBlockedVocalSearch(query)
        ? []
        : refinements
        ? {..._intent.queries, ...additions}.toList()
        : [_intent.original];
  }

  final _MusicSearchIntent _intent;
  final MusicSearchPageLoader _load;
  final bool refinements;
  final bool preserveProviderOrder;
  final SearchTasteProfile profile;
  late final List<String> _queries;
  final _ids = <String>{};
  final _cursors = <String>{};
  List<Map> _overflow = [];
  int _queryIndex = 0;
  String? _cursor;
  bool _loading = false;
  bool _closed = false;

  bool get hasMore =>
      !_closed && (_overflow.isNotEmpty || _queryIndex < _queries.length);

  void close() => _closed = true;

  /// Consume up to three consecutive provider pages per call. Never skip
  /// tracks when a provider page crosses the UI batch boundary.
  Future<List<Map>> loadNext({int targetSize = 1, int maxSize = 50}) async {
    if (!hasMore || _loading) return const [];
    _loading = true;
    final elapsed = Stopwatch()..start();
    final batch = _overflow;
    _overflow = [];
    final deliveryLimit = maxSize.clamp(1, 50);
    final batchLimit = targetSize.clamp(1, deliveryLimit);
    List<Map> deliver() {
      if (batch.length > deliveryLimit) {
        _overflow = batch.sublist(deliveryLimit);
        return batch.sublist(0, deliveryLimit);
      }
      return batch;
    }

    try {
      for (
        var i = 0;
        i < 3 && _queryIndex < _queries.length && batch.length < batchLimit;
        i++
      ) {
        final remaining = const Duration(seconds: 12) - elapsed.elapsed;
        if (i > 0 && remaining < const Duration(milliseconds: 500)) break;
        final query = _queries[_queryIndex];
        final MusicSearchPage page;
        try {
          page = await _load(query, _cursor).timeout(remaining);
        } catch (_) {
          // Give already fetched rows to the list. The failed cursor remains
          // current, so the next prefetch can retry without a gap.
          if (_closed) return const [];
          if (batch.isNotEmpty) return deliver();
          rethrow;
        }
        if (_closed) return const [];
        final refinement = _queryIndex != 0;
        final next = page.cursor;
        if (next == null || next.isEmpty || !_cursors.add(next)) {
          _queryIndex++;
          _cursor = null;
          _cursors.clear();
        } else {
          _cursor = next;
        }
        final added = <Map>[
          for (final song in page.songs)
            if (song['ytid'] case final String id)
              if (id.isNotEmpty &&
                  (preserveProviderOrder ||
                      (_intent.accepts(song, refinement: refinement) &&
                          (!refinement || !profile.alreadyKnown(song)))) &&
                  _ids.add(id))
                song,
        ];
        if (added.isNotEmpty) {
          batch.addAll([
            for (final song
                in preserveProviderOrder
                    ? added
                    : profile.order(added, query: _intent.original))
              Map.of(song)..remove('searchEvidence'),
          ]);
          // Return a short last exact page before trying query refinements.
          if (_cursor == null) break;
        }
      }
      return deliver();
    } finally {
      _loading = false;
    }
  }
}
