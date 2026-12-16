import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:musify/services/android_equalizer_profile.dart';

class _Platform extends Fake implements JustAudioPlatform {
  final player = _Player();
  final disposed = <String>[];
  late InitRequest request;

  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async {
    this.request = request;
    return player;
  }

  @override
  Future<DisposePlayerResponse> disposePlayer(
    DisposePlayerRequest request,
  ) async {
    disposed.add(request.id);
    return DisposePlayerResponse();
  }
}

class _Player extends Fake implements AudioPlayerPlatform {
  bool fail = false;

  @override
  Future<AndroidEqualizerGetParametersResponse> androidEqualizerGetParameters(
    AndroidEqualizerGetParametersRequest request,
  ) async {
    if (fail) throw StateError('Audio effect unavailable');
    return AndroidEqualizerGetParametersResponse(
      parameters: AndroidEqualizerParametersMessage(
        minDecibels: -10,
        maxDecibels: 12,
        bands: [
          for (final center in [60.0, 230.0, 910.0, 3600.0, 14000.0])
            AndroidEqualizerBandMessage(
              index: 0,
              lowerFrequency: center / 2,
              upperFrequency: center * 2,
              centerFrequency: center,
              gain: 0,
            ),
        ],
      ),
    );
  }
}

void main() {
  test(
    'reads actual bands before playback and disposes the disabled probe',
    () async {
      final platform = _Platform();
      final bands = await AndroidEqualizerProfile.probe(platform);
      expect(bands.frequencies, [60, 230, 910, 3600, 14000]);
      expect(bands.restoreGains([-25, 24, double.nan]), [-10, 12, 0, 0, 0]);
      expect(platform.request.androidAudioEffects.single.enabled, false);
      expect(platform.request.androidOffloadSchedulingEnabled, false);
      expect(platform.disposed, [platform.request.id]);
    },
  );

  test('a failed native probe is disposed and can be retried', () async {
    final platform = _Platform()..player.fail = true;
    await expectLater(
      AndroidEqualizerProfile.probe(platform),
      throwsStateError,
    );
    final first = platform.request.id;
    expect(platform.disposed, [first]);
    platform.player.fail = false;
    expect(
      (await AndroidEqualizerProfile.probe(platform)).frequencies,
      hasLength(5),
    );
    expect(platform.disposed, [first, isNot(first)]);
  });
}
