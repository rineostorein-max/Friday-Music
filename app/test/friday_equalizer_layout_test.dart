import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musify/localization/app_localizations.dart';
import 'package:musify/main.dart' show audioHandler;
import 'package:musify/screens/equalizer_page.dart';
import 'package:musify/services/android_equalizer_profile.dart';
import 'package:musify/services/audio_service.dart';
import 'package:musify/widgets/liquid_glass.dart';

class _EqualizerAudio extends BaseAudioHandler implements MusifyAudioHandler {
  @override
  Future<void> skipToNext({bool playWhenReady = true}) async {}

  @override
  Future<void> skipToPrevious({bool playWhenReady = true}) async {}

  @override
  Future<AndroidEqualizerProfile> getEqualizerParameters() async =>
      AndroidEqualizerProfile(
        minDecibels: -15,
        maxDecibels: 15,
        frequencies: [60, 230, 910, 3600, 14000],
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('friday-equalizer');
    Hive.init(temp.path);
    await Hive.openBox('settings');
  });

  tearDown(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  testWidgets('Equalizer header and first card have visible separation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    audioHandler = _EqualizerAudio();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const EqualizerPage(),
      ),
    );
    await tester.pumpAndSettle();

    final header = find.byType(GlassAppBar);
    final card = find
        .ancestor(
          of: find.text('Enable equalizer'),
          matching: find.byType(LiquidGlass),
        )
        .first;
    final gap = tester.getTopLeft(card).dy - tester.getBottomLeft(header).dy;
    expect(gap, greaterThanOrEqualTo(12));
    expect(find.text('Presets'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
