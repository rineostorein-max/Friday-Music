import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/widgets/home_playback_tint.dart';

void main() {
  testWidgets(
    'the home tint fades halfway down and stops when playback pauses',
    (tester) async {
      Future<void> render({required bool active}) => tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: HomePlaybackTint(artwork: null, active: active),
        ),
      );
      LinearGradient gradient() =>
          (tester
                          .widget<AnimatedContainer>(
                            find.byKey(
                              const ValueKey('home-playback-gradient'),
                            ),
                          )
                          .decoration!
                      as BoxDecoration)
                  .gradient!
              as LinearGradient;
      await render(active: true);
      await tester.pumpAndSettle();
      expect(gradient().stops, [0, .56]);
      expect(gradient().colors.first, isNot(gradient().colors.last));
      await render(active: false);
      await tester.pumpAndSettle();
      expect(gradient().colors.first, gradient().colors.last);
    },
  );
}
