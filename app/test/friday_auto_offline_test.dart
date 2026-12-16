import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/localization/app_localizations.dart';
import 'package:musify/main.dart' show audioHandler;
import 'package:musify/models/position_data.dart';
import 'package:musify/screens/home_page.dart';
import 'package:musify/screens/search_page.dart';
import 'package:musify/screens/user_songs_page.dart';
import 'package:musify/services/audio_service.dart';
import 'package:musify/services/auto_offline_monitor.dart';
import 'package:musify/services/router_service.dart';
import 'package:musify/services/settings_manager.dart' show offlineMode;
import 'package:musify/theme/app_themes.dart';
import 'package:musify/widgets/liquid_glass.dart';

class _IdleHandler extends BaseAudioHandler implements MusifyAudioHandler {
  @override
  Future<void> skipToNext({bool playWhenReady = true}) async {}

  @override
  Future<void> skipToPrevious({bool playWhenReady = true}) async {}

  @override
  bool get canSkipToNext => false;
  @override
  bool get hasPrevious => false;
  @override
  Stream<PositionData> get positionDataStream => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('lost adapter goes offline before slow validation completes', (
    tester,
  ) async {
    const tick = Duration(seconds: 1);
    final mode = ValueNotifier(false);
    var links = {'wifi'};
    final validator = Completer<bool>();
    final monitor = AutoOfflineMonitor(
      mode: mode,
      sampleInterval: tick,
      readLinks: () async => links,
      checkInternet: () async => links.isEmpty ? validator.future : true,
    );
    monitor.start();
    await tester.pump();
    expect(mode.value, isFalse);
    links = {};
    await tester.pump(tick);
    expect(mode.value, isTrue);
    validator.complete(false);
    await tester.pump();
    links = {'mobile'};
    await tester.pump(tick);
    expect(mode.value, isFalse);
    monitor.pause();
    mode.dispose();
  });

  testWidgets('checks reachability even when Wi-Fi stays connected', (
    tester,
  ) async {
    const tick = Duration(seconds: 1);
    final mode = ValueNotifier(false);
    var reachable = true;
    final monitor = AutoOfflineMonitor(
      mode: mode,
      sampleInterval: tick,
      onlineRecheck: Duration.zero,
      offlineRecheck: Duration.zero,
      readLinks: () async => {'wifi'},
      checkInternet: () async => reachable,
    );
    monitor.start();
    await tester.pump();
    reachable = false;
    await tester.pump(tick);
    expect(mode.value, isFalse);
    await tester.pump(tick);
    expect(mode.value, isTrue);
    reachable = true;
    await tester.pump(tick);
    expect(mode.value, isFalse);
    monitor.pause();
    mode.dispose();
  });

  testWidgets('working music requests outrank failed probe hosts', (
    tester,
  ) async {
    const tick = Duration(seconds: 1);
    final mode = ValueNotifier(false);
    var successfulMusic = false;
    var probes = 0;
    var links = {'wifi'};
    final monitor = AutoOfflineMonitor(
      mode: mode,
      onlineRecheck: Duration.zero,
      offlineRecheck: Duration.zero,
      readLinks: () async => links,
      checkInternet: () async {
        probes++;
        return false;
      },
      recentMusicSuccess: () => successfulMusic,
    );
    monitor.start();
    await tester.pump();
    expect(probes, 1);
    expect(mode.value, isFalse);
    successfulMusic = true;
    await tester.pump(tick);
    await tester.pump(tick);
    expect(probes, 1);
    expect(mode.value, isFalse);
    links = {};
    await tester.pump(tick);
    expect(mode.value, isTrue);
    links = {'mobile'};
    await tester.pump(tick);
    expect(mode.value, isFalse);
    monitor.pause();
    mode.dispose();
  });

