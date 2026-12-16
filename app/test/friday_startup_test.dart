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
    final labelAt = tester.getCenter(find.text(appDisplayName));
    await renderWith(const EdgeInsets.only(top: 36, bottom: 26));
    expect(tester.getCenter(find.byKey(logo)), logoAt);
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
}
