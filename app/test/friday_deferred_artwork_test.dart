import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musify/widgets/friday_deferred_artwork.dart';

void main() {
  testWidgets('metadata paints before artwork; sliver cache does not fetch', (
    tester,
  ) async {
    final artworkRequests = <int>[];
    final builtRows = <int>{};
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            height: 100,
            child: ListView.builder(
              controller: controller,
              cacheExtent: 400,
              itemExtent: 100,
              itemCount: 10,
              itemBuilder: (_, index) {
                builtRows.add(index);
                return Row(
                  children: [
                    SizedBox.square(
                      dimension: 50,
                      child: FridayDeferredArtwork(
                        placeholder: const ColoredBox(color: Color(0xff333333)),
                        builder: (_) {
                          artworkRequests.add(index);
                          return Text('Artwork $index');
                        },
                      ),
                    ),
                    Text('Song $index'),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );

    expect(find.text('Song 0').hitTestable(), findsOneWidget);
    expect(artworkRequests, isEmpty);
    await tester.pump();
    expect(artworkRequests, [0]);
    expect(builtRows, contains(1)); // built for cache extent, not painted
    expect(find.text('Artwork 1'), findsNothing);
    controller.jumpTo(100);
    await tester.pump();
    await tester.pump();
    expect(artworkRequests, contains(1));
    expect(artworkRequests, isNot(contains(2)));
  });

  testWidgets('a fast scroll discards delayed artwork before starting it', (
    tester,
  ) async {
    var artworkRequests = 0;
    final tile = Directionality(
      textDirection: TextDirection.ltr,
      child: FridayDeferredArtwork(
        placeholder: const Text('Song metadata'),
        revealDelay: const Duration(milliseconds: 120),
        builder: (_) {
          artworkRequests++;
          return const Text('Cover');
        },
      ),
    );

    await tester.pumpWidget(tile);
    expect(find.text('Song metadata'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 80));
    expect(artworkRequests, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 120));
    expect(artworkRequests, 0);

    await tester.pumpWidget(tile);
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('Cover'), findsOneWidget);
  });
}
