final _notMusic = RegExp(
  r'\b(?:full movies?|movie scenes?|comedy scenes?|trailers?|teasers?|short films?|web series|serials?|(?:daily )?vlogs?|pranks?|unboxings?|reviews?|reactions?|interviews?|news|gameplay|tutorials?|cooking|recipes?|podcasts?|making of|behind the scenes)\b',
  caseSensitive: false,
);

final _wordSeparator = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);
final youtubeMusicId = RegExp(r'^[a-zA-Z0-9_-]{11}$');

/// Blocks nonmusic intent locally before any network search or autocomplete.
/// Word boundaries allow titles such as "The Newsboys", "Movie song",
/// "Album song", and "BGM". An explicit blocked intent still wins if mixed.
bool isBlockedMusicQuery(String query) =>
    _notMusic.hasMatch(query.replaceAll(_wordSeparator, ' ').trim());

// Match tokens, not substrings: "Beat" is excluded, "Beatles" is not.
final _nonVocalOrEdit = RegExp(
  r'\b(?:beats?|instrumentals?|karaoke|bgm|ringtones?|slowed|reverb|'
  'lo fi beats?|lofi beats?|no copyright|prod by|fan made|fan edits?|'
  r'unofficial|amateur uploads?|sped up|nightcore)\b',
  caseSensitive: false,
);
final _officialTitle = RegExp(
  r'\b(?:official audio|lyrical(?: video)?)\b',
  caseSensitive: false,
);
final _topicChannel = RegExp(r'\s*-\s*topic\s*$', caseSensitive: false);
const _officialProviderTypes = {'MUSIC_VIDEO_TYPE_ATV', 'MUSIC_VIDEO_TYPE_OMV'};

String _normalizedMetadata(String value) =>
    value.replaceAll(_wordSeparator, ' ').trim();

bool _blockedTrackMetadata(String value) =>
    isBlockedMusicQuery(value) ||
    _nonVocalOrEdit.hasMatch(_normalizedMetadata(value));

/// A provider song entry still needs clean title, album and performer/channel
/// metadata. This is a conservative text filter, not analysis of the audio.
bool isMusicSearchCandidate({
  required String title,
  required String author,
  required bool isLive,
  required bool musicCatalog,
  required Duration? duration,
  String? album,
  Iterable<String> channels = const [],
  String? credits,
  String? providerType,
}) =>
    musicCatalog &&
    (providerType == null || _officialProviderTypes.contains(providerType)) &&
    !isLive &&
    title.trim().isNotEmpty &&
    author.trim().isNotEmpty &&
    duration != null &&
    duration >= const Duration(seconds: 60) &&
    duration <= const Duration(minutes: 60) &&
    ![
      title,
      author,
      if (album != null) album,
      ...channels,
      if (credits != null) ...credits.split(RegExp('[•·]')),
    ].any(_blockedTrackMetadata);

Iterable<String> _knownChannels(Map song) sync* {
  yield* [
    song['videoAuthor'],
    song['channel'],
    song['channelName'],
    song['uploader'],
  ].whereType<String>();
  if (song['catalogChannels'] case final Iterable channels) {
    yield* channels.whereType<String>();
  }
}

/// For already-catalogued maps only. Library/history playback deliberately
/// does not go through this predicate.
bool isCleanMusicMap(Map song) {
  final id = song['ytid'];
  final seconds = song['duration'];
  final title = (song['catalogTitle'] ?? song['title'])?.toString() ?? '';
  return id is String &&
      youtubeMusicId.hasMatch(id) &&
      seconds is num &&
      seconds.isFinite &&
      seconds >= 60 &&
      seconds <= 3600 &&
      isMusicSearchCandidate(
        title: title,
        author: song['artist']?.toString() ?? '',
        isLive: song['isLive'] == true,
        musicCatalog: true,
        duration: Duration(seconds: seconds.toInt()),
        album: (song['movie'] ?? song['album'])?.toString(),
        channels: _knownChannels(song),
        credits: song['catalogCredits']?.toString(),
        providerType: song['catalogType']?.toString(),
      ) &&
      ![
        song['album'],
        song['albumTitle'],
        song['title'],
      ].whereType<String>().any(_blockedTrackMetadata);
}

/// Prioritizes explicit official-audio/lyrical and distributor Topic signals
/// without rejecting the common official track whose title has no suffix.
int musicOfficialPriority(Map song) {
  final title = (song['catalogTitle'] ?? song['title'])?.toString() ?? '';
  if (_officialTitle.hasMatch(_normalizedMetadata(title)) ||
      [
        song['artist'],
        ..._knownChannels(song),
      ].whereType<String>().any(_topicChannel.hasMatch)) {
    return 2;
  }
  return _officialProviderTypes.contains(song['catalogType']) ? 1 : 0;
}

// Don't ask the provider for explicitly non-vocal material; some of its
// returned instrumental recordings lack any identifying title or album tag.
final _nonVocalIntent = RegExp(
  r'\b(?:type beats?|karaoke|instrumentals?|bgm|ringtones?|lo fi beats?)\b',
  caseSensitive: false,
);
bool isBlockedVocalSearch(String query) =>
    isBlockedMusicQuery(query) ||
    _nonVocalIntent.hasMatch(query.replaceAll(_wordSeparator, ' '));
