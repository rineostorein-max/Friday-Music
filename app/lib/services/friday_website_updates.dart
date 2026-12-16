import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:musify/widgets/glass_modal.dart';
import 'package:url_launcher/url_launcher.dart';

final fridayPendingUpdate = ValueNotifier<FridayWebsiteRelease?>(null);
bool _checkingForUpdate = false;
bool _showingUpdateDialog = false;

const _site = 'https://rineostorein-max.github.io/FridayMusicApp/';
final fridayUpdateManifest = Uri.parse('${_site}update.json');
final fridayUpdateWebsite = Uri.parse(_site);
final fridayUpdateDownloadPage = fridayUpdateWebsite.replace(
  queryParameters: const {'auto_download': 'true'},
);
const fridayDefaultReleaseNotes = 'Bug fixes and improvements.';
// Set by Android release packaging from the same versionCode written to the APK.
const fridayInstalledVersionCode = int.fromEnvironment(
  'FRIDAY_ANDROID_VERSION_CODE',
);

class FridayWebsiteRelease {
  const FridayWebsiteRelease(
    this.versionName,
    this.releaseNotes, {
    this.versionCode = 0,
  });

  final int versionCode;

  final String versionName;
  final String releaseNotes;
}

/// Returns no update for an unavailable site, invalid metadata, or the same
/// or an older Android build. The public version label is not used to compare.
Future<FridayWebsiteRelease?> loadFridayWebsiteUpdate(
  http.Client client,
  int installedVersionCode,
) async {
  if (installedVersionCode <= 0) return null;
  try {
    final request = http.Request('GET', fridayUpdateManifest)
      ..followRedirects = false
      ..headers['Cache-Control'] = 'no-cache';
    final response = await client
        .send(request)
        .timeout(const Duration(seconds: 6));
    if (response.statusCode != 200) return null;
    final body = <int>[];
    await for (final part in response.stream.timeout(
      const Duration(seconds: 6),
    )) {
      if (body.length + part.length > 32768) return null;
      body.addAll(part);
    }
    final data = jsonDecode(utf8.decode(body));
    if (data is! Map<String, dynamic>) return null;
    final code = data['versionCode'];
    final name = data['versionName'];
    final notes = data['releaseNotes'];
    final apkValue = data['apkUrl'];
    if (code is! int ||
        code <= installedVersionCode ||
        code > 2100000000 ||
        name is! String ||
        name.length > 48 ||
        !RegExp(r'^[0-9]+(?:\.[0-9]+){1,3}(?:-[0-9A-Za-z.-]+)?$')
            .hasMatch(name) ||
        apkValue is! String) {
      return null;
    }
    final apk = Uri.tryParse(apkValue);
    if (apk == null ||
        apk.scheme != 'https' ||
        apk.host.isEmpty ||
        !apk.path.toLowerCase().endsWith('.apk') ||
        apk.userInfo.isNotEmpty) {
      return null;
    }
    return FridayWebsiteRelease(
      name,
      notes is String &&
              notes.trim().isNotEmpty &&
              !RegExp(r'[\u0D00-\u0D7F]').hasMatch(notes)
          ? notes.trim()
          : fridayDefaultReleaseNotes,
      versionCode: code,
    );
  } on Exception {
    return null;
  }
}

Future<void> checkFridayWebsiteUpdate(
  BuildContext? Function() getContext,
) async {
  if (_checkingForUpdate || _showingUpdateDialog) return;
  _checkingForUpdate = true;
  final client = http.Client();
  FridayWebsiteRelease? release;
  try {
    release = await loadFridayWebsiteUpdate(
      client,
      fridayInstalledVersionCode,
    ).timeout(const Duration(seconds: 10));
  } on Exception {
    return;
  } finally {
    _checkingForUpdate = false;
    client.close();
  }
  if (release == null) return;
  fridayPendingUpdate.value = release;
  final context = getContext();
  if (context == null ||
      !context.mounted ||
      WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
    return;
  }
  await showFridayWebsiteUpdateDialog(context, release);
}

Future<void> showFridayWebsiteUpdateDialog(
  BuildContext context,
  FridayWebsiteRelease release, {
  Future<bool> Function(Uri, LaunchMode)? openWebsite,
}) async {
  if (_showingUpdateDialog) return;
  _showingUpdateDialog = true;
  try {
    await _showUpdateDialog(context, release, openWebsite: openWebsite);
  } finally {
    _showingUpdateDialog = false;
  }
}

Future<void> _showUpdateDialog(
  BuildContext context,
  FridayWebsiteRelease release, {
  Future<bool> Function(Uri, LaunchMode)? openWebsite,
}) async {
  final update = await showGlassDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Update Available (v${release.versionName})'),
      content: Text(release.releaseNotes),
      scrollable: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('No Thanks'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Update'),
        ),
      ],
    ),
  );
  if (update != true || !context.mounted) return;
  try {
    final opened =
        await (openWebsite ?? (url, mode) => launchUrl(url, mode: mode))(
          fridayUpdateDownloadPage,
          LaunchMode.externalApplication,
        );
    if (opened) return;
  } on Exception {
    // If no browser can open the page, offer an actionable URL instead.
  }
  if (context.mounted) {
    await showGlassDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Open the download page in your browser'),
        content: SelectableText(fridayUpdateDownloadPage.toString()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
