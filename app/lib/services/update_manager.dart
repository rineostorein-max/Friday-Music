/*
 *     Copyright (C) 2026 Valeri Gokadze
 *
 *     Musify is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version.
 *
 *     Musify is distributed in the hope that it will be useful,
 *     but WITHOUT ANY WARRANTY; without even the implied warranty of
 *     MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 *     GNU General Public License for more details.
 *
 *     You should have received a copy of the GNU General Public License
 *     along with this program.  If not, see <https://www.gnu.org/licenses/>.
 *
 *
 *     For more information about Musify, including how to contribute,
 *     please visit: https://github.com/gokadzev/Musify
 */

import 'dart:convert';
import 'dart:io';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:musify/widgets/glass_modal.dart';
import 'package:musify/constants/app_brand.dart';
import 'package:musify/constants/version.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/main.dart';
import 'package:musify/services/lokify_release.dart';
import 'package:musify/services/router_service.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/utilities/platform_utils.dart';
import 'package:musify/utilities/url_launcher.dart';
import 'package:musify/widgets/auto_format_text.dart';

String get checkUrl => isAndroidPlatform
    ? 'https://raw.githubusercontent.com/rineostorein-max/Lokify/update/check.json'
    : 'https://raw.githubusercontent.com/gokadzev/Musify/update/check.json';
String get releasesUrl => isAndroidPlatform
    ? 'https://api.github.com/repos/rineostorein-max/Lokify/releases/latest'
    : 'https://api.github.com/repos/gokadzev/Musify/releases/latest';

DateTime? _lastLokifyCheck;
bool _checkingLokify = false;
String? _promptedLokifyVersion;

Future<void> checkAppUpdates({bool automatic = false}) async {
  if (isFdroidBuild || offlineMode.value) return;
  if (isAndroidPlatform) {
    await _checkLokifyAndroid(automatic: automatic);
    return;
  }

  try {
    final response = await http.get(Uri.parse(checkUrl));

    if (response.statusCode != 200) {
      logger.log(
        'Fetch update API (checkUrl) call returned status code ${response.statusCode}',
      );
      return;
    }

    final map = json.decode(response.body) as Map<String, dynamic>;
    announcementURL.value = map['announcementurl'];
    final latestVersion = map['version'].toString();

    if (!isLatestVersionHigher(appVersion, latestVersion)) {
      return;
    }

    final releasesRequest = await http.get(Uri.parse(releasesUrl));

    if (releasesRequest.statusCode != 200) {
      logger.log(
        'Fetch update API (releasesUrl) call returned status code ${response.statusCode}',
      );
      return;
    }

    final releasesResponse =
        json.decode(releasesRequest.body) as Map<String, dynamic>;

    await showGlassDialog(
      context: NavigationManager().context,
      builder: (BuildContext context) {
        final colorScheme = Theme.of(context).colorScheme;

        return AlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  FluentIcons.arrow_download_24_regular,
                  color: colorScheme.onPrimaryContainer,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                context.l10n!.appUpdateIsAvailable,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'V$latestVersion',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height / 2.5,
                ),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: SingleChildScrollView(
                  child: AutoFormatText(text: releasesResponse['body']),
                ),
              ),
            ],
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: <Widget>[
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: colorScheme.outline),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(context.l10n!.cancel),
            ),
            FilledButton.icon(
              onPressed: () {
                getDownloadUrl(map).then(
                  (url) => {launchURL(Uri.parse(url)), Navigator.pop(context)},
                );
              },
              icon: const Icon(FluentIcons.arrow_download_20_regular),
              label: Text(context.l10n!.download),
            ),
          ],
        );
      },
    );
  } catch (e, stackTrace) {
    logger.log('Error in checkAppUpdates', error: e, stackTrace: stackTrace);
  }
}

