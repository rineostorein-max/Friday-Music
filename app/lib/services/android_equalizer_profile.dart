import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';

/// A snapshot of the actual device's Android equalizer, independent of the
/// state of the music player's queue.
class AndroidEqualizerProfile {
  AndroidEqualizerProfile({
    required this.minDecibels,
    required this.maxDecibels,
    required Iterable<double> frequencies,
  }) : frequencies = List.unmodifiable(frequencies) {
    if (!minDecibels.isFinite ||
        !maxDecibels.isFinite ||
        minDecibels >= maxDecibels ||
        this.frequencies.isEmpty ||
        this.frequencies.any((hz) => !hz.isFinite || hz <= 0)) {
      throw StateError('Invalid Android equalizer band configuration');
    }
  }

  final double minDecibels;
  final double maxDecibels;
  final List<double> frequencies;

  List<double> restoreGains(List<double> stored) => List.generate(
    frequencies.length,
    (i) => (i < stored.length && stored[i].isFinite ? stored[i] : 0.0).clamp(
      minDecibels,
      maxDecibels,
    ),
  );

  static int _probeId = 0;

  /// A disabled effect on a temporary native player gives us the real
  /// hardware bands. Never load media, play sound or acquire audio focus.
  static Future<AndroidEqualizerProfile> probe(
    JustAudioPlatform platform,
  ) async {
    final id = 'friday-eq-probe-${_probeId++}';
    try {
      final player = await platform.init(
        InitRequest(
          id: id,
          androidOffloadSchedulingEnabled: false,
          androidAudioEffects: [
            AndroidEqualizerMessage(enabled: false, parameters: null),
          ],
        ),
      );
      final result = await player.androidEqualizerGetParameters(
        AndroidEqualizerGetParametersRequest(),
      );
      final params = result.parameters;
      return AndroidEqualizerProfile(
        minDecibels: params.minDecibels,
        maxDecibels: params.maxDecibels,
        frequencies: params.bands.map((band) => band.centerFrequency),
      );
    } finally {
      await platform.disposePlayer(DisposePlayerRequest(id: id));
    }
  }
}
