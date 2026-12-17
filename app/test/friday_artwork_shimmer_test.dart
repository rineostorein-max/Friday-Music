import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musify/widgets/friday_artwork_shimmer.dart';

void main() {
  Widget buildPlaceholder({bool disableAnimations = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: const Center(
        child: SizedBox.square(
          dimension: 80,
          child: FridayArtworkShimmer(borderRadius: 10),
        ),
      ),
    ),
  );

  testWidgets(
    'artwork placeholder animates once, then stops scheduling frames',
    (tester) async {
      await tester.pumpWidget(buildPlaceholder());
      expect(find.byType(TweenAnimationBuilder<double>), findsOneWidget);
      final placeholder = find.byType(FridayArtworkShimmer);
      expect(tester.getSize(placeholder), const Size.square(80));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.getSize(placeholder), const Size.square(80));
    },
  );

  testWidgets('artwork placeholder respects reduced motion', (tester) async {
    await tester.pumpWidget(buildPlaceholder(disableAnimations: true));
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    expect(
      tester.getSize(find.byType(FridayArtworkShimmer)),
      const Size.square(80),
    );
  });
}
