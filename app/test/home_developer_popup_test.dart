import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/constants/version.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/widgets/developer_credit_badge.dart';
import 'package:musify/widgets/developer_profile.dart';

void main() {
  test(
    'artist refresh deduplicates credits and favors undisplayed performers',
    () {
      final songs = [
        {'ytid': '11111111111', 'artist': 'Singer One · Singer Two'},
        {'ytid': '22222222222', 'artist': 'Singer One - Topic'},
        {'ytid': '33333333333', 'artist': 'Singer Three'},
        {'ytid': '44444444444', 'artist': 'Various Artists'},
      ];
      final first = rankDiscoveryArtists(songs);
      expect(first.map((artist) => artist.$1), [
        'Singer One',
        'Singer Two',
        'Singer Three',
      ]);
      final second = rankDiscoveryArtists(
        songs,
        previous: {'singerone', 'singertwo'},
      );
      expect(second.first.$1, 'Singer Three');
      expect(second.first.$2['ytid'], '33333333333');
    },
  );

  testWidgets(
    'developer popup uses the shared card, real blur, X and outside dismissal',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              title: const Text('Friday Music'),
              leading: const ExcludeSemantics(child: SizedBox(width: 56)),
              actions: const [
                SizedBox(width: 56, child: HomeDeveloperButton()),
              ],
              centerTitle: true,
            ),
          ),
        ),
      );
      expect(
        tester.getCenter(find.text('Friday Music')).dx,
        tester.getCenter(find.byType(AppBar)).dx,
      );
      await tester.tap(find.byTooltip('Developer information'));
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.byType(LokifyDeveloperProfile), findsOneWidget);
      expect(find.text('Abdul Samad'), findsOneWidget);
      expect(find.text('Developer'), findsOneWidget);
      expect(find.text('Special Thanks'), findsNothing);
      final mark = tester.widget<DeveloperCreditBadge>(
        find.byType(DeveloperCreditBadge),
      );
      expect(mark.gold, isFalse);
      expect(mark.size, 29);
      expect(find.text('Version $appVersion'), findsOneWidget);
      final popup = find.byType(LokifyDeveloperProfile);
      final heading = find.descendant(
        of: popup,
        matching: find.text('Friday Music'),
      );
      final version = find.text('Version $appVersion');
      final close = find.byIcon(Icons.close_rounded);
      final card = find.descendant(of: popup, matching: find.byType(Card));
      final bounds = tester.getRect(popup);
      expect(tester.getCenter(heading).dx, closeTo(bounds.center.dx, 0.5));
      expect(tester.getCenter(version).dx, closeTo(bounds.center.dx, 0.5));
      expect(tester.getTopLeft(heading).dy - bounds.top, lessThan(14));
      expect(
        tester.getCenter(close).dy,
        closeTo(tester.getCenter(heading).dy, 8),
      );
      expect(
        tester.getTopLeft(close).dx,
        greaterThan(tester.getTopRight(heading).dx),
      );
      expect(
        tester.getTopLeft(card).dy - tester.getBottomLeft(version).dy,
        lessThan(18),
      );

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(LokifyDeveloperProfile), findsNothing);
      await tester.tap(find.byTooltip('Developer information'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byType(LokifyDeveloperProfile), findsNothing);
    },
  );
}
