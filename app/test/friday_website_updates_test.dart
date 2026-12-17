import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/services/friday_website_updates.dart';
import 'package:musify/widgets/developer_profile.dart';
import 'package:url_launcher/url_launcher.dart';

const sample = {
  'versionCode': 224,
  'versionName': '14.1.4',
  'releaseNotes': '',
  'apkUrl': 'https://example.com/Friday-Music.apk',
};

MockClient metadata(Map<String, Object> data, {int status = 200}) =>
    MockClient((request) async {
      expect(request.url, fridayUpdateManifest);
      expect(request.followRedirects, isFalse);
      return http.Response.bytes(utf8.encode(jsonEncode(data)), status);
    });

void main() {
  test('16.0.1 manifest is offered to 16.0.0 but not to 16.0.1', () async {
    final client = metadata({
      'versionCode': 1601,
      'versionName': '16.0.1',
      'releaseNotes': 'Faster startup and continuous Search.',
      'apkUrl':
          'https://github.com/rineostorein-max/Friday-Music/releases/'
          'download/v16.0.1/Friday-Music.apk',
    });
    final update = await loadFridayWebsiteUpdate(client, 1600);
    expect(update?.versionCode, 1601);
    expect(update?.versionName, '16.0.1');
    expect(await loadFridayWebsiteUpdate(client, 1601), isNull);
  });

  test(
    'same or older installed build is never prompted to download again',
    () async {
      final client = metadata(sample);
      expect(await loadFridayWebsiteUpdate(client, 224), isNull);
      expect(await loadFridayWebsiteUpdate(client, 1420), isNull);
      final current = metadata({
        ...sample,
        'versionCode': 1420,
        'versionName': '14.2.0',
      });
      expect(await loadFridayWebsiteUpdate(current, 1420), isNull);
    },
  );

  test(
    'uses Android build code and defaults to English for empty notes',
    () async {
      final release = await loadFridayWebsiteUpdate(metadata(sample), 223);
      expect(release?.versionName, '14.1.4');
      expect(release?.versionCode, 224);
      expect(release?.releaseNotes, fridayDefaultReleaseNotes);
    },
  );

  test('legacy Malayalam release notes use the English fallback', () async {
    final client = metadata({
      ...sample,
      'versionCode': 1421,
      'versionName': '14.2.1',
      'releaseNotes': 'പുതിയ ഫീച്ചറുകൾ',
    });
    expect(
      (await loadFridayWebsiteUpdate(client, 1420))?.releaseNotes,
      fridayDefaultReleaseNotes,
    );
  });

  test(
    'silently ignores offline, non-200, insecure URLs, or broken JSON',
    () async {
      final offline = MockClient(
        (_) async => throw http.ClientException('offline'),
      );
      final broken = MockClient((_) async => http.Response('<html>', 200));
      final insecure = metadata({
        ...sample,
        'apkUrl': 'http://example.com/Friday-Music.apk',
      });
      for (final client in [
        offline,
        broken,
        insecure,
        metadata(sample, status: 404),
      ]) {
        expect(await loadFridayWebsiteUpdate(client, 223), isNull);
      }
    },
  );

  test('source ZIP is never offered as an APK update', () async {
    final client = metadata({
      ...sample,
      'apkUrl': 'https://example.com/Friday-Music-source.zip',
    });
    expect(await loadFridayWebsiteUpdate(client, 223), isNull);
  });

  testWidgets('pending update bell reopens the dialog after No Thanks', (
    tester,
  ) async {
    fridayPendingUpdate.value = null;
    addTearDown(() => fridayPendingUpdate.value = null);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: HomeUpdateButton(fallback: HomeDeveloperButton())),
      ),
    );
    expect(find.byTooltip('Update available'), findsNothing);
    expect(find.byTooltip('Developer information'), findsOneWidget);
    fridayPendingUpdate.value = const FridayWebsiteRelease(
      '14.2.3',
      'Bug fixes',
    );
    await tester.pump();
    expect(find.byTooltip('Developer information'), findsNothing);
    await tester.tap(find.byTooltip('Update available'));
    await tester.pumpAndSettle();
    expect(find.text('Update Available (v14.2.3)'), findsOneWidget);
    await tester.tap(find.text('No Thanks'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Update available'));
    await tester.pumpAndSettle();
    expect(find.text('Bug fixes'), findsOneWidget);
    await tester.tap(find.text('No Thanks'));
    await tester.pumpAndSettle();
    fridayPendingUpdate.value = null;
    await tester.pump();
    expect(find.byTooltip('Update available'), findsNothing);
    expect(find.byTooltip('Developer information'), findsOneWidget);
  });

  testWidgets('No Thanks dismisses; Update opens the website download flow', (
    tester,
  ) async {
    final opened = <(Uri, LaunchMode)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: TextButton(
                onPressed: () => showFridayWebsiteUpdateDialog(
                  context,
                  const FridayWebsiteRelease('14.1.4', 'What changed'),
                  openWebsite: (uri, mode) async {
                    opened.add((uri, mode));
                    return true;
                  },
                ),
                child: const Text('Open dialog'),
              ),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('Open dialog'));
    await tester.pumpAndSettle();
    expect(find.text('Update Available (v14.1.4)'), findsOneWidget);
    expect(find.text('What changed'), findsOneWidget);
    await tester.tap(find.text('No Thanks'));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.text('Open dialog'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(opened, [
      (fridayUpdateDownloadPage, LaunchMode.externalApplication),
    ]);
    expect(fridayUpdateWebsite.hasQuery, isFalse);
    expect(fridayUpdateDownloadPage.queryParameters['auto_download'], 'true');
  });
}
