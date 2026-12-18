import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/localization/app_localizations.dart';
import 'package:musify/main.dart' show audioHandler;
import 'package:musify/screens/bottom_navigation_page.dart';
import 'package:musify/screens/search_page.dart';
import 'package:musify/services/audio_service.dart';
import 'package:musify/widgets/bottom_tab_scope.dart';

const _searchSong = {
  'ytid': 'test-song',
  'title': 'Fixture melody',
  'artist': 'Fixture artist',
};

class _NavAudio extends BaseAudioHandler implements MusifyAudioHandler {
  String? selectedId;

  @override
  Future<void> playSelectedTrack(Map song, {required bool replaceQueue}) async {
    selectedId = song['ytid'] as String;
  }

  @override
  Future<void> skipToNext({bool playWhenReady = true}) async {}

  @override
  Future<void> skipToPrevious({bool playWhenReady = true}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Panel extends StatefulWidget {
  const _Panel(this.branch);
  final int branch;

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  final controller = ScrollController();
  BottomTabScrolls? _scrolls;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scrolls = BottomTabScope.maybeOf(context)?.scrolls;
    if (!identical(scrolls, _scrolls)) {
      _scrolls?.unregister(widget.branch, controller);
      _scrolls = scrolls;
      scrolls?.register(widget.branch, controller);
    }
  }

  @override
  void dispose() {
    _scrolls?.unregister(widget.branch, controller);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView.builder(
    key: ValueKey('tab-${widget.branch}'),
    controller: controller,
    itemExtent: 58,
    itemCount: 100,
    itemBuilder: (_, index) => ListTile(title: Text('Item $index')),
  );
}

GoRouter _testRouter({required bool realSearch}) {
  final keys = List.generate(4, (_) => GlobalKey<NavigatorState>());
  const paths = ['/home', '/search', '/library', '/settings'];
  return GoRouter(
    initialLocation: '/home',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) =>
            BottomNavigationPage(branchNavigatorKeys: keys, child: shell),
        branches: [
          for (var index = 0; index < paths.length; index++)
            StatefulShellBranch(
              navigatorKey: keys[index],
              routes: [
                GoRoute(
                  path: paths[index],
                  builder: (_, _) => realSearch && index == 1
                      ? SearchPage(loadSongs: (_) async => [_searchSong])
                      : _Panel(index),
                  routes: [
                    GoRoute(
                      path: 'nested',
                      builder: (_, _) => Text('Nested $index'),
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    ],
  );
}

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('friday-nav');
    Hive.init(temp.path);
    await Hive.openBox('settings');
    await Hive.openBox('user');
    await Hive.openBox('userNoBackup');
    audioHandler = _NavAudio();
  });

  tearDown(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  Future<GoRouter> mount(WidgetTester tester, {bool realSearch = false}) async {
    tester.view.physicalSize = const Size(390, 810);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = _testRouter(realSearch: realSearch);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  Finder tab(int index) => find.byType(NavigationDestination).at(index);
  Finder panel(int index) => find.byKey(ValueKey('tab-$index'));
  ScrollPosition position(WidgetTester tester, int index) => tester
      .state<ScrollableState>(
        find.descendant(of: panel(index), matching: find.byType(Scrollable)),
      )
      .position;

  testWidgets('single switch is immediate and retains each tab position', (
    tester,
  ) async {
    await mount(tester);
    position(tester, 0).jumpTo(410);
    await tester.pump();
    await tester.tap(tab(1));
    await tester.pump();
    expect(panel(1), findsOneWidget);
    position(tester, 1).jumpTo(510);
    await tester.pump();
    await tester.tap(tab(0));
    await tester.pump();
    expect(position(tester, 0).pixels, 410);
    await tester.tap(tab(1));
    await tester.pump();
    expect(position(tester, 1).pixels, 510);
  });

  for (final index in [0, 1]) {
    testWidgets('active tab $index scrolls on one tap without reloading', (
      tester,
    ) async {
      await mount(tester);
      if (index != 0) {
        await tester.tap(tab(index));
        await tester.pumpAndSettle();
      }
      final current = position(tester, index)..jumpTo(480);
      await tester.pump();
      await tester.tap(tab(index));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(current.pixels, inExclusiveRange(0, 480));
      await tester.pumpAndSettle();
      expect(current.pixels, 0);
      await tester.tap(tab(index));
      await tester.pump(const Duration(milliseconds: 80));
      expect(current.isScrollingNotifier.value, false);
      expect(current.pixels, 0);
    });
  }

  testWidgets('Search opens its keyboard only from the input field', (
    tester,
  ) async {
    await mount(tester, realSearch: true);
    await tester.tap(tab(1));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    final input = tester.widget<TextField>(field);
    expect(find.text('Search songs'), findsOneWidget);
    expect(input.focusNode!.hasFocus, false);
    expect(tester.testTextInput.isVisible, false);

    await tester.tap(tab(1));
    await tester.pumpAndSettle();
    expect(input.focusNode!.hasFocus, false);
    expect(tester.testTextInput.isVisible, false);

    await tester.tap(field);
    await tester.pump();
    expect(input.focusNode!.hasFocus, true);
    expect(tester.testTextInput.isVisible, true);
    await tester.enterText(field, 'Melody');
    await tester.pump();
    // InputDecorator retains the hint widget for layout as it fades out.
    final hintOpacity = tester.widget<AnimatedOpacity>(
      find
          .ancestor(
            of: find.text('Search songs'),
            matching: find.byType(AnimatedOpacity),
          )
          .first,
    );
    expect(hintOpacity.opacity, 0);
    expect(find.text('Melody'), findsOneWidget);

    await tester.tap(tab(0));
    await tester.pump();
    expect(input.focusNode!.hasFocus, false);
    await tester.tap(tab(1));
    await tester.pump();
    expect(input.focusNode!.hasFocus, false);
    expect(tester.testTextInput.isVisible, false);

    await tester.tap(find.byTooltip('Clear text'));
    await tester.pumpAndSettle();
    expect(find.text('Search songs'), findsOneWidget);
    expect(input.focusNode!.hasFocus, false);
    expect(tester.testTextInput.isVisible, false);
  });

  testWidgets('returning from a Search song never restores keyboard focus', (
    tester,
  ) async {
    await mount(tester, realSearch: true);
    await tester.tap(tab(1));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.tap(field);
    await tester.enterText(field, 'Melody');
    final input = tester.widget<TextField>(field);
    // Re-arm the debounce in real time so Hive history writes complete
    // outside the widget test's fake clock.
    await tester.runAsync(() async {
      input.onChanged!('Melody');
      await Future<void>.delayed(const Duration(milliseconds: 350));
      await Hive.box('user').flush();
      await Hive.box('userNoBackup').flush();
    });
    await tester.pumpAndSettle();
    expect(input.focusNode!.hasFocus, true);
    expect(tester.testTextInput.isVisible, true);

    // Tap a result while the input still owns focus, without submitting.
    for (final swipe in [false, true]) {
      await tester.tap(find.text('Fixture melody'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Now playing'), findsOneWidget);
      expect((audioHandler as _NavAudio).selectedId, 'test-song');
      if (swipe) {
        await tester.drag(find.text('Now playing'), const Offset(0, 70));
      } else {
        await tester.tap(find.byKey(const ValueKey('lokify-player-back')));
      }
      await tester.pumpAndSettle();
      expect(find.text('Fixture melody'), findsOneWidget);
      expect(find.text('Melody'), findsOneWidget);
      expect(input.focusNode!.hasFocus, false);
      expect(tester.testTextInput.isVisible, false);
      await tester.tap(field);
      await tester.pump();
      expect(tester.testTextInput.isVisible, true);
    }
    // Let the SongBar title's delayed marquee check finish after teardown.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Settings detail stays after one tap and resets on the second', (
    tester,
  ) async {
    final router = await mount(tester);
    await tester.tap(tab(3));
    await tester.pumpAndSettle();
    position(tester, 3).jumpTo(340);
    await tester.pump();
    unawaited(router.push<void>('/settings/nested'));
    await tester.pumpAndSettle();
    expect(find.text('Nested 3'), findsOneWidget);
    await tester.tap(tab(3));
    await tester.pump(const Duration(milliseconds: 99));
    expect(find.text('Nested 3'), findsOneWidget);
    await tester.tap(tab(3));
    await tester.pumpAndSettle();
    expect(find.text('Nested 3'), findsNothing);
    expect(position(tester, 3).pixels, 340);
  });
}
