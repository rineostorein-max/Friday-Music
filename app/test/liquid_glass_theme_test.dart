import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/localization/app_localizations.dart';
import 'package:musify/theme/app_themes.dart';
import 'package:musify/widgets/accent_picker.dart';
import 'package:musify/widgets/echo_discovery.dart';
import 'package:musify/widgets/liquid_glass.dart';

void main() {
  test('light and dark palettes are coherent and support repeated changes', () {
    final cache = LokifyThemeCache();
    for (var round = 0; round < 12; round++) {
      final color = [
        Colors.teal,
        Colors.pink,
        Colors.blue,
        Colors.orange,
      ][round % 4];
      final followSystem = round.isEven;
      final pureBlack = round % 3 == 0;
      final (light, dark) = cache.resolve(
        accent: color,
        followSystem: followSystem,
        pureBlack: pureBlack,
        systemLight: Colors.purple,
        systemDark: Colors.cyan,
      );
      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);
      expect(
        light.colorScheme.primary,
        ColorScheme.fromSeed(seedColor: followSystem ? Colors.purple : color)
            .primary,
      );
      expect(
        dark.colorScheme.primary,
        ColorScheme.fromSeed(
          seedColor: followSystem ? Colors.cyan : color,
          brightness: Brightness.dark,
        ).primary,
      );
      if (pureBlack) expect(dark.scaffoldBackgroundColor, Colors.black);
      expect(
        cache
            .resolve(
              accent: color,
              followSystem: followSystem,
              pureBlack: pureBlack,
              systemLight: Colors.purple,
              systemDark: Colors.cyan,
            )
            .$1,
        same(light),
      );
    }
  });

  testWidgets(
    'palette picker can reopen and choose different colors repeatedly',
    (tester) async {
      const choices = [Colors.teal, Colors.blue, Colors.orange, Colors.purple];
      var selection = choices.first;
      final cache = LokifyThemeCache();
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, redraw) {
            final (light, dark) = cache.resolve(
              accent: selection,
              followSystem: false,
              pureBlack: false,
            );
            return MaterialApp(
              theme: light,
              darkTheme: dark,
              themeMode: ThemeMode.dark,
              themeAnimationDuration: Duration.zero,
              home: Scaffold(
                body: Center(
                  child: Builder(
                    builder: (context) => TextButton(
                      onPressed: () async {
                        final color = await showLokifyAccentPicker(
                          context,
                          choices: choices,
                          selected: selection,
                          title: 'Accent',
                          desktop: false,
                        );
                        if (color != null)
                          redraw(
                            () => selection = choices.firstWhere(
                              (item) => item == color,
                            ),
                          );
                      },
                      child: const Text('Pick color'),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
      for (final i in [2, 1, 3, 0]) {
        await tester.tap(find.text('Pick color'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('lokify-accent-picker')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('friday-glass-modal-backdrop')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(ValueKey('accent-option-$i')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('lokify-accent-picker')),
          findsNothing,
        );
        expect(selection, choices[i]);
        expect(
          Theme.of(tester.element(find.text('Pick color'))).colorScheme.primary,
          ColorScheme.fromSeed(
            seedColor: choices[i],
            brightness: Brightness.dark,
          ).primary,
        );
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'glassy Library keeps four shortcuts and opens playlist creation',
    (tester) async {
      var created = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: EchoLibraryShortcuts(onCreatePlaylist: () => created++),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Offline songs'), findsOneWidget);
      expect(find.text('Liked songs'), findsOneWidget);
      expect(find.textContaining('Radio'), findsNothing);
      expect(find.text('In-app library'), findsNothing);
      expect(find.text('Recently played'), findsOneWidget);
      await tester.tap(find.text('Create playlist'));
      expect(created, 1);
      expect(find.byType(LiquidGlass), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
