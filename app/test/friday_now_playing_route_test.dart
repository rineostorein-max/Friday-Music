import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musify/screens/now_playing_page.dart';

void main() {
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
