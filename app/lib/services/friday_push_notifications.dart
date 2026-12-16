import 'package:flutter/widgets.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';

const fridayOneSignalAppId = String.fromEnvironment('FRIDAY_ONESIGNAL_APP_ID');
final _appIdPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);
const _permissionPromptKey = 'fridayPushPermissionAsked';
bool _started = false;

/// Called after the first frame on the Android release channel only.
Future<void> initializeFridayPush() async {
  if (_started || !_appIdPattern.hasMatch(fridayOneSignalAppId)) return;
  _started = true;
  try {
    await OneSignal.initialize(fridayOneSignalAppId);
    // Keep the first Home frame and its existing update check independent.
    await Future<void>.delayed(const Duration(seconds: 8));
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final settings = Hive.box<dynamic>('settings');
    if (settings.get(_permissionPromptKey) == true ||
        OneSignal.Notifications.permission ||
        !await OneSignal.Notifications.canRequest()) {
      return;
    }
    await settings.put(_permissionPromptKey, true);
    await OneSignal.Notifications.requestPermission(false);
  } catch (error) {
    // A missing or unavailable push provider must not affect playback or updates.
    debugPrint('Friday push initialization failed: ${error.runtimeType}');
  }
}
