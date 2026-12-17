import 'package:flutter_test/flutter_test.dart';
import 'package:musify/services/friday_valid_play.dart';

Duration seconds(int value) => Duration(seconds: value);

void main() {
  test('only qualifies at 20 seconds, once per occurrence', () {
    final play = FridayValidPlay({'ytid': 'song'});
    for (var i = 0; i < 20; i++) {
      expect(play.sample(seconds(i), seconds(i)), isFalse);
    }
    expect(play.sample(seconds(20), seconds(20)), isTrue);
    expect(play.sample(seconds(21), seconds(21)), isFalse);
    final next = FridayValidPlay({'ytid': 'song'});
    expect(next.sample(seconds(1), seconds(21)), isFalse);
    expect(next.qualified, isFalse);
  });

  test('pause, buffering, seek jumps and stopped progress do not qualify', () {
    final play = FridayValidPlay({'ytid': 'song'});
    expect(play.sample(seconds(0), seconds(0)), isFalse);
    expect(play.sample(seconds(10), seconds(10)), isFalse);
    play.interrupt();
    expect(play.sample(seconds(10), seconds(70)), isFalse);
    expect(play.sample(seconds(10), seconds(80)), isFalse);
    play.interrupt();
    expect(play.sample(seconds(10), seconds(150)), isFalse);
    expect(play.sample(seconds(99), seconds(151)), isFalse);
    expect(play.sample(seconds(108), seconds(160)), isFalse);
    expect(play.sample(seconds(109), seconds(161)), isTrue);
  });

  test('2x speed qualifies after 20 seconds of time, not song position', () {
    final play = FridayValidPlay({'ytid': 'song'});
    expect(play.sample(seconds(0), seconds(0), speed: 2), isFalse);
    expect(play.sample(seconds(20), seconds(10), speed: 2), isFalse);
    expect(play.sample(seconds(40), seconds(20), speed: 2), isTrue);
  });
}
