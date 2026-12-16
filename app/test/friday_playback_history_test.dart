import 'package:flutter_test/flutter_test.dart';
import 'package:musify/utilities/playback_history.dart';

void main() {
  final first = {'ytid': 'first', 'title': 'Previous track'};
  final second = {'ytid': 'second'};

  test('the first selection never invents a previous track', () {
    final history = PlaybackHistory()..noteLoaded(first);
    expect(history.hasPrevious(first), isFalse);
    history.archiveLastLoaded();
    expect(history.takePrevious(first), isNull);
  });

  test('a new selection can return to an unfinished loaded song', () {
    final history = PlaybackHistory()
      ..noteLoaded(first)
      ..archiveLastLoaded()
      ..noteLoaded(second);
    expect(history.hasPrevious(second), isTrue);
    expect(history.takePrevious(second), first);
    expect(history.hasPrevious(second), isFalse);
  });

  test('repeat selection does not add duplicate history entries', () {
    final history = PlaybackHistory()
      ..noteLoaded(first)
      ..archiveLastLoaded()
      ..archive(first)
      ..archiveLastLoaded();
    expect(history.items.single, first);
    expect(history.takePrevious(first), isNull);
  });

  test('retains older valid history and bounds memory', () {
    final history = PlaybackHistory(capacity: 2)
      ..archive({'ytid': 'expired'})
      ..archive(first)
      ..archive(second);
    expect(history.items, [second, first]);
    expect(history.takePrevious(second), first);
    expect(history.hasPrevious(second), isFalse);
    expect(history.hasPrevious(null), isFalse);
  });
}
