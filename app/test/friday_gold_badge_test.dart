import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/widgets/developer_credit_badge.dart';

void main() {
  testWidgets('gold badge paints yellow-gold rather than orange', (
    tester,
  ) async {
    const key = ValueKey('painted-credit');
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: DeveloperCreditBadge(gold: true, size: 44),
          ),
        ),
      ),
    );
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(key),
    );
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage();
      try {
        return await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      } finally {
        image.dispose();
      }
    });
    expect(bytes, isNotNull);
    for (final p in [(18, 14), (27, 29), (22, 32)]) {
      final i = (p.$2 * 44 + p.$1) * 4;
      final rgb = Color.fromARGB(
        bytes!.getUint8(i + 3),
        bytes.getUint8(i),
        bytes.getUint8(i + 1),
        bytes.getUint8(i + 2),
      );
      final shade = HSVColor.fromColor(rgb);
      expect(rgb.a, 1);
      expect(shade.hue, inInclusiveRange(43.0, 61.0));
      expect(shade.saturation, greaterThan(.2));
    }
  });
}
