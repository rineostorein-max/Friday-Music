import 'dart:convert';

import 'package:youtube_explode_dart/youtube_explode_dart.dart';

typedef _JsonMap = Map<String, dynamic>;

typedef MusicLyricCue = ({Duration start, String text});

class MusicTrackLyrics {
  const MusicTrackLyrics({
    required this.text,
    required this.source,
    this.lines = const [],
  });

  final String text;
  final String source;
  final List<MusicLyricCue> lines;
}

/// Deserializes the public Music lyrics response. Do not infer dates or
/// timestamps: incomplete or single-cue sheets can be used only as plain text.
MusicTrackLyrics? parseMusicTimedLyrics(Map<String, dynamic> renderer) {
  final data = renderer['lyricsData'];
  if (data is! Map) return null;
  final rows = data['timedLyricsData'];
  if (rows is! List) return null;
  final plain = <String>[];
  final cues = <Duration, String>{};
  var missingTime = false;
  for (final row in rows.take(2000)) {
    if (row is! Map || row['lyricLine'] is! String) continue;
    final line = (row['lyricLine'] as String).trim();
    if (line.isNotEmpty) plain.add(line);
    final range = row['cueRange'];
    final start = range is Map
        ? int.tryParse(range['startTimeMilliseconds']?.toString() ?? '')
        : null;
    if (start == null || start < 0 || start > 24 * 60 * 60 * 1000) {
      if (line.isNotEmpty) missingTime = true;
      continue;
    }
    final stamp = Duration(milliseconds: start);
    final earlier = cues[stamp];
    cues[stamp] = earlier == null || earlier.isEmpty
        ? line
        : (line.isEmpty ? earlier : '$earlier\n$line');
  }
  if (plain.isEmpty) return null;
  final credit = data['sourceMessage'];
  final source = credit is String && credit.trim().isNotEmpty
      ? 'YouTube Music · ${credit.trim()}'
      : 'YouTube Music';
  final sorted = cues.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
  final realStamps = sorted.where((entry) => entry.value.isNotEmpty).length;
  return MusicTrackLyrics(
    text: plain.join('\n'),
    source: source,
    lines: missingTime || realStamps < 2
        ? const []
        : [for (final entry in sorted) (start: entry.key, text: entry.value)],
  );
}

/// One page of playable public music metadata.
class DiscoverySongsPage {
  const DiscoverySongsPage(
    this.tracks, {
    this.continuation,
    this.albums = const {},
    this.artists = const {},
    this.trackTypes = const {},
  });

  /// Provider classification for each catalogued track, when known.
  final Map<String, String> trackTypes;
  final Map<String, MusicAlbum> albums;
  final Map<String, List<MusicArtist>> artists;
  final List<Video> tracks;
  final String? continuation;
}

/// A canonical YouTube Music artist result.
class MusicArtist {
  const MusicArtist({required this.id, required this.name, this.thumbnailUrl});

  /// Canonical `UC...` artist channel id.
  final String id;

  /// Display name returned by YouTube Music.
  final String name;

  /// Artist avatar URL, when YouTube Music exposes one.
  final String? thumbnailUrl;
}

/// Kind of a release listed on a YouTube Music artist page.
enum MusicReleaseType { album, single, ep, other }

/// A release (album, single or EP) as listed on a YouTube Music artist page.
class MusicAlbum {
  const MusicAlbum(
    this.id,
    this.title, {
    this.thumbnailUrl,
    this.type = MusicReleaseType.other,
    this.year,
  });

  /// Browse id of the release, e.g. `MPREb_...`.
  final String id;

  /// Display title of the release.
  final String title;

  /// Release artwork URL, when YouTube Music exposes one.
  final String? thumbnailUrl;

  /// Whether YouTube Music lists this release as a single or an EP. Album
  /// shelves only label their entries in the full grid, so an unlabelled
  /// release is [MusicReleaseType.other].
  final MusicReleaseType type;

  /// Release year, when YouTube Music exposes one.
  final String? year;

  @override
  String toString() => 'MusicAlbum($id, $title)';
}

/// A YouTube Music release page: the release itself plus its tracks.
class MusicReleasePage {
  const MusicReleasePage({
    required this.id,
    required this.title,
    this.artist,
    this.artistId,
    this.thumbnailUrl,
    this.year,
    this.tracks = const [],
  });

  /// Browse id of the release, e.g. `MPREb_...`.
  final String id;

  /// Display title of the release.
  final String title;

  /// Artist credited for the release, when YouTube Music exposes one.
  final String? artist;

  /// Channel id of that artist, when its name links to its page.
  final String? artistId;

  /// Release artwork URL, when YouTube Music exposes one.
  final String? thumbnailUrl;

  /// Release year, when YouTube Music exposes one.
  final String? year;

  /// The tracks of the release, in order.
  final List<Video> tracks;
}

/// A track of the artist page "Top songs" shelf.
class MusicTopSong {
  const MusicTopSong(this.video, this.playCount);

  /// The track itself.
  final Video video;

  /// Play count as displayed by YouTube Music, e.g. `1.2B plays`, when the
  /// shelf lists one.
  final String? playCount;
}

