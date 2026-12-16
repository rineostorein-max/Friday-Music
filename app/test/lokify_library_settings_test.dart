import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/constants/version.dart';
import 'package:musify/localization/app_localizations.dart';
import 'package:musify/main.dart' show audioHandler;
import 'package:musify/screens/library_page.dart';
import 'package:musify/screens/settings_page.dart';
import 'package:musify/services/audio_service.dart';
import 'package:musify/services/playlists_manager.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/theme/app_themes.dart';
import 'package:musify/widgets/overflow_menu_button.dart';
import 'package:musify/widgets/developer_credit_badge.dart';
import 'package:musify/widgets/liquid_glass.dart';

class _IdleAudio extends BaseAudioHandler implements MusifyAudioHandler {
  @override
  Future<void> skipToNext({bool playWhenReady = true}) async {}
  @override
  Future<void> skipToPrevious({bool playWhenReady = true}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget app(Widget body) => MaterialApp(
  theme: ThemeData(
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  ),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: body,
);

// Hive writes originate from the widget test zone. Yield to real filesystem
// I/O, then pump that zone to run the write completions before closing boxes.
Future<void> drainUserBox(WidgetTester tester) async {
  var flushed = false;
  Object? failure;
  await tester.runAsync(() async {
    unawaited(
      Hive.box<dynamic>('user').flush().then(
        (_) => flushed = true,
        onError: (Object error) => failure = error,
      ),
    );
  });
  for (
    var attempt = 0;
    attempt < 100 && !flushed && failure == null;
    attempt++
  ) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  expect(failure, isNull);
  expect(flushed, isTrue);
}

void main() {
  late Directory temp;
  setUpAll(() async {
    audioHandler = _IdleAudio();
    temp = await Directory.systemTemp.createTemp('lokify-library-');
    Hive.init(temp.path);
    for (final name in ['settings', 'user', 'userNoBackup', 'cache']) {
      await Hive.openBox<dynamic>(name);
    }
  });
  tearDownAll(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  testWidgets('Library creates, edits, and deletes a native playlist', (
    tester,
  ) async {
    await tester.runAsync(
      () => Hive.box<dynamic>('settings').put('showLocalFiles', true),
    );
    await tester.pumpWidget(app(const LibraryPage()));
    await tester.pumpAndSettle();
    expect(find.text('No playlists created yet'), findsOneWidget);
    expect(find.text('Create folder'), findsNothing);
    expect(find.text('Local files'), findsNothing);
    expect(find.text('Offline songs'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(GlassAppBar),
        matching: find.byType(IconButton),
      ),
      findsNothing,
    );
    await tester.tap(find.text('Create playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Malayalam favourites');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(find.text('Malayalam favourites'), findsOneWidget);
    expect(find.text('No playlists created yet'), findsNothing);
    final created = userCustomPlaylists.value.single;
    expect(created['source'], 'user-created');
    expect(created['list'], isEmpty);
    final stored = Hive.box<dynamic>('user').get('customPlaylists') as List;
    expect((stored.single as Map)['title'], 'Malayalam favourites');

    await tester.tap(find.byType(OverflowMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.text('Edit playlist'), findsOneWidget);
    expect(find.text('Delete playlist'), findsOneWidget);
    expect(find.byType(PopupMenuItem<String>), findsNWidgets(2));
    await tester.tap(find.text('Edit playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Evening favourites');
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(find.text('Evening favourites'), findsOneWidget);
    expect(userCustomPlaylists.value.single['ytid'], created['ytid']);

    await tester.tap(find.byType(OverflowMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete playlist'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('friday-glass-modal-backdrop')),
      findsOneWidget,
    );
    final dialogTheme = Theme.of(tester.element(find.byType(AlertDialog)))
        .dialogTheme;
    expect(dialogTheme.backgroundColor!.a, lessThan(1));
    expect(
      (dialogTheme.shape! as RoundedRectangleBorder).side.width,
      greaterThan(0),
    );
    await tester.tapAt(const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(userCustomPlaylists.value.single['ytid'], created['ytid']);
    await tester.tap(find.byType(OverflowMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete playlist'));
    await tester.pumpAndSettle();
    expect(find.text('No playlists created yet'), findsOneWidget);
    expect(userCustomPlaylists.value, isEmpty);
    await drainUserBox(tester);
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('legacy folder playlist stays visible without moving data', (
    tester,
  ) async {
    final legacy = {
      'id': 'old-folder',
      'name': 'Old folder',
      'playlists': [
        {
          'ytid': 'customId-legacy',
          'title': 'Old favourites',
          'source': 'user-created',
          'list': [
            {'ytid': 'song-id'},
          ],
        },
      ],
    };
    userPlaylistFolders.value = [legacy];
    await tester.pumpWidget(app(const LibraryPage()));
    await tester.pumpAndSettle();

    expect(find.text('Old favourites'), findsOneWidget);
    expect(find.text('Old folder'), findsNothing);
    expect(find.text('No playlists created yet'), findsNothing);
    await tester.tap(find.byType(OverflowMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Updated favourites');
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();

    final saved =
        (userPlaylistFolders.value.single['playlists'] as List).single as Map;
    expect(saved['title'], 'Updated favourites');
    expect((saved['list'] as List).single, {'ytid': 'song-id'});
    expect(userCustomPlaylists.value, isEmpty);
    await drainUserBox(tester);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    userPlaylistFolders.value = [];
  });

  testWidgets(
    'Settings footer shows only the app name, build version and developer',
    (tester) async {
      await tester.pumpWidget(app(const SettingsPage()));
      await tester.pumpAndSettle();
      for (final removed in [
        'Use proxy',
        'Offline mode',
        'Automatic update checks',
        'SponsorBlock',
        'External recommendations',
        'Clear listening stats',
        'Import playlist from Spotify',
        'Backup user data',
        'Restore user data',
      ]) {
        expect(find.text(removed, skipOffstage: false), findsNothing);
      }
      for (final retained in [
        'Clear cache',
        'Clear search history',
        'Clear recently played',
        'Delete downloads',
      ]) {
        expect(find.text(retained), findsOneWidget);
      }
      expect(find.text('Local sync'), findsNothing);
      expect(find.text('Become a sponsor'), findsNothing);
      final footer = find.byKey(const ValueKey('settings-app-details'));
      await tester.ensureVisible(footer);
      await tester.pumpAndSettle();
      expect(appVersion, '14.2.1');
      expect(find.text('Tools'), findsOneWidget);
      final footerText = find.descendant(
        of: footer,
        matching: find.byType(Text),
      );
      expect(tester.widgetList<Text>(footerText).map((text) => text.data), [
        'Friday Music',
        'v14.2.1',
        'Abdul Samad',
      ]);
      final badge = tester.widget<DeveloperCreditBadge>(
        find.descendant(
          of: footer,
          matching: find.byType(DeveloperCreditBadge),
        ),
      );
      expect(badge.gold, isFalse);
      final scroll = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(SettingsPage),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      scroll.jumpTo(scroll.maxScrollExtent);
      await tester.pump();
      expect(scroll.extentAfter, 0);
      final center = tester.getCenter(find.byType(SettingsPage)).dx;
      for (var i = 0; i < 3; i++) {
        expect(tester.getCenter(footerText.at(i)).dx, closeTo(center, 1));
      }
      for (final removed in [
        'Others',
        'Developer',
        'About',
        'Friday App Developer',
        'Special Thanks',
        'Musify',
        'Echo Music',
        'Friday Music Code Open Source',
        'Check for updates',
        'Update notifications',
        'Open-source licenses',
      ]) {
        expect(find.text(removed), findsNothing);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    },
  );

  test('removed preferences do not stay enabled after an upgrade', () async {
    await Hive.box('settings').putAll({
      'offlineMode': true,
      'sponsorBlockSupport': true,
      'externalRecommendations': true,
      'useProxy': true,
    });
    reloadSettingsFromStorage();
    expect(offlineMode.value, isFalse);
    expect(useProxy.value, isFalse);
  });

  testWidgets('Settings changes accent immediately across mounted routes', (
    tester,
  ) async {
    const dynamicColorChannel = MethodChannel(
      'io.material.plugins/dynamic_color',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(dynamicColorChannel, (call) async {
      return call.method == 'getAccentColor' ? Colors.purple.toARGB32() : null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(dynamicColorChannel, null),
    );

    // Settings is the live route; the previous route stays mounted beneath it.
    const demoButton = ValueKey('demo-button');
    const demoSlider = ValueKey('demo-slider');
    await tester.pumpWidget(
      LokifyAccentTheme(
        builder: (context, light, dark) => MaterialApp(
          theme: light,
          darkTheme: dark,
          themeMode: ThemeMode.dark,
          themeAnimationDuration: Duration.zero,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  FilledButton(
                    key: demoButton,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (context) => const SettingsPage(),
                      ),
                    ),
                    child: const Text('Show settings'),
                  ),
                  Slider(key: demoSlider, value: .25, onChanged: (_) {}),
                ],
              ),
            ),
            bottomNavigationBar: NavigationBar(
              destinations: const [
                NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
                NavigationDestination(
                  icon: Icon(Icons.search),
                  label: 'Search',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    ThemeData behindSettings(Key key) =>
        Theme.of(tester.element(find.byKey(key, skipOffstage: false)));
    final initial = behindSettings(demoButton);
    await tester.tap(find.byKey(demoButton));
    await tester.pumpAndSettle();

    for (final index in [0, 3, 7]) {
      await tester.tap(find.text('Accent color'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('accent-option-$index')));
      await tester.pumpAndSettle();

      final live = behindSettings(demoButton);
      expect(live.colorScheme.primary, isNot(initial.colorScheme.primary));
      expect(
        behindSettings(demoSlider).sliderTheme.activeTrackColor,
        live.colorScheme.primary,
      );
      expect(
        live.navigationBarTheme.indicatorColor,
        live.colorScheme.primaryContainer.withValues(alpha: .88),
      );
      expect(live.tabBarTheme.labelColor, live.colorScheme.primary);
      expect(
        tester
            .widget<Switch>(find.byKey(const ValueKey('lokify-dynamic-accent')))
            .value,
        isFalse,
      );

      final toggle = find.byKey(const ValueKey('lokify-dynamic-accent'));
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        behindSettings(demoButton).colorScheme.primary,
        initial.colorScheme.primary,
      );
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        behindSettings(demoButton).colorScheme.primary,
        live.colorScheme.primary,
      );
      await tester.ensureVisible(find.text('Accent color'));
    }

    // Yield for actual IO, then pump completion in the widget zone.
    var flushed = false;
    await tester.runAsync(() async {
      unawaited(Hive.box('settings').flush().then((_) => flushed = true));
    });
    for (var attempt = 0; attempt < 100 && !flushed; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(flushed, isTrue);
    expect(
      Hive.box('settings').get('accentColor'),
      lokifyAccent.value.color.toARGB32(),
    );
    expect(Hive.box('settings').get('useSystemColor'), false);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
  });
}