Future<void> _checkLokifyAndroid({required bool automatic}) async {
  if (_checkingLokify || (automatic && shouldWeCheckUpdates.value != true)) {
    return;
  }
  final now = DateTime.now();
  final last = _lastLokifyCheck;
  if (automatic &&
      last != null &&
      now.difference(last) >= Duration.zero &&
      now.difference(last) < const Duration(minutes: 5)) {
    return;
  }
  _checkingLokify = true;
  _lastLokifyCheck = now;
  final client = http.Client();
  try {
    final release = await fetchLokifyRelease(client, installed: appVersion);
    if (release == null ||
        offlineMode.value ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        (automatic &&
            (shouldWeCheckUpdates.value != true ||
                release.version == _promptedLokifyVersion))) {
      return;
    }
    final context = NavigationManager().context;
    if (!context.mounted) return;
    _promptedLokifyVersion = release.version;
    final accepted = await showGlassDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(FluentIcons.arrow_download_24_regular),
        title: Text(context.l10n!.appUpdateIsAvailable),
        content: SingleChildScrollView(
          child: Text(
            '$appDisplayName ${release.version}'
            '${release.notes.isEmpty ? '' : '\n\n${release.notes}'}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n!.cancel),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(FluentIcons.arrow_download_20_regular),
            label: Text(context.l10n!.download),
          ),
        ],
      ),
    );
    if (accepted == true) {
      try {
        await launchURL(release.apk);
      } catch (_) {
        if (!context.mounted) return;
        await showGlassDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(context.l10n!.download),
            content: SelectableText(release.apk.toString()),
          ),
        );
      }
    }
  } catch (error, stackTrace) {
    logger.log(
      '$appDisplayName update check failed',
      error: error,
      stackTrace: stackTrace,
    );
  } finally {
    client.close();
    _checkingLokify = false;
  }
}

bool isLatestVersionHigher(String appVersion, String latestVersion) {
  final parsedAppVersion = appVersion.split('.');
  final parsedAppLatestVersion = latestVersion.split('.');
  final length = parsedAppVersion.length > parsedAppLatestVersion.length
      ? parsedAppVersion.length
      : parsedAppLatestVersion.length;
  for (var i = 0; i < length; i++) {
    final value1 = i < parsedAppVersion.length
        ? int.parse(parsedAppVersion[i])
        : 0;
    final value2 = i < parsedAppLatestVersion.length
        ? int.parse(parsedAppLatestVersion[i])
        : 0;
    if (value2 > value1) {
      return true;
    } else if (value2 < value1) {
      return false;
    }
  }

  return false;
}

Future<String> getCPUArchitecture() async {
  final info = await Process.run('uname', ['-m']);
  final cpu = info.stdout.toString().replaceAll('\n', '');

  return cpu;
}

Future<String> getDownloadUrl(Map<String, dynamic> map) async {
  final version = map['version'];
  if (isAndroidPlatform) {
    return 'https://github.com/rineostorein-max/Lokify/releases/download/$version/Lokify.apk';
  }

  final filename = isLinuxPlatform
      ? 'Musify-linux-x64.tar.gz'
      : isWindowsPlatform
      ? 'Musify-windows-x64.zip'
      : 'Musify.apk';

  return 'https://github.com/gokadzev/Musify/releases/download/$version/$filename';
}

/// Fetch only the announcement URL from the `check.json` file and set the
/// global `announcementURL` ValueNotifier. This does not trigger releases
/// fetching or any update dialogs/downloads and is safe to call for F‑Droid
/// builds where update prompts are not allowed.
Future<void> fetchAnnouncementOnly() async {
  try {
    final response = await http.get(Uri.parse(checkUrl));

    if (response.statusCode != 200) {
      logger.log(
        'Fetch announcement (checkUrl) call returned status code ${response.statusCode}',
      );
      return;
    }

    final map = json.decode(response.body) as Map<String, dynamic>;
    final ann = map['announcementurl'];
    if (ann != null) {
      announcementURL.value = ann.toString();
    }
  } catch (e, stackTrace) {
    logger.log(
      'Error in fetchAnnouncementOnly',
      error: e,
      stackTrace: stackTrace,
    );
  }
}