/// A YouTube Music artist page.
class MusicArtistProfile {
  const MusicArtistProfile({
    required this.id,
    required this.name,
    this.thumbnailUrl,
    this.description,
    this.monthlyListeners,
    this.topSongs = const [],
    this.releases = const [],
    this.relatedArtists = const [],
  });

  /// Canonical `UC...` artist channel id, not necessarily the one the page was
  /// asked for: see [MusicClient.getArtistProfile].
  final String id;

  /// Display name returned by YouTube Music.
  final String name;

  /// Header artwork URL, when YouTube Music exposes one.
  final String? thumbnailUrl;

  /// Artist biography, when YouTube Music exposes one.
  final String? description;

  /// Monthly listeners as displayed by YouTube Music, e.g.
  /// `331M monthly audience`.
  final String? monthlyListeners;

  /// The tracks of the artist page "Top songs" shelf.
  final List<MusicTopSong> topSongs;

  /// Every release of the artist: albums, singles and EPs.
  final List<MusicAlbum> releases;

  /// Artists the "Fans might also like" shelf points to.
  final List<MusicArtist> relatedArtists;
}

/// Queries the YouTube Music (`WEB_REMIX`) browse endpoints.
class MusicClient {
  /// Initializes an instance of [MusicClient].
  const MusicClient(this._httpClient);

  final YoutubeHttpClient _httpClient;

  static const _remixContext = {
    'client': {
      'clientName': 'WEB_REMIX',
      'clientVersion': '1.20240101.01.00',
      'hl': 'en',
    },
  };

  /// Search filter that restricts results to artists only.
  static const _artistsSearchParams = 'EgWKAQIgAWoMEA4QChADEAQQCRAF';

  /// Search filter for the dedicated "Songs" shelf.
  static const _songsSearchParams = 'EgWKAQIIAWoMEA4QChADEAQQCRAF';

  static const _artistPageType = 'MUSIC_PAGE_TYPE_ARTIST';

  /// Stands in for the channel of a track whose artist page is unknown.
  static const _unknownChannelId = 'UC0000000000000000000000';

  /// Matches the play count of a top song, e.g. `1.2B plays`. The client asks
  /// for `hl: en`, so the wording is stable.
  static final _playCountPattern = RegExp(
    r'^[\d.,]+\s?[KMB]?\s+plays$',
    caseSensitive: false,
  );

  /// Searches YouTube Music for canonical artist entries matching [query].
  Future<List<MusicArtist>> searchArtists(String query) async {
    final normalizedQuery = query.trim();
    if (normalizedQuery.isEmpty) return [];

    final root = await _httpClient.sendPost('search', {
      'context': _remixContext,
      'query': normalizedQuery,
      'params': _artistsSearchParams,
    });

    final results = <MusicArtist>[];
    final seen = <String>{};
    for (final item in _findRenderers(
      root,
      'musicResponsiveListItemRenderer',
    )) {
      final endpoint = item
          .getMap('navigationEndpoint')
          ?.getMap('browseEndpoint');
      final id = endpoint?.getValue<String>('browseId');
      if (id == null || !id.startsWith('UC') || !seen.add(id)) continue;

      final pageType = endpoint
          ?.getMap('browseEndpointContextSupportedConfigs')
          ?.getMap('browseEndpointContextMusicConfig')
          ?.getValue<String>('pageType');
      if (pageType != _artistPageType) continue;

      final name = _flexColumnText(item, 0) ?? '';
      if (name.trim().isEmpty) continue;

      results.add(
        MusicArtist(
          id: id,
          name: name.trim(),
          thumbnailUrl: _thumbnailUrl(item, 'thumbnail'),
        ),
      );
    }
    return results;
  }

  /// Searches the YouTube Music "Songs" shelf for [query].
  ///
  /// When supplied, [expectedArtist] and [expectedTitle] must loosely match
  /// the result's credited artist and title. This prevents common-title
  /// searches from returning the wrong recording.
  Future<Video?> searchSong(
    String query, {
    String? expectedArtist,
    String? expectedTitle,
  }) async {
    final normalizedQuery = query.trim();
    if (normalizedQuery.isEmpty) return null;

    final root = await _httpClient.sendPost('search', {
      'context': _remixContext,
      'query': normalizedQuery,
      'params': _songsSearchParams,
    }, validate: true);

    final isValidating = expectedArtist != null || expectedTitle != null;
    Video? fallback;
    for (final item in _findRenderers(
      root,
      'musicResponsiveListItemRenderer',
    )) {
      final videoId = _trackVideoId(item);
      if (videoId == null) continue;

      final title = _flexColumnText(item, 0);
      if (title == null || title.isEmpty) continue;

      final subtitleParts = _splitBullets(_flexColumnText(item, 1));
      final artist = subtitleParts.isNotEmpty ? subtitleParts.first : '';

      final video = _trackVideo(item, videoId, title, artist, null);
      fallback ??= video;

      if (expectedArtist != null && !_looselyMatch(artist, expectedArtist)) {
        continue;
      }
      if (expectedTitle != null && !_looselyMatch(title, expectedTitle)) {
        continue;
      }

      return video;
    }

    // Only use the first result when no expected values were provided.
    return isValidating ? null : fallback;
  }

