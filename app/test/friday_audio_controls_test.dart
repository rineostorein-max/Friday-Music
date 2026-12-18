import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musify/services/friday_audio_controls.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('friday_music/volume_boost');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('Original is 0 dB and boost is capped at 150 percent', () {
    expect(readVolumePercent(null), 100);
    expect(volumeBoostMillibels(99), 0);
    expect(volumeBoostMillibels(100), 0);
    expect(volumeBoostMillibels(150), 352);
    expect(volumeBoostMillibels(200), 352);
  });

  test('boost is lazy, session scoped and released on reset', () async {
    final calls = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'apply');
      calls.add(call.arguments);
      return true;
    });
    final boost = FridayVolumeBoost();
    await boost.apply(42, 100);
    await boost.apply(null, 125);
    expect(calls, isEmpty);
    await boost.apply(42, 125);
    await boost.apply(42, 125);
    await boost.apply(43, 125);
    await boost.apply(43, 100);
    expect(calls, [
      {'sessionId': 42, 'gainMillibels': 194},
      {'sessionId': 43, 'gainMillibels': 194},
      {'sessionId': 0, 'gainMillibels': 0},
    ]);
  });

  test('reset waits for an in-flight native enable and releases it', () async {
    final enabling = Completer<void>();
    final completeEnable = Completer<void>();
    final sessions = <int>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      final session = (call.arguments as Map)['sessionId'] as int;
      sessions.add(session);
      if (session > 0) {
        enabling.complete();
        await completeEnable.future;
      }
      return true;
    });

    final boost = FridayVolumeBoost();
    final enable = boost.apply(42, 135);
    await enabling.future;
    final reset = boost.apply(42, 100);
    completeEnable.complete();
    expect(await enable, isTrue);
    expect(await reset, isTrue);
    expect(sessions, [42, 0]);
  });

  test('unsupported boost fails without throwing into playback', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => false);
    final boost = FridayVolumeBoost();
    expect(await boost.apply(43, 125), isFalse);
    expect(await boost.apply(43, 100), isTrue);
  });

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
