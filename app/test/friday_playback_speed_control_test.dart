import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/widgets/now_playing/playback_speed_control.dart';

class _RecordingAudioHandler extends BaseAudioHandler {
  final rates = <double>[];
  bool rejectSpeed = false;

  @override
  Future<void> setSpeed(double speed) async {
    if (rejectSpeed) throw StateError('Test playback speed failure');
    rates.add(speed);
    playbackState.add(playbackState.value.copyWith(speed: speed));
  }
}

Widget _app(_RecordingAudioHandler handler) => MaterialApp(
  home: Scaffold(
    body: Center(child: PlaybackSpeedControl(handler: handler)),
  ),
);

Future<void> _chooseRate(WidgetTester tester, String rate) async {
  await tester.tap(find.byTooltip('Playback speed'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(rate));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('changes audio playback to 2× and restores normal speed', (
    tester,
  ) async {
    final handler = _RecordingAudioHandler();
    await tester.pumpWidget(_app(handler));
    expect(find.text('Playback speed 1×'), findsOneWidget);

    await _chooseRate(tester, '2×');
    expect(handler.rates, [2.0]);
    expect(find.text('Playback speed 2×'), findsOneWidget);

    await _chooseRate(tester, '1×');
    expect(handler.rates, [2.0, 1.0]);
    expect(find.text('Playback speed 1×'), findsOneWidget);
  });

  testWidgets('reports failure without showing an unapplied speed', (
    tester,
  ) async {
    final handler = _RecordingAudioHandler()..rejectSpeed = true;
    await tester.pumpWidget(_app(handler));
    await _chooseRate(tester, '2×');
    expect(handler.rates, isEmpty);
    expect(find.text('Playback speed 1×'), findsOneWidget);
    expect(find.text('Could not change playback speed'), findsOneWidget);
  });
}
