import 'package:hive_ce/hive_ce.dart';

typedef HomeSeenWrite = Future<void> Function(Map<String, List<String>>);

/// Exact and local: no timestamps, eviction or probabilistic false positives.
/// A published edition adds its IDs; an invalidated response never does.
class HomeSeenLedger {
  HomeSeenLedger({
    Iterable<String> songs = const [],
    Iterable<String> albums = const [],
    Iterable<String> artists = const [],
    HomeSeenWrite? write,
  }) : songs = {...songs},
       albums = {...albums},
       artists = {...artists},
       _write = write;

  factory HomeSeenLedger.open() {
    final box = Hive.box('userNoBackup');
    final raw = box.get(_key);
    Iterable<String> ids(String name) {
      final list = raw is Map ? raw[name] : null;
      return list is List ? list.whereType<String>() : const [];
    }

    return HomeSeenLedger(
      songs: ids('songs'),
      albums: ids('albums'),
      artists: ids('artists'),
      write: (value) => box.put(_key, value),
    );
  }

  static const _key = 'lokifyHomeSeen_v1';
  final HomeSeenWrite? _write;
  final Set<String> songs;
  final Set<String> albums;
  final Set<String> artists;
  Future<void> _inFlight = Future.value();

  Future<void> record({
    Iterable<String> newSongs = const [],
    Iterable<String> newAlbums = const [],
    Iterable<String> newArtists = const [],
  }) {
    final count = songs.length + albums.length + artists.length;
    songs.addAll(newSongs);
    albums.addAll(newAlbums);
    artists.addAll(newArtists);
    final write = _write;
    if (write == null || count == songs.length + albums.length + artists.length)
      return _inFlight;
    // Serialize writes so a quick category change cannot overwrite newer IDs.
    _inFlight = _inFlight
        .catchError((Object _) {})
        .then(
          (_) => write({
            'songs': songs.toList(growable: false),
            'albums': albums.toList(growable: false),
            'artists': artists.toList(growable: false),
          }),
        );
    return _inFlight;
  }
}
