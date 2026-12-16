import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:musify/services/friday_website_updates.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:workmanager/workmanager.dart';

const _workName = 'friday-music-website-update-check';
const _payload = 'friday-music-update';
const _permissionsAskedKey = 'fridayUpdateNotificationAsked';
const _lastNotifiedKey = 'fridayUpdateLastNotifiedVersion';
const _notificationId = 1423001;
const _initialization = InitializationSettings(
  android: AndroidInitializationSettings('friday_update_notification'),
);
const _details = NotificationDetails(
  android: AndroidNotificationDetails(
    'friday_updates',
    'Friday Music updates',
    channelDescription: 'New versions of Friday Music',
    importance: Importance.defaultImportance,
    autoCancel: true,
    onlyAlertOnce: true,
  ),
);

@pragma('vm:entry-point')
void fridayUpdateWorker() {
  WidgetsFlutterBinding.ensureInitialized();
  Workmanager().executeTask((task, _) async {
    if (task != _workName || fridayInstalledVersionCode <= 0) return true;
    final local = FlutterLocalNotificationsPlugin();
    final android = local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return true;
    try {
      await local.initialize(settings: _initialization);
      if (await android.areNotificationsEnabled() != true) return true;
      final prefs = SharedPreferencesAsync();
      final last = await prefs.getInt(_lastNotifiedKey) ?? 0;
      final client = http.Client();
      FridayWebsiteRelease? release;
      try {
        release = await loadFridayWebsiteUpdate(
          client,
          fridayInstalledVersionCode,
        ).timeout(const Duration(seconds: 10));
      } finally {
        client.close();
      }
      if (release == null || release.versionCode <= last) return true;
      await local.show(
        id: _notificationId,
        title: 'Friday Music പുതിയ അപ്‌ഡേറ്റ് ലഭ്യമാണ്',
        body: 'v${release.versionName}',
        notificationDetails: _details,
        payload: _payload,
      );
      await prefs.setInt(_lastNotifiedKey, release.versionCode);
    } on Exception {
      // Network and platform errors are non-fatal. Check again on the next
      // OS-scheduled run rather than wake the phone for repeated retries.
    }
    return true;
  });
}

Future<void> _openUpdateWebsite(NotificationResponse? response) async {
  if (response?.payload != _payload) return;
  try {
    await launchUrl(fridayUpdateWebsite, mode: LaunchMode.externalApplication);
  } on Exception {
    // The app-open dialog and update bell still work if no browser is available.
  }
}

bool _initialized = false;

Future<void> initializeFridayBackgroundUpdates() async {
  if (_initialized || fridayInstalledVersionCode <= 0) return;
  _initialized = true;
  try {
    final local = FlutterLocalNotificationsPlugin();
    await local.initialize(
      settings: _initialization,
      onDidReceiveNotificationResponse: (response) =>
          unawaited(_openUpdateWebsite(response)),
    );
    final launch = await local.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      await _openUpdateWebsite(launch?.notificationResponse);
    }
    final prefs = SharedPreferencesAsync();
    final last = await prefs.getInt(_lastNotifiedKey);
    if (last != null && last <= fridayInstalledVersionCode) {
      await local.cancel(id: _notificationId);
    }
    final work = Workmanager();
    await work.initialize(fridayUpdateWorker);
    await work.registerPeriodicTask(
      _workName,
      _workName,
      frequency: const Duration(hours: 6),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      constraints: Constraints(networkType: NetworkType.connected),
    );
    // Leave the initial Home paint and in-app update dialog alone. Request
    // Android's permission only once and only while the app is visible.
    await Future<void>.delayed(const Duration(seconds: 12));
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        (await prefs.getBool(_permissionsAskedKey) ?? false)) {
      return;
    }
    final android = local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      await prefs.setBool(_permissionsAskedKey, true);
      await android.requestNotificationsPermission();
    }
  } on Exception {
    // Updating in-app remains independent of local notification availability.
    _initialized = false;
  }
}
