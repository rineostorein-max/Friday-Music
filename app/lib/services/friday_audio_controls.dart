import 'dart:math' as math;

import 'package:flutter/services.dart';

const originalVolumePercent = 100;
const maxVolumeBoostPercent = 150;

int readVolumePercent(Object? value) => value is int
    ? value.clamp(originalVolumePercent, maxVolumeBoostPercent)
    : originalVolumePercent;

/// Percentage refers to pre-compression amplitude, not system media volume.
int volumeBoostMillibels(int percent) =>
    (2000 * math.log(readVolumePercent(percent) / 100) / math.ln10).round();

const fridayTonalPresets = <String, String>{
  'fridayStudio': 'Friday Studio',
  'vocalFocus': 'Vocal Focus',
  'deepBass': 'Deep Bass',
  'nightListening': 'Night Listening',
};

/// Use actual band centers, since Android devices expose different EQ bands.
double fridayPresetGain(String preset, double hz) => switch (preset) {
  'fridayStudio' => hz < 120 ? 0.5 : (hz > 7000 ? 0.5 : 0),
  'vocalFocus' => hz < 250 ? -2 : (hz < 4500 ? 2.5 : 0),
  'deepBass' => hz < 120 ? 4 : (hz < 350 ? 1.5 : 0),
  'nightListening' => hz < 250 ? -2.5 : (hz > 4500 ? -2 : 0.5),
  _ => 0,
};

/// An opt-in effect independent of the player's core audio pipeline.
class FridayVolumeBoost {
  FridayVolumeBoost({
    MethodChannel channel = const MethodChannel('friday_music/volume_boost'),
  }) : _channel = channel;

  final MethodChannel _channel;
  (int, int)? _applied;
  Future<bool> _pending = Future<bool>.value(true);

  Future<bool> apply(int? session, int percent) =>
      _pending = _pending.then((_) => _apply(session, percent));

  Future<bool> _apply(int? session, int percent) async {
    final gain = volumeBoostMillibels(percent);
    final requested = session == null || session <= 0 || gain == 0
        ? (0, 0)
        : (session, gain);
    if (_applied == requested || (_applied == null && requested == (0, 0))) {
      return true;
    }
    try {
      final supported =
          await _channel.invokeMethod<bool>('apply', {
            'sessionId': requested.$1,
            'gainMillibels': requested.$2,
          }) ??
          false;
      _applied = supported ? requested : null;
      return supported;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
