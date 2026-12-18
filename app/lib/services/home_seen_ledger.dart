import 'package:hive_ce/hive_ce.dart';

typedef HomeSeenWrite = Future<void> Function(Map<String, List<String>>);

/// Exact local history. Home can opt into a bounded, most-recent window.
/// A published edition adds its IDs; an invalidated response never does.
class HomeSeenLedger {
  HomeSeenLedger({
    Iterable<String> songs = const [],
    Iterable<String> albums = const [],
    Iterable<String> artists = const [],
    HomeSeenWrite? write,
    this.maxRecentIds,
  }) : songs = {...songs},
       albums = {...albums},
       artists = {...artists},
       _write = write {
    for (final ids in [this.songs, this.albums, this.artists]) {
      _trim(ids);
    }
  }

  factory HomeSeenLedger.open({int? maxRecentIds}) {
    final box = Hive.box('userNoBackup');
    final raw = box.get(_key);
    Iterable<String> ids(String name) {
      final list = raw is Map ? raw[name] : null;
      return list is List ? list.whereType<String>() : const [];
    }

    return HomeSeenLedger(
      maxRecentIds: maxRecentIds,
      songs: ids('songs'),
      albums: ids('albums'),
      artists: ids('artists'),
      write: (value) => box.put(_key, value),
    );
  }

  static const _key = 'lokifyHomeSeen_v1';
  final HomeSeenWrite? _write;
  final int? maxRecentIds;

  void _trim(Set<String> ids) {
    final limit = maxRecentIds;
    if (limit != null && ids.length > limit) {
      ids.removeAll(ids.take(ids.length - limit).toList());
    }
  }

  bool _record(Set<String> ids, Iterable<String> additions) {
    var changed = false;
    for (final id in additions) {
      if (maxRecentIds != null) ids.remove(id);
      changed = ids.add(id) || changed;
    }
    _trim(ids);
    return changed;
  }

  final Set<String> songs;
  final Set<String> albums;
  final Set<String> artists;
  Future<void> _inFlight = Future.value();

  Future<void> record({
    Iterable<String> newSongs = const [],
    Iterable<String> newAlbums = const [],
    Iterable<String> newArtists = const [],
  }) {
    final songChange = _record(songs, newSongs);
    final albumChange = _record(albums, newAlbums);
    final artistChange = _record(artists, newArtists);
    final write = _write;
    if (write == null || !(songChange || albumChange || artistChange)) {
      return _inFlight;
    }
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
