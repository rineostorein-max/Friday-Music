import 'package:musify/utilities/map_utils.dart';

/// Remembers genuinely loaded tracks when the active playlist is replaced.
class PlaybackHistory {
  PlaybackHistory({this.capacity = 50}) : assert(capacity > 0);

  final int capacity;
  final _entries = <Map>[];
  Map? _lastLoaded;

  Iterable<Map> get items => _entries;

  void noteLoaded(Map song) {
    if (_songId(song) != null) _lastLoaded = cloneMap(song);
  }

  void archiveLastLoaded() {
    final lastLoaded = _lastLoaded;
    if (lastLoaded != null) archive(lastLoaded);
  }

  void archive(Map song) {
    final id = _songId(song);
    if (id == null || (_entries.isNotEmpty && _songId(_entries.first) == id)) {
      return;
    }

    _entries.insert(0, cloneMap(song));
    if (_entries.length > capacity) _entries.removeLast();
  }

  bool hasPrevious(Map? active) => _previousIndex(active) >= 0;

  Map? takePrevious(Map? active) {
    final index = _previousIndex(active);
    return index < 0 ? null : _entries.removeAt(index);
  }

  int _previousIndex(Map? active) {
    final currentId = _songId(active);
    if (currentId == null) return -1;
    return _entries.indexWhere((song) => _songId(song) != currentId);
  }

  static String? _songId(Map? song) {
    final id = song?['ytid']?.toString();
    return id == null || id.isEmpty ? null : id;
  }
}
