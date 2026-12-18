import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musify/screens/now_playing_page.dart';
import 'package:musify/widgets/player_vertical_swipe.dart';

void main() {
  testWidgets('slow swipes expand and minimize without changing tabs', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: const Text('Current tab'),
          bottomNavigationBar: Builder(
            builder: (context) => PlayerVerticalSwipe(
              up: true,
              onSwipe: () => showNowPlaying(
                context,
                pageBuilder: (context) => Scaffold(
                  body: Column(
                    children: [
                      PlayerVerticalSwipe(
                        up: false,
                        onSwipe: () => Navigator.of(context).maybePop(),
                        child: const SizedBox(
                          height: 64,
                          width: 400,
                          child: Center(child: Text('Now playing header')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              child: const SizedBox(
                height: 72,
                child: Center(child: Text('Mini player')),
              ),
            ),
          ),
        ),
      ),
    );
    final mini = find.text('Mini player');
    final full = find.text('Now playing header');
    await tester.drag(mini, const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(full, findsNothing);

    await tester.timedDrag(
      mini,
      const Offset(0, -65),
      const Duration(milliseconds: 800),
    );
    await tester.pumpAndSettle();
    expect(full, findsOneWidget);
    expect(mini, findsNothing);

    await tester.drag(full, const Offset(70, 0));
    await tester.pumpAndSettle();
    expect(full, findsOneWidget);

    await tester.timedDrag(
      full,
      const Offset(0, 65),
      const Duration(milliseconds: 800),
    );
    await tester.pumpAndSettle();
    expect(full, findsNothing);
    expect(mini, findsOneWidget);
    expect(find.text('Current tab'), findsOneWidget);

    await tester.drag(mini, const Offset(0, -65));
    await tester.pumpAndSettle();
    expect(full, findsOneWidget);
  });

  testWidgets('track selection presents one player above the entire shell', (
    tester,
  ) async {
    final rootKey = GlobalKey<NavigatorState>();
    final tabKey = GlobalKey<NavigatorState>();
    var starts = 0;

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: rootKey,
        home: Scaffold(
          bottomNavigationBar: const Text('Bottom tabs'),
          body: Navigator(
            key: tabKey,
            onGenerateRoute: (settings) => MaterialPageRoute<void>(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () {
                    starts++;
                    void showPlayer() => showNowPlaying(
                      context,
                      pageBuilder: (_) =>
                          const Scaffold(body: Text('Full-screen player')),
                    );
                    showPlayer();
                    showPlayer(); // A nested handler or rapid repeated tap.
                  },
                  child: const Text('Play selected track'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Play selected track'));
    await tester.pumpAndSettle();
    expect(starts, 1);
    expect(find.text('Full-screen player'), findsOneWidget);
    expect(find.text('Bottom tabs'), findsNothing);
    expect(tabKey.currentState!.canPop(), isFalse);
    expect(rootKey.currentState!.canPop(), isTrue);

    rootKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('Full-screen player'), findsNothing);
    expect(find.text('Bottom tabs'), findsOneWidget);
    expect(rootKey.currentState!.canPop(), isFalse);

    await tester.tap(find.text('Play selected track'));
    await tester.pumpAndSettle();
    expect(starts, 2);
    expect(find.text('Full-screen player'), findsOneWidget);
  });
}
