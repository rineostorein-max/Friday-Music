import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musify/widgets/now_playing/lyrics_share_picker.dart';

void main() {
  testWidgets('can select more than four lines and shares in lyric order', (
    tester,
  ) async {
    String? shared;
    await _openPicker(tester, (value) => shared = value);
    expect(
      tester
          .widget<FilledButton>(
            find.byWidgetPredicate((w) => w is FilledButton),
          )
          .onPressed,
      isNull,
    );

    for (final line in [2, 1, 3, 4, 5]) {
      final row = find.byKey(ValueKey('lyric-share-line-${line - 1}'));
      if (row.hitTestable().evaluate().isEmpty) {
        await tester.scrollUntilVisible(row, 80);
        await tester.pumpAndSettle();
      }
      expect(row.hitTestable(), findsOneWidget, reason: 'Line $line');
      await tester.tap(row);
      await tester.pumpAndSettle();
    }
    expect(find.text('5 of 12 selected'), findsOneWidget);
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(shared, 'Line 1\nLine 2\nLine 3\nLine 4\nLine 5\n\n— Test song');
  });

  testWidgets('select all includes off-screen lines and can be cleared', (
    tester,
  ) async {
    String? shared;
    await _openPicker(tester, (value) => shared = value);
    await tester.tap(find.text('Select all'));
    await tester.pumpAndSettle();
    expect(find.text('12 of 12 selected'), findsOneWidget);
    await tester.tap(find.text('Clear selection'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 12 selected'), findsOneWidget);

    await tester.tap(find.text('Select all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(
      shared,
      '${List.generate(12, (i) => 'Line ${i + 1}').join('\n')}\n\n— Test song',
    );
  });
}

Future<void> _openPicker(
  WidgetTester tester,
  ValueChanged<String?> onComplete,
) async {
  tester.view.physicalSize = const Size(420, 850);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => onComplete(
              await showLyricsSharePicker(
                context,
                lyrics: List.generate(12, (i) => 'Line ${i + 1}').join('\n\n'),
                credit: 'Test song',
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}