  testWidgets('resume ignores an obsolete validation and starts a fresh one', (
    tester,
  ) async {
    final mode = ValueNotifier(false);
    final obsolete = Completer<bool>();
    var checks = 0;
    final monitor = AutoOfflineMonitor(
      mode: mode,
      readLinks: () async => {'wifi'},
      checkInternet: () async => ++checks == 1 ? obsolete.future : true,
    );
    monitor.start();
    await tester.pump();
    expect(checks, 1);
    monitor.pause();
    monitor.start();
    await tester.pump();
    expect(checks, 2);
    obsolete.complete(false);
    await tester.pump();
    expect(mode.value, isFalse);
    monitor.pause();
    await tester.pump(const Duration(seconds: 25));
    expect(checks, 2);
    mode.dispose();
  });

  testWidgets(
    'Search reroutes to offline Home and tabs remap on reconnection',
    (tester) async {
      final folder = await tester.runAsync(() async {
        final temp = Directory.systemTemp.createTempSync(
          'friday-offline-test-',
        );
        Hive.init(temp.path);
        for (final name in ['settings', 'user', 'userNoBackup', 'cache']) {
          await Hive.openBox<dynamic>(name);
        }
        return temp;
      });
      final router = NavigationManager().routerDelegate;
      addTearDown(() async {
        offlineMode.value = false;
        await Hive.close();
        folder?.deleteSync(recursive: true);
      });
      audioHandler = _IdleHandler();
      tester.view.physicalSize = const Size(360, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final config = NavigationManager.router;
      config.go('/search');
      await tester.pumpWidget(
        MaterialApp.router(
          theme: getAppTheme(
            ColorScheme.fromSeed(
              seedColor: Colors.blue,
              brightness: Brightness.dark,
            ),
            pureBlack: true,
          ),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: config,
        ),
      );
      await tester.pumpAndSettle();

      NavigationBar nav() =>
          tester.widget<NavigationBar>(find.byType(NavigationBar));
      List<String> labels() => [
        for (final item in nav().destinations)
          (item as NavigationDestination).label,
      ];

      expect(find.byType(SearchPage), findsOneWidget);
      final dock = find.byKey(const ValueKey('lokify-glass-dock'));
      expect(tester.widget<LiquidGlass>(dock).shadow, isFalse);
      expect(tester.widget<LiquidGlass>(dock).frosted, isTrue);
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold).first).extendBody,
        isTrue,
      );
      final page = tester.element(find.byType(SearchPage));
      expect(Theme.of(page).scaffoldBackgroundColor, Colors.black);
      expect(MediaQuery.paddingOf(page).bottom, greaterThanOrEqualTo(61));
      audioHandler.mediaItem.add(
        const MediaItem(id: 'dock-test', title: 'Dock test'),
      );
      await tester.pumpAndSettle();
      final mini = find.byKey(const ValueKey('lokify-mini-player-scale'));
      expect(mini, findsOneWidget);
      expect(tester.getRect(mini).bottom, lessThan(tester.getRect(dock).top));
      audioHandler.mediaItem.add(null);
      await tester.pumpAndSettle();
      expect(nav().selectedIndex, 1);
      expect(labels(), ['Home', 'Search', 'Library', 'Settings']);

      offlineMode.value = true;
      await tester.pumpAndSettle();
      expect(router.currentConfiguration.uri.path, '/home');
      expect(
        tester.widget<UserSongsPage>(find.byType(UserSongsPage)).page,
        'offline',
      );
      expect(labels(), ['Home', 'Library', 'Settings']);
      expect(nav().selectedIndex, 0);

      config.go('/search/artist/blocked');
      await tester.pumpAndSettle();
      expect(router.currentConfiguration.uri.path, '/home');

      await tester.tap(find.byType(NavigationDestination).at(1));
      await tester.pumpAndSettle();
      expect(router.currentConfiguration.uri.path, '/library');
      expect(nav().selectedIndex, 1);
      await tester.tap(find.byType(NavigationDestination).at(2));
      await tester.pumpAndSettle();
      expect(router.currentConfiguration.uri.path, '/settings');
      expect(nav().selectedIndex, 2);

      offlineMode.value = false;
      await tester.pumpAndSettle();
      expect(router.currentConfiguration.uri.path, '/settings');
      expect(labels(), ['Home', 'Search', 'Library', 'Settings']);
      expect(nav().selectedIndex, 3);
      await tester.tap(find.byType(NavigationDestination).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(HomePage), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 15));
    },
  );
}
