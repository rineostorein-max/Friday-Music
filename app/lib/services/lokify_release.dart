import 'dart:convert';

import 'package:http/http.dart' as http;

/// Public Releases API. No credentials are shipped in the APK.
const lokifyReleaseRepo = 'rineostorein-max/Lokify-Android';
const lokifyReleaseAsset = 'Friday-Music.apk';

class LokifyRelease {
  const LokifyRelease(this.version, this.notes, this.apk);

  final String version;
  final String notes;
  final Uri apk;

  static final _version = RegExp(r'^[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}$');

  static LokifyRelease? fromGitHub(Object? data, String installed) {
    if (data is! Map<String, dynamic> ||
        data['draft'] != false ||
        data['prerelease'] != false) {
      return null;
    }
    final tag = data['tag_name'];
    if (tag is! String || !tag.startsWith('v')) return null;
    final version = tag.substring(1);
    if (!_version.hasMatch(version) ||
        !_version.hasMatch(installed) ||
        !_isNewer(version, installed)) {
      return null;
    }

    final assets = data['assets'];
    if (assets is! List) return null;
    final apk = [lokifyReleaseAsset, 'Lokify.apk']
        .map(
          (name) => Uri.https(
            'github.com',
            '/$lokifyReleaseRepo/releases/download/$tag/$name',
          ),
        )
        .where(
          (url) => assets.any(
            (asset) =>
                asset is Map &&
                asset['name'] == url.pathSegments.last &&
                asset['state'] == 'uploaded' &&
                asset['size'] is int &&
                (asset['size'] as int) > 0 &&
                asset['browser_download_url'] == url.toString(),
          ),
        )
        .firstOrNull;
    if (apk == null) return null;
    final rawNotes = data['body'];
    final notes = rawNotes is String ? rawNotes.trim() : '';
    return LokifyRelease(
      version,
      String.fromCharCodes(notes.runes.take(3000)),
      apk,
    );
  }

  static bool _isNewer(String candidate, String installed) {
    final candidateParts = candidate.split('.').map(int.parse).toList();
    final installedParts = installed.split('.').map(int.parse).toList();
    for (var i = 0; i < 3; i++) {
      if (candidateParts[i] != installedParts[i]) {
        return candidateParts[i] > installedParts[i];
      }
    }
    return false;
  }
}

Future<LokifyRelease?> fetchLokifyRelease(
  http.Client client, {
  required String installed,
  bool reportNetworkErrors = false,
}) async {
  final response = await client
      .get(
        Uri.https(
          'api.github.com',
          '/repos/$lokifyReleaseRepo/releases/latest',
        ),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'Cache-Control': 'no-cache',
        },
      )
      .timeout(const Duration(seconds: 8));
  if (response.statusCode != 200) {
    if (reportNetworkErrors) {
      throw http.ClientException('Release check: HTTP ${response.statusCode}');
    }
    return null;
  }
  return LokifyRelease.fromGitHub(
    jsonDecode(utf8.decode(response.bodyBytes)),
    installed,
  );
}
