import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musify/widgets/friday_editorial_header.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('Editorial header fits a narrow phone in ${brightness.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 640),
                textScaler: TextScaler.linear(1.8),
              ),
              child: const SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: FridayEditorialHeader(
                  eyebrow: 'YOUR COLLECTION',
                  title: 'Make it yours',
                  description: 'Favorites, downloads and playlists in one place.',
                  icon: Icons.library_music_rounded,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Make it yours'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
