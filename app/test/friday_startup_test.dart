import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/constants/app_brand.dart';
import 'package:musify/widgets/friday_startup.dart';

void main() {
  testWidgets('logo and title do not shift when Android insets update', (
    tester,
  ) async {
    const logo = ValueKey('friday-startup-logo');
    Future<void> renderWith(EdgeInsets insets) => tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(padding: insets, viewPadding: insets),
        child: const FridayStartupScreen(),
      ),
    );
    await renderWith(EdgeInsets.zero);
    final logoAt = tester.getCenter(find.byKey(logo));
    expect(tester.getSize(find.byKey(logo)), const Size(288, 288));
    final labelAt = tester.getCenter(find.text(appDisplayName));
    await renderWith(const EdgeInsets.only(top: 36, bottom: 26));
    expect(tester.getCenter(find.byKey(logo)), logoAt);
    expect(tester.getSize(find.byKey(logo)), const Size(288, 288));
    expect(tester.getCenter(find.text(appDisplayName)), labelAt);
  });

  testWidgets('shows a centered brand with name below, then enters the app', (
    tester,
  ) async {
    final pending = Completer<void>();
    var starts = 0;
    await tester.pumpWidget(
      FridayStartupGate(
        initialize: () {
          starts++;
          return pending.future;
        },
        app: const Directionality(
          textDirection: TextDirection.ltr,
          child: Text('Ready'),
        ),
      ),
    );
    expect(starts, 1);
    final logo = find.byKey(const ValueKey('friday-startup-logo'));
    final name = find.text(appDisplayName);
    expect(logo, findsOneWidget);
    expect(name, findsOneWidget);
    expect(tester.getCenter(logo).dx, tester.getCenter(name).dx);
    expect(
      tester.getTopLeft(name).dy,
      greaterThan(tester.getBottomLeft(logo).dy),
    );

    pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('Ready'), findsOneWidget);
    expect(logo, findsNothing);
  });

  testWidgets(
    'real Home stays mounted, untappable, and reveals as soon as ready',
    (tester) async {
      final ready = Completer<void>();
      var preparations = 0;
      var homeCreations = 0;
      var taps = 0;
      const logo = ValueKey('friday-startup-logo');
      const button = ValueKey('real-home-button');
      await tester.pumpWidget(
        FridayStartupGate(
          initialize: () async {},
          waitForHome: true,
          app: _PreparingHome(
            onCreate: () => homeCreations++,
            onTap: () => taps++,
            prepare: (_) {
              preparations++;
              return ready.future;
            },
          ),
        ),
      );
      await tester.pump();
      expect(homeCreations, 1);
      expect(preparations, 1);
      expect(find.byKey(logo), findsOneWidget);
      expect(find.byKey(button).hitTestable(), findsNothing);
      ready.complete();
      await tester.pump();
      await tester.pump();

      expect(find.byKey(logo), findsNothing);
      expect(homeCreations, 1);
      expect(preparations, 1);
      await tester.tap(find.byKey(button));
      expect(taps, 1);
    },
  );

  testWidgets('timeout applies only to optional preparation', (tester) async {
    final mandatory = Completer<void>();
    final ready = Completer<void>();
    bool Function()? stillWaiting;
    const logo = ValueKey('friday-startup-logo');
    var homeCreations = 0;
    await tester.pumpWidget(
      FridayStartupGate(
        initialize: () => mandatory.future,
        app: _PreparingHome(
          onCreate: () => homeCreations++,
          onTap: () {},
          prepare: (active) {
            stillWaiting = active;
            return ready.future;
          },
        ),
        waitForHome: true,
      ),
    );

    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(logo), findsOneWidget);
    expect(homeCreations, 0);
    mandatory.complete();
    await tester.pump();
    await tester.pump();
    expect(stillWaiting!(), isTrue);
    await tester.pump(const Duration(milliseconds: 2999));
    expect(find.byKey(logo), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));

    expect(find.byKey(logo), findsNothing);
    expect(stillWaiting!(), isFalse);
    expect(homeCreations, 1);
    ready.complete();
    await tester.pump();
    expect(homeCreations, 1);
  });

  testWidgets('a warmup exception reveals Home rather than breaking launch', (
    tester,
  ) async {
    await tester.pumpWidget(
      FridayStartupGate(
        initialize: () async {},
        waitForHome: true,
        app: _PreparingHome(
          onCreate: () {},
          onTap: () {},
          prepare: (_) async => throw StateError('Network unavailable'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('friday-startup-logo')), findsNothing);
    expect(
      find.byKey(const ValueKey('real-home-button')).hitTestable(),
      findsOneWidget,
    );
  });
}

class _PreparingHome extends StatefulWidget {
  const _PreparingHome({
    required this.onCreate,
    required this.onTap,
    required this.prepare,
  });

  final VoidCallback onCreate;
  final VoidCallback onTap;
  final FridayHomePreparation prepare;

  @override
  State<_PreparingHome> createState() => _PreparingHomeState();
}

class _PreparingHomeState extends State<_PreparingHome> {
  @override
  void initState() {
    super.initState();
    widget.onCreate();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    FridayStartupWarmupScope.maybeOf(context)?.prepare(widget.prepare);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    key: const ValueKey('real-home-button'),
    behavior: HitTestBehavior.opaque,
    onTap: widget.onTap,
    child: const SizedBox.expand(),
  );
}
