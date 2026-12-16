import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/theme/app_colors.dart';
import 'package:musify/widgets/accent_picker.dart';

void main() {
  test(
    'old custom accent resolves to Default with dynamic/OLED preserved',
    () async {
      final temp = await Directory.systemTemp.createTemp('friday-palette-');
      Hive.init(temp.path);
      addTearDown(() async {
        await Hive.close();
        await temp.delete(recursive: true);
      });
      final settings = await Hive.openBox<dynamic>('settings');
      await settings.putAll({
        'accentColor': 0xff123456,
        'customAccentColors': [0xff123456],
        'usePureBlackColor': true,
        'useSystemColor': true,
      });
      expect(lokifyAccent.value, (
        color: defaultLokifyAccent,
        followSystem: true,
      ));
      await setLokifyAccent(color: availableColors.first, followSystem: false);
      expect(lokifyAccent.value, (
        color: availableColors.first,
        followSystem: false,
      ));
      await setLokifyAccent(color: defaultLokifyAccent, followSystem: false);
      expect(lokifyAccent.value, (
        color: defaultLokifyAccent,
        followSystem: false,
      ));
      expect(settings.get('usePureBlackColor'), isTrue);
    },
  );

  testWidgets('palette offers Default and presets without a custom editor', (
    tester,
  ) async {
    Color? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => chosen = await showLokifyAccentPicker(
                context,
                choices: availableColors,
                selected: availableColors.last,
                title: 'Accent color',
                desktop: false,
              ),
              child: const Text('Open palette'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open palette'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('accent-custom-add')), findsNothing);
    expect(find.text('Saved colors'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('accent-option-0')));
    await tester.pumpAndSettle();
    expect(chosen, availableColors.first);
    await tester.tap(find.text('Open palette'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('accent-default')));
    await tester.pumpAndSettle();
    expect(chosen, defaultLokifyAccent);
  });
}
