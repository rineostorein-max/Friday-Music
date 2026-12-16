import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:musify/services/lokify_release.dart';

Map<String, dynamic> release({String tag = 'v12.6.0'}) => {
  'tag_name': tag,
  'draft': false,
  'prerelease': false,
  'body': 'New lyrics',
  'assets': [
    {
      'name': 'Lokify.apk',
      'state': 'uploaded',
      'size': 34,
      'browser_download_url':
          'https://github.com/$lokifyReleaseRepo/releases/download/$tag/Lokify.apk',
    },
  ],
};

void main() {
  test(
    'offers only a newer, published stable Lokify release with an asset',
    () {
      final update = LokifyRelease.fromGitHub(release(), '12.5.0')!;
      expect(update.version, '12.6.0');
      expect(update.notes, 'New lyrics');
      expect(update.apk.host, 'github.com');
      expect(
        LokifyRelease.fromGitHub(release(tag: 'v12.10.0'), '12.9.1'),
        isNotNull,
      );
      for (final tag in [
        'v12.5.0',
        'v12.4.9',
        'v12.6.0-beta',
        '12.7.0',
        'v12',
      ]) {
        expect(LokifyRelease.fromGitHub(release(tag: tag), '12.5.0'), isNull);
      }
      for (final flag in ['draft', 'prerelease']) {
        expect(
          LokifyRelease.fromGitHub(release()..[flag] = true, '12.5.0'),
          isNull,
        );
      }
    },
  );

  test('does not offer missing, starter, empty or foreign APKs', () {
    for (final asset in [
      null,
      {'name': 'Lokify.apk', 'state': 'starter', 'size': 0},
      {
        'name': 'Lokify.apk',
        'state': 'uploaded',
        'size': 34,
        'browser_download_url': 'https://github.com/other/repo/releases/download/v12.6.0/Lokify.apk',
      },
    ]) {
      final data = release()..['assets'] = [asset];
      expect(LokifyRelease.fromGitHub(data, '12.5.0'), isNull);
    }
  });

  test(
    'fetches configured GitHub feed and handles unavailable releases',
    () async {
      final active = MockClient((request) async {
        expect(request.url.host, 'api.github.com');
        expect(request.url.path, '/repos/$lokifyReleaseRepo/releases/latest');
        return http.Response(jsonEncode(release()), 200);
      });
      addTearDown(active.close);
      expect(
        (await fetchLokifyRelease(active, installed: '12.5.0'))?.version,
        '12.6.0',
      );
      for (final status in [404, 403, 500]) {
        final missing = MockClient((_) async => http.Response('', status));
        addTearDown(missing.close);
        expect(await fetchLokifyRelease(missing, installed: '12.5.0'), isNull);
      }
    },
  );
}