  /// Splits a `Song • Artist • Album` style subtitle line on its bullet
  /// separators.
  List<String> _splitBullets(String? text) {
    if (text == null) return const [];
    return text
        .split('•')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
  }

  /// Compares normalized word sets, allowing word-order and credit changes.
  bool _looselyMatch(String candidate, String expected) {
    final a = _wordsForMatch(candidate);
    final b = _wordsForMatch(expected);
    if (a.isEmpty || b.isEmpty) return true;
    final shorter = a.length <= b.length ? a : b;
    final longer = identical(shorter, a) ? b : a;
    return shorter.every(longer.contains);
  }

  Set<String> _wordsForMatch(String input) =>
      _foldDiacritics(input.toLowerCase())
          // Keep Unicode letters and numbers so non-Latin titles remain
          // matchable.
          .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
          .split(RegExp(r'\s+'))
          .where((word) => word.isNotEmpty)
          .toSet();

  /// Folds common Latin accents to improve matching across spellings.
  String _foldDiacritics(String input) {
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      final char = String.fromCharCode(rune);
      buffer.write(_diacriticFold[char] ?? char);
    }
    return buffer.toString();
  }

  static const _diacriticFold = {
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'å': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'í': 'i',
    'ì': 'i',
    'î': 'i',
    'ï': 'i',
    'ó': 'o',
    'ò': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ú': 'u',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ý': 'y',
    'ÿ': 'y',
    'ç': 'c',
    'ñ': 'n',
  };

  /// Returns a YouTube Music artist page: header details, top songs, the full
  /// discography and the artists it points to.
  ///
  /// [channelId] does not have to be the channel of the artist itself: the
  /// channel that uploads its videos — a label, a VEVO channel — answers with
  /// a partial page of the same artist, whose header still points at the
  /// canonical channel. [MusicArtistProfile.id] holds that one, so a caller
  /// that asked with an uploader can tell and read the real page instead.
  Future<MusicArtistProfile> getArtistProfile(dynamic channelId) async {
    final id = ChannelId.fromString(channelId).value;
    final root = await _browse(id);

    final header =
        _firstRenderer(root, 'musicImmersiveHeaderRenderer') ??
        _firstRenderer(root, 'musicVisualHeaderRenderer');
    final name = (_runsText(header?.getMap('title')) ?? '').trim();
    final canonicalId = _headerChannelId(header) ?? id;

    return MusicArtistProfile(
      id: canonicalId,
      name: name,
      thumbnailUrl: _thumbnailUrl(header, 'thumbnail'),
      description: _runsText(header?.getMap('description')),
      monthlyListeners: _runsText(header?.getMap('monthlyListenerCount')),
      topSongs: _parseTopSongs(root, channelId: canonicalId, author: name),
      releases: await _collectDiscography(root),
      relatedArtists: _collectRelatedArtists(
        root,
      ).where((artist) => artist.id != canonicalId).toList(),
    );
  }

  /// Channel the subscribe button of a page header subscribes to, which is the
  /// artist itself even on the page of a channel that only uploads for it.
  String? _headerChannelId(_JsonMap? header) {
    final channelId = header
        ?.getMap('subscriptionButton')
        ?.getMap('subscribeButtonRenderer')
        ?.getValue<String>('channelId');
    return (channelId != null && channelId.startsWith('UC')) ? channelId : null;
  }

  /// Returns a release with its tracks, credited to the artist its own header
  /// names.
  Future<MusicReleasePage> getAlbum(String albumBrowseId) async {
    final root = await _browse(albumBrowseId);
    final header =
        _firstRenderer(root, 'musicResponsiveHeaderRenderer') ??
        _firstRenderer(root, 'musicDetailHeaderRenderer');
    final albumArtist = _runsText(header?.getMap('straplineTextOne'))?.trim();
    final albumArtistId = _straplineChannelId(header);

    final videos = <Video>[];
    final seen = <String>{};
    for (final item in _findRenderers(
      root,
      'musicResponsiveListItemRenderer',
    )) {
      final videoId = _trackVideoId(item);
      if (videoId == null || !seen.add(videoId)) continue;

      final title = _flexColumnText(item, 0);
      if (title == null || title.isEmpty) continue;

      videos.add(
        _trackVideo(item, videoId, title, albumArtist ?? '', albumArtistId),
      );
    }

    return MusicReleasePage(
      id: albumBrowseId,
      title: _runsText(header?.getMap('title'))?.trim() ?? '',
      artist: albumArtist,
      artistId: albumArtistId,
      thumbnailUrl: _thumbnailUrl(header, 'thumbnail'),
      year: _releaseYearOf(_subtitleParts(header)),
      tracks: videos,
    );
  }

  /// Channel id behind the artist name of a release header, when it links to
  /// the page of that artist.
  String? _straplineChannelId(_JsonMap? header) {
    final runs = header?.getMap('straplineTextOne')?.getList('runs');
    for (final run in runs?.whereType<Map>() ?? const <Map>[]) {
      final browseId = run
          .cast<String, dynamic>()
          .getMap('navigationEndpoint')
          ?.getMap('browseEndpoint')
          ?.getValue<String>('browseId');
      if (browseId != null && browseId.startsWith('UC')) return browseId;
    }
    return null;
  }

  Future<_JsonMap> _browse(String browseId, {String? params}) {
    return _httpClient.sendPost('browse', {
      'context': _remixContext,
      'browseId': browseId,
      if (params != null) 'params': params,
    });
  }

  /// Lyrics surfaced on the exact public YouTube Music track. Try the
  /// timestamp-capable Music client and preserve the web plain-text fallback.
  Future<MusicTrackLyrics?> getTrackLyrics(String id) async {
    if (!RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id)) return null;
    final watch = await _discoveryRequest('next', {'videoId': id}, 'IN');
    for (final tab in _findRenderers(watch, 'tabRenderer')) {
      final endpoint = tab.getMap('endpoint')?.getMap('browseEndpoint');
      final browseId = endpoint?.getValue<String>('browseId');
      if (browseId == null ||
          !RegExp(r'^MPLY[A-Za-z0-9_-]+$').hasMatch(browseId)) {
        continue;
      }
      MusicTrackLyrics? mobile;
      try {
        final payload = await _discoveryRequest(
          'browse',
          {'browseId': browseId},
          'IN',
          timedLyrics: true,
        ).timeout(const Duration(seconds: 4));
        for (final renderer in _findRenderers(payload, 'timedLyricsModel')) {
          mobile = parseMusicTimedLyrics(renderer);
          if (mobile?.lines.isNotEmpty ?? false) return mobile;
          if (mobile != null) break;
        }
      } on Exception {
        // Timestamp delivery can be unavailable for an edition or region.
      } on StateError {
        // Fall back to the ordinary web lyrics for the same exact track.
      }
      if (mobile != null) return mobile;
      final lyrics = await _browseDiscovery(browseId, 'IN');
      for (final result in _findRenderers(
        lyrics,
        'musicDescriptionShelfRenderer',
      )) {
        final text = _runsText(result.getMap('description'))?.trim();
        if (text != null && text.isNotEmpty) {
          return MusicTrackLyrics(text: text, source: 'YouTube Music');
        }
      }
    }
    return null;
  }

  /// Ranked public song results used by Lokify's Malayalam discovery.
  /// Callers still validate the language before displaying any result.
  Future<List<Video>> searchDiscoverySongs(
    String query, {
    String region = 'IN',
  }) async => (await searchDiscoverySongsPage(query, region: region)).tracks;

  Future<DiscoverySongsPage> searchDiscoverySongsPage(
    String query, {
    String region = 'IN',
    String? continuation,
    int? maxTracks = 30,
    bool preserveProviderSongs = false,
  }) async {
    if (query.trim().isEmpty) return const DiscoverySongsPage([]);
    final root = await _discoveryRequest(
      'search',
      continuation == null
          ? {'query': query.trim(), 'params': _songsSearchParams}
          : const {},
      region,
      continuation: continuation,
    );
    final tracks = <String, Video>{};
    final trackTypes = <String, String>{};
    final albums = <String, MusicAlbum>{};
    final artists = <String, List<MusicArtist>>{};
    for (final item in _findRenderers(
      root,
      'musicResponsiveListItemRenderer',
    )) {
      // Only catalog audio and official music videos qualify for interactive
      // Search. Generic video, Shorts/reel and unknown types are not songs.
      // Discovery keeps its original ATV-only policy.
      final watch = _trackWatchEndpoint(item);
      final type = watch
          ?.getMap('watchEndpointMusicSupportedConfigs')
          ?.getMap('watchEndpointMusicConfig')
          ?.getValue<String>('musicVideoType');
      final id = watch?.getValue<String>('videoId');
      final itemId = item
          .getMap('playlistItemData')
          ?.getValue<String>('videoId');
      final isReel =
          item.getMap('navigationEndpoint')?.getMap('reelWatchEndpoint') !=
          null;
      final isCatalogSong =
          type == 'MUSIC_VIDEO_TYPE_ATV' ||
          (preserveProviderSongs && type == 'MUSIC_VIDEO_TYPE_OMV');
      if (!isCatalogSong ||
          (preserveProviderSongs && isReel) ||
          id == null ||
          !RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id) ||
          (itemId != null && itemId != id)) {
        continue;
      }
      final title = _flexColumnText(item, 0)?.trim();
      final subtitle = _flexColumnText(item, 1) ?? '';
      final parts = _splitBullets(subtitle);
      final artist = parts.firstOrNull ?? '';
      final duration =
          _parseDuration(_fixedColumnText(item)) ??
          (parts.length >= 2 ? _parseDuration(parts.last) : null);
      if (title == null ||
          title.isEmpty ||
          (!preserveProviderSongs &&
              (artist.isEmpty ||
                  duration == null ||
                  duration < const Duration(seconds: 60) ||
                  duration > const Duration(minutes: 60)))) {
        continue;
      }
      tracks.putIfAbsent(
        id,
        () => _trackVideo(
          item,
          id,
          title,
          artist,
          null,
          catalogCredits: subtitle,
          knownDuration: duration,
        ),
      );

      trackTypes.putIfAbsent(id, () => type!);
      _collectDiscoveryCredits(item, id, albums, artists);
      if (maxTracks != null && tracks.length >= maxTracks) break;
    }
    String? next;
    for (final renderer in ['nextContinuationData', 'reloadContinuationData']) {
      next = _firstRenderer(root, renderer)?.getValue<String>('continuation');
      if (next != null && next.isNotEmpty) break;
    }
    next ??= _firstRenderer(root, 'continuationItemRenderer')
        ?.getMap('continuationEndpoint')
        ?.getMap('continuationCommand')
        ?.getValue<String>('token');
    return DiscoverySongsPage(
      tracks.values.toList(),
      albums: albums,
      artists: artists,
      trackTypes: trackTypes,
      continuation: next == null || next.isEmpty || next == continuation
          ? null
          : next,
    );
  }

  /// Read the provider's current Trending 20 chart rather than treating a
  /// keyword search for "trending" as a chart. The provider chooses which
  /// market its public response offers, so callers do not label this India.
  Future<List<Video>> getTrendingDiscoverySongs({String region = 'IN'}) async =>
      (await getTrendingDiscoveryPage(region: region)).tracks;

  Future<DiscoverySongsPage> getTrendingDiscoveryPage({
    String region = 'IN',
  }) async {
    final root = await _browseDiscovery('FEmusic_charts', region);
    String? browseId;
    for (final item in _findRenderers(root, 'musicTwoRowItemRenderer')) {
      final title = _runsText(item.getMap('title')) ?? '';
      if (!title.toLowerCase().startsWith('trending 20')) continue;
      final id = item
          .getMap('navigationEndpoint')
          ?.getMap('browseEndpoint')
          ?.getValue<String>('browseId');
      if (id != null && RegExp(r'^VL[A-Za-z0-9_-]{12,100}$').hasMatch(id)) {
        browseId = id;
        break;
      }
    }
    if (browseId == null) return const DiscoverySongsPage([]);
    final list = await _browseDiscovery(browseId, region);
    final tracks = <String, Video>{};
    final trackTypes = <String, String>{};
    final albums = <String, MusicAlbum>{};
    final artists = <String, List<MusicArtist>>{};
    for (final item in _findRenderers(
      list,
      'musicResponsiveListItemRenderer',
    )) {
      final watch = item
          .getMap('overlay')
          ?.getMap('musicItemThumbnailOverlayRenderer')
          ?.getMap('content')
          ?.getMap('musicPlayButtonRenderer')
          ?.getMap('playNavigationEndpoint')
          ?.getMap('watchEndpoint');
      final type = watch
          ?.getMap('watchEndpointMusicSupportedConfigs')
          ?.getMap('watchEndpointMusicConfig')
          ?.getValue<String>('musicVideoType');
      if (type != 'MUSIC_VIDEO_TYPE_ATV' && type != 'MUSIC_VIDEO_TYPE_OMV') {
        continue;
      }
      final id = item.getMap('playlistItemData')?.getValue<String>('videoId');
      final title = _flexColumnText(item, 0)?.trim();
      final credits = _flexColumnText(item, 1) ?? '';
      if (id == null ||
          !RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id) ||
          title == null ||
          title.isEmpty)
        continue;
      final track = _trackVideo(
        item,
        id,
        title,
        _splitBullets(credits).firstOrNull ?? '',
        null,
        catalogCredits: credits,
      );
      if (track.duration == null ||
          track.duration!.inSeconds < 60 ||
          track.duration!.inSeconds > 3600)
        continue;
      tracks.putIfAbsent(id, () => track);
      trackTypes.putIfAbsent(id, () => type!);
      _collectDiscoveryCredits(item, id, albums, artists);
    }
    return DiscoverySongsPage(
      tracks.values.toList(growable: false),
      albums: albums,
      artists: artists,
      trackTypes: trackTypes,
    );
  }

  void _collectDiscoveryCredits(
    _JsonMap item,
    String id,
    Map<String, MusicAlbum> albums,
    Map<String, List<MusicArtist>> artists,
  ) {
    final columns = item.getList('flexColumns');
    if (columns == null) return;
    for (final raw in columns.skip(1).whereType<Map>()) {
      final runs = raw
          .cast<String, dynamic>()
          .getMap('musicResponsiveListItemFlexColumnRenderer')
          ?.getMap('text')
          ?.getList('runs');
      if (runs == null) continue;
      for (final run in runs.whereType<Map>()) {
        final data = run.cast<String, dynamic>();
        final name = data.getValue<String>('text')?.trim();
        final browse = data
            .getMap('navigationEndpoint')
            ?.getMap('browseEndpoint');
        final browseId = browse?.getValue<String>('browseId');
        if (name == null || name.isEmpty || browseId == null) continue;
        if (browseId.startsWith('MPREb_')) {
          albums.putIfAbsent(
            id,
            () => MusicAlbum(
              browseId,
              name,
              thumbnailUrl: _thumbnailUrl(item, 'thumbnail'),
            ),
          );
        } else if (browseId.startsWith('UC')) {
          final type = browse
              ?.getMap('browseEndpointContextSupportedConfigs')
              ?.getMap('browseEndpointContextMusicConfig')
              ?.getValue<String>('pageType');
          if (type != _artistPageType) continue;
          final list = artists.putIfAbsent(id, () => []);
          if (!list.any((artist) => artist.id == browseId)) {
            list.add(MusicArtist(id: browseId, name: name));
          }
        }
      }
    }
  }

  /// Public New Releases browse used by Echo Music's discovery screen.
  /// No account, cookie, or Spotify credential is required.
  Future<List<MusicAlbum>> getNewReleaseAlbums({String region = 'IN'}) async {
    final root = await _browseDiscovery('FEmusic_new_releases_albums', region);
    final releases = <String, MusicAlbum>{};
    _collectReleases(root, releases);
    return releases.values
        .where((album) => album.title.isNotEmpty)
        .take(24)
        .toList();
  }

  /// Public home feed track cards; personalised recommendations continue to
  /// be handled by Lokify using the existing preference.
  Future<List<Video>> getDiscoverySongs({String region = 'IN'}) async {
    final root = await _browseDiscovery('FEmusic_home', region);
    final songs = <String, Video>{};
    for (final renderer in [
      'musicTwoRowItemRenderer',
      'musicResponsiveListItemRenderer',
    ]) {
      for (final item in _findRenderers(root, renderer)) {
        final watch = item
            .getMap('navigationEndpoint')
            ?.getMap('watchEndpoint');
        final id = watch?.getValue<String>('videoId') ?? _trackVideoId(item);
        if (id == null || !RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id))
          continue;
        final title =
            (_runsText(item.getMap('title')) ?? _flexColumnText(item, 0))
                ?.trim();
        if (title == null || title.isEmpty) continue;
        final artist =
            _flexColumnText(item, 1) ?? _subtitleParts(item).firstOrNull ?? '';
        songs.putIfAbsent(id, () => _trackVideo(item, id, title, artist, null));
        if (songs.length == 16) return songs.values.toList();
      }
    }
    return songs.values.toList();
  }

  /// Echo-style Home browse and the Songs search are two views of the same
  /// public provider, not independent audio backends.
  Future<DiscoverySongsPage> getHomeBrowseSongsPage({
    String region = 'IN',
  }) async {
    final root = await _browseDiscovery('FEmusic_home', region);
    final tracks = <String, Video>{};
    final trackTypes = <String, String>{};
    final albums = <String, MusicAlbum>{};
    final artists = <String, List<MusicArtist>>{};
    for (final item in _findRenderers(
      root,
      'musicResponsiveListItemRenderer',
    )) {
      final watch =
          _trackWatchEndpoint(item) ??
          item.getMap('navigationEndpoint')?.getMap('watchEndpoint');
      final type = watch
          ?.getMap('watchEndpointMusicSupportedConfigs')
          ?.getMap('watchEndpointMusicConfig')
          ?.getValue<String>('musicVideoType');
      final id = watch?.getValue<String>('videoId');
      final title = _flexColumnText(item, 0)?.trim() ?? '';
      final credits = _flexColumnText(item, 1) ?? '';
      final parts = _splitBullets(credits);
      final artist = parts.firstOrNull ?? '';
      final duration =
          _parseDuration(_fixedColumnText(item)) ??
          (parts.length > 1 ? _parseDuration(parts.last) : null);
      if (type != 'MUSIC_VIDEO_TYPE_ATV' ||
          id == null ||
          !RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id) ||
          title.isEmpty ||
          artist.isEmpty ||
          duration == null ||
          duration < const Duration(seconds: 60) ||
          duration > const Duration(hours: 1)) {
        continue;
      }
      tracks.putIfAbsent(
        id,
        () => _trackVideo(
          item,
          id,
          title,
          artist,
          null,
          catalogCredits: credits,
          knownDuration: duration,
        ),
      );
      trackTypes.putIfAbsent(id, () => type!);
      _collectDiscoveryCredits(item, id, albums, artists);
      if (tracks.length >= 50) break;
    }
    return DiscoverySongsPage(
      tracks.values.toList(),
      albums: albums,
      artists: artists,
      trackTypes: trackTypes,
    );
  }

  Future<_JsonMap> _browseDiscovery(String id, String region) =>
      _discoveryRequest('browse', {'browseId': id}, region);

  Future<_JsonMap> _discoveryRequest(
    String action,
    Map<String, String> payload,
    String region, {
    String? continuation,
    bool timedLyrics = false,
  }) async {
    final version = timedLyrics ? '7.21.50' : '1.20260213.01.00';
    final response = await _httpClient.post(
      Uri.https('music.youtube.com', '/youtubei/v1/$action', {
        'prettyPrint': 'false',
        if (continuation != null) ...{
          'ctoken': continuation,
          'continuation': continuation,
          'type': 'next',
        },
      }),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'X-Goog-Api-Format-Version': '1',
        'X-YouTube-Client-Name': timedLyrics ? '21' : '67',
        'X-YouTube-Client-Version': version,
        'X-Origin': 'https://music.youtube.com',
        'Referer': 'https://music.youtube.com/',
      },
      body: jsonEncode({
        'context': {
          'client': {
            'clientName': timedLyrics ? 'ANDROID_MUSIC' : 'WEB_REMIX',
            'clientVersion': version,
            'hl': 'en',
            'gl': region,
          },
        },
        ...payload,
      }),
      validate: true,
    );
    final result = jsonDecode(response.body);
    if (result is! _JsonMap || result.containsKey('error')) {
      throw StateError('Discovery catalog is unavailable');
    }
    return result;
  }

  /// Every release of the artist page: the grid behind each shelf's "More"
  /// button, plus the entries only shown inline.
  Future<List<MusicAlbum>> _collectDiscography(_JsonMap root) async {
    final grids = await Future.wait([
      for (final more in _collectMoreReleaseBrowses(root))
        _browse(
          more.$1,
          params: more.$2,
        ).catchError((_) => <String, dynamic>{}),
    ]);

    // Grids first: they label the release type, the inline previews of an
    // album shelf do not, and [_collectReleases] keeps the first entry seen.
    final releases = <String, MusicAlbum>{};
    for (final grid in grids) {
      _collectReleases(grid, releases);
    }
    _collectReleases(root, releases);
    return releases.values.toList();
  }

  List<MusicTopSong> _parseTopSongs(
    _JsonMap root, {
    required String channelId,
    required String author,
  }) {
    final shelf = _firstRenderer(root, 'musicShelfRenderer');
    if (shelf == null) return const [];

    final songs = <MusicTopSong>[];
    final seen = <String>{};
    for (final item in _findRenderers(
      shelf,
      'musicResponsiveListItemRenderer',
    )) {
      final videoId = _trackVideoId(item);
      if (videoId == null || !seen.add(videoId)) continue;

      final title = _flexColumnText(item, 0);
      if (title == null || title.isEmpty) continue;

      final trackAuthor = _flexColumnText(item, 1);
      songs.add(
        MusicTopSong(
          _trackVideo(
            item,
            videoId,
            title,
            (trackAuthor == null || trackAuthor.isEmpty) ? author : trackAuthor,
            channelId,
          ),
          _playCountText(item),
        ),
      );
    }

    return songs;
  }

  /// One track row of a shelf or of a release, as a [Video]. Only the fields
  /// YouTube Music lists in a row are known, the rest is left empty.
  Video _trackVideo(
    _JsonMap item,
    String videoId,
    String title,
    String author,
    String? channelId, {
    String catalogCredits = '',
    Duration? knownDuration,
  }) {
    return Video(
      VideoId(videoId),
      title,
      author,
      ChannelId.fromString(channelId ?? _unknownChannelId),
      null,
      null,
      null,
      catalogCredits,
      knownDuration ?? _parseDuration(_fixedColumnText(item)),
      ThumbnailSet(videoId),
      null,
      const Engagement(0, null, null),
      false,
    );
  }

  /// The play count column of a top song, when the shelf lists one. Its
  /// position varies, so every column after the title is probed.
  String? _playCountText(_JsonMap item) {
    for (var index = 1; index < 4; index++) {
      final text = _flexColumnText(item, index);
      if (text != null && _playCountPattern.hasMatch(text)) return text;
    }
    return null;
  }

  void _collectReleases(dynamic root, Map<String, MusicAlbum> into) {
    for (final item in _findRenderers(root, 'musicTwoRowItemRenderer')) {
      final browseId = item
          .getMap('navigationEndpoint')
          ?.getMap('browseEndpoint')
          ?.getValue<String>('browseId');
      if (browseId == null || !browseId.startsWith('MPRE')) continue;

      final title = _runsText(item.getMap('title'));
      // `Album • 2019`, `Single • 2021`, or just the year when the entry is an
      // inline preview.
      final subtitle = _subtitleParts(item);
      into.putIfAbsent(
        browseId,
        () => MusicAlbum(
          browseId,
          title?.trim() ?? '',
          thumbnailUrl: _thumbnailUrl(item, 'thumbnailRenderer'),
          type: _releaseTypeOf(subtitle),
          year: _releaseYearOf(subtitle),
        ),
      );
    }
  }

  /// Collects the artists of the "Fans might also like" shelf. They sit in the
  /// same rows as the releases, told apart by their channel browse id.
  List<MusicArtist> _collectRelatedArtists(dynamic root) {
    final artists = <String, MusicArtist>{};
    for (final item in _findRenderers(root, 'musicTwoRowItemRenderer')) {
      final endpoint = item
          .getMap('navigationEndpoint')
          ?.getMap('browseEndpoint');
      final browseId = endpoint?.getValue<String>('browseId');
      if (browseId == null || !browseId.startsWith('UC')) continue;

      final pageType = endpoint
          ?.getMap('browseEndpointContextSupportedConfigs')
          ?.getMap('browseEndpointContextMusicConfig')
          ?.getValue<String>('pageType');
      if (pageType != _artistPageType) continue;

      final name = _runsText(item.getMap('title'))?.trim();
      if (name == null || name.isEmpty) continue;

      artists.putIfAbsent(
        browseId,
        () => MusicArtist(
          id: browseId,
          name: name,
          thumbnailUrl: _thumbnailUrl(item, 'thumbnailRenderer'),
        ),
      );
    }
    return artists.values.toList();
  }

  List<(String, String?)> _collectMoreReleaseBrowses(_JsonMap root) {
    final result = <(String, String?)>[];
    for (final header in _findRenderers(
      root,
      'musicCarouselShelfBasicHeaderRenderer',
    )) {
      final endpoint = header
          .getMap('moreContentButton')
          ?.getMap('buttonRenderer')
          ?.getMap('navigationEndpoint')
          ?.getMap('browseEndpoint');
      final browseId = endpoint?.getValue<String>('browseId');
      if (browseId == null || !browseId.startsWith('MPAD')) continue;
      result.add((browseId, endpoint?.getValue<String>('params')));
    }
    return result;
  }

  List<String> _subtitleParts(_JsonMap? item) {
    final subtitle = _runsText(item?.getMap('subtitle'));
    if (subtitle == null) return const [];
    return subtitle
        .split('•')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
  }

  MusicReleaseType _releaseTypeOf(List<String> subtitleParts) {
    for (final part in subtitleParts) {
      switch (part.toLowerCase()) {
        case 'album':
          return MusicReleaseType.album;
        case 'single':
          return MusicReleaseType.single;
        case 'ep':
          return MusicReleaseType.ep;
      }
    }
    return MusicReleaseType.other;
  }

  String? _releaseYearOf(List<String> subtitleParts) {
    for (final part in subtitleParts) {
      if (RegExp(r'^(19|20)\d{2}$').hasMatch(part)) return part;
    }
    return null;
  }

  _JsonMap? _trackWatchEndpoint(_JsonMap item) => item
      .getMap('overlay')
      ?.getMap('musicItemThumbnailOverlayRenderer')
      ?.getMap('content')
      ?.getMap('musicPlayButtonRenderer')
      ?.getMap('playNavigationEndpoint')
      ?.getMap('watchEndpoint');

  String? _trackVideoId(_JsonMap item) =>
      _trackWatchEndpoint(item)?.getValue<String>('videoId');

  String? _flexColumnText(_JsonMap item, int index) {
    final columns = item.getList('flexColumns');
    if (columns == null || columns.length <= index) return null;
    final column = columns[index];
    if (column is! Map) return null;
    return _runsText(
      column
          .cast<String, dynamic>()
          .getMap('musicResponsiveListItemFlexColumnRenderer')
          ?.getMap('text'),
    );
  }

  String? _runsText(_JsonMap? node) {
    final runs = node?.getList('runs')?.whereType<Map>().parseRuns();
    return (runs == null || runs.isEmpty) ? null : runs;
  }

  String? _fixedColumnText(_JsonMap item) {
    final columns = item.getList('fixedColumns');
    if (columns == null || columns.isEmpty) return null;
    final lastColumn = columns.last;
    if (lastColumn is! Map) return null;
    return lastColumn
        .cast<String, dynamic>()
        .getMap('musicResponsiveListItemFixedColumnRenderer')
        ?.getMap('text')
        ?.getList('runs')
        ?.whereType<Map>()
        .parseRuns();
  }

  /// The largest artwork URL under [key], which holds a thumbnail renderer:
  /// `thumbnail` on headers and list items, `thumbnailRenderer` on shelf rows.
  String? _thumbnailUrl(_JsonMap? node, String key) {
    final thumbnails = node
        ?.getMap(key)
        ?.getMap('musicThumbnailRenderer')
        ?.getMap('thumbnail')
        ?.getList('thumbnails');
    if (thumbnails == null || thumbnails.isEmpty) return null;
    final thumbnail = thumbnails.last;
    if (thumbnail is! Map) return null;
    return thumbnail.cast<String, dynamic>().getValue<String>('url');
  }

  Duration? _parseDuration(String? value) {
    if (value == null) return null;
    final parts = value.trim().split(':');
    if (parts.length < 2 || parts.length > 3) return null;

    var seconds = 0;
    for (var i = 0; i < parts.length; i++) {
      final n = int.tryParse(parts[i].trim());
      if (n == null || n < 0 || (i > 0 && n > 59)) return null;
      seconds = seconds * 60 + n;
    }
    return Duration(seconds: seconds);
  }

  _JsonMap? _firstRenderer(dynamic node, String rendererKey) {
    for (final renderer in _findRenderers(node, rendererKey)) {
      return renderer;
    }
    return null;
  }

  Iterable<_JsonMap> _findRenderers(dynamic node, String rendererKey) sync* {
    if (node is Map) {
      final match = node[rendererKey];
      if (match is Map) yield match.cast<String, dynamic>();
      for (final value in node.values) {
        yield* _findRenderers(value, rendererKey);
      }
    } else if (node is List) {
      for (final value in node) {
        yield* _findRenderers(value, rendererKey);
      }
    }
  }
}

extension _MapReader on Map<String, dynamic> {
  Map<String, dynamic>? getMap(String key) {
    final value = this[key];
    return value is Map ? value.cast<String, dynamic>() : null;
  }

  List<dynamic>? getList(String key) {
    final value = this[key];
    return value is List ? value : null;
  }

  T? getValue<T>(String key) {
    final value = this[key];
    return value is T ? value : null;
  }
}

extension _RunsParser on Iterable<Map<dynamic, dynamic>> {
  String parseRuns() {
    return map((run) => run['text']?.toString() ?? '').join();
  }
}
