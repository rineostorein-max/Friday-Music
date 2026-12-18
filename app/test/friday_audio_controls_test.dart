import 'package:flutter_test/flutter_test.dart';
import 'package:musify/services/friday_audio_controls.dart';

void main() {
  test('signature curves are based on frequency, not band index', () {
    expect(fridayTonalPresets.values, [
      'Friday Studio',
      'Vocal Focus',
      'Deep Bass',
      'Night Listening',
    ]);
    expect(
      fridayPresetGain('deepBass', 70),
      greaterThan(fridayPresetGain('deepBass', 1500)),
    );
    expect(
      fridayPresetGain('vocalFocus', 1800),
      greaterThan(fridayPresetGain('vocalFocus', 80)),
    );
    expect(fridayPresetGain('nightListening', 8500), lessThan(0));
  });
}
