import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/localization/app_localizations.dart';
import 'package:musify/screens/equalizer_page.dart';
import 'package:musify/screens/settings_page.dart';
import 'package:musify/widgets/liquid_glass.dart';
import 'package:musify/widgets/settings_picker.dart';

void main() {
  testWidgets('Settings bottom sheet closes via X and outside touch', (
    tester,
  ) async {
    String? applied;
    await tester.pumpWidget(_fixture((selection) => applied = selection));
    await _open(tester);
    final close = find.byKey(const ValueKey('lokify-settings-picker-close'));
    expect(close, findsOneWidget);
    final panel = tester.widget<LiquidGlass>(find.byType(LiquidGlass));
    expect(panel.dense, isTrue);
    expect(panel.frosted, isFalse);
    expect(
      tester.getCenter(close).dx,
      greaterThan(tester.getCenter(find.text('Audio quality')).dx),
    );

    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(close, findsNothing);
    expect(applied, isNull);

    await _open(tester);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(close, findsNothing);
    expect(applied, isNull);

    await _open(tester);
    await tester.tap(find.text('High'));
    await tester.pumpAndSettle();
    expect(close, findsNothing);
    expect(applied, 'High');
    expect(find.text('Open picker'), findsOneWidget);
  });

  testWidgets('Settings paints one inexpensive glass surface per group', (
    tester,
  ) async {
    final temp = await tester.runAsync(() async {
      final directory = await Directory.systemTemp.createTemp(
        'settings-glass-',
      );
      Hive.init(directory.path);
      await Hive.openBox<dynamic>('settings');
      return directory;
    });
    addTearDown(() async {
      await Hive.close();
      await temp!.delete(recursive: true);
    });

    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SettingsPage(),
      ),
    );
    await tester.pumpAndSettle();

    for (final section in ['preferences', 'tools', 'others']) {
      final panel = tester.widget<LiquidGlass>(
        find.descendant(
          of: find.byKey(ValueKey('settings-$section-glass')),
          matching: find.byType(LiquidGlass),
        ),
      );
      expect(panel.radius, 22);
      expect(panel.frosted, isFalse);
    }
    expect(
      find.descendant(
        of: find.byType(GlassHeaderSurface),
        matching: find.byType(BackdropFilter),
      ),
      findsOneWidget,
    );
    expect(find.byType(BackdropFilter), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });

  test('Equalizer labels the five familiar Android bands', () {
    expect(equalizerBandLabel(60), '60 Hz (Sub-Bass / Deep Bass)');
    expect(equalizerBandLabel(230), '230 Hz (Bass / Warmth)');
    expect(equalizerBandLabel(910), '910 Hz (Midrange / Vocals)');
    expect(equalizerBandLabel(3600), '3.6 kHz (Presence / Clarity)');
    expect(equalizerBandLabel(14000), '14 kHz (Treble / Brilliance)');
  });
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Open picker'));
  await tester.pumpAndSettle();
}

Widget _fixture(ValueChanged<String?> onSelection) => MaterialApp(
  home: Scaffold(
    body: Builder(
      builder: (context) => Center(
        child: TextButton(
          onPressed: () async {
            onSelection(
              await showLokifySettingsPicker<String>(
                context,
                title: 'Audio quality',
                desktop: false,
                itemCount: 2,
                itemBuilder: (pickerContext, i) {
                  final choice = ['Low', 'High'][i];
                  return ListTile(
                    title: Text(choice),
                    onTap: () => Navigator.of(pickerContext).pop(choice),
                  );
                },
              ),
            );
          },
          child: const Text('Open picker'),
        ),
      ),
    ),
  ),
);
