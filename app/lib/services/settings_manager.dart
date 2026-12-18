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

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/services/friday_audio_controls.dart';
import 'package:musify/screens/playlist_page.dart';
import 'package:musify/screens/user_songs_page.dart';
import 'package:musify/theme/app_colors.dart';
import 'package:musify/utilities/language_utils.dart';

// Preferences

final shouldWeCheckUpdates = ValueNotifier<bool?>(
  Hive.box('settings').get('shouldWeCheckUpdates', defaultValue: null),
);

final playNextSongAutomatically = ValueNotifier<bool>(
  Hive.box('settings').get('playNextSongAutomatically', defaultValue: true),
);

final usePureBlackColor = ValueNotifier<bool>(
  Hive.box('settings').get('usePureBlackColor', defaultValue: true),
);

// Legacy service paths may still query these gates, but removed Settings
// preferences must not remain silently enabled after an app upgrade.
final offlineMode = ValueNotifier<bool>(false);

final wrappedEnabled = ValueNotifier<bool>(
  Hive.box('settings').get('wrappedEnabled', defaultValue: true),
);

final useProxy = ValueNotifier<bool>(false);

final audioQualitySetting = ValueNotifier<String>(
  Hive.box('settings').get('audioQuality', defaultValue: 'high'),
);

final showAudioQualityBadge = ValueNotifier<bool>(
  Hive.box('settings').get('showAudioQualityBadge', defaultValue: false),
);

final syncedLyricsEnabled = ValueNotifier<bool>(
  Hive.box('settings').get('syncedLyricsEnabled', defaultValue: true),
);

List<double> _readEqualizerGains([String key = 'equalizerBandGains']) {
  final raw = Hive.box('settings').get(key, defaultValue: const <dynamic>[]);

  if (raw is List) {
    return raw.map((value) => value is num ? value.toDouble() : 0.0).toList();
  }

  return <double>[];
}

final equalizerEnabled = ValueNotifier<bool>(
  Hive.box('settings').get('equalizerEnabled', defaultValue: false),
);

final equalizerBandGains = ValueNotifier<List<double>>(_readEqualizerGains());

final volumeBoostPercent = ValueNotifier<int>(
  readVolumePercent(Hive.box('settings').get('volumeBoostPercent')),
);

final savedEqualizerCustomGains = ValueNotifier<List<double>>(
  _readEqualizerGains('savedEqualizerCustomGains'),
);

final selectedEqualizerPreset = ValueNotifier<String?>(
  Hive.box('settings').get('selectedEqualizerPreset') as String?,
);

Locale languageSetting = getLocaleFromLanguageCode(
  Hive.box('settings').get('languageCode', defaultValue: 'en') as String,
);

int themeModeSetting =
    Hive.box('settings').get('themeIndex', defaultValue: 2) as int;

String playlistSortSetting = Hive.box('settings')
    .get('playlistSortType', defaultValue: PlaylistSortType.default_.name);

String offlineSortSetting = Hive.box('settings')
    .get('offlineSortType', defaultValue: OfflineSortType.default_.name);

typedef LokifyAccent = ({Color color, bool followSystem});

const defaultLokifyAccent = Color(0xff087bf5);

Color _supportedAccent(Object? argb) {
  if (argb is int && availableColors.any((color) => color.toARGB32() == argb)) {
    return Color(argb);
  }
  // Preview builds accepted custom colors. Fall back to the default without
  // changing dynamic accent, OLED or other saved preferences.
  return defaultLokifyAccent;
}

LokifyAccent _readLokifyAccent(Box<dynamic> settings) {
  final color = settings.get('accentColor');
  final dynamicAccent = settings.get('useSystemColor', defaultValue: false);
  return (color: _supportedAccent(color), followSystem: dynamicAccent == true);
}

final _lokifyAccent = ValueNotifier<LokifyAccent>(
  _readLokifyAccent(Hive.box('settings')),
);

ValueListenable<LokifyAccent> get lokifyAccent => _lokifyAccent;

Future<void> setLokifyAccent({Color? color, required bool followSystem}) {
  final selected = _supportedAccent(
    (color ?? _lokifyAccent.value.color).toARGB32(),
  );
  _lokifyAccent.value = (color: selected, followSystem: followSystem);
  return Hive.box('settings').putAll({
    'accentColor': selected.toARGB32(),
    'useSystemColor': followSystem,
  });
}

final shuffleNotifier = ValueNotifier<bool>(
  Hive.box('settings').get('shuffleEnabled', defaultValue: false),
);

final repeatNotifier = ValueNotifier<AudioServiceRepeatMode>(
  AudioServiceRepeatMode.values[Hive.box('settings')
      .get('repeatMode', defaultValue: 0)],
);

final localSyncEnabled = ValueNotifier<bool>(
  Hive.box('settings').get('localSyncEnabled', defaultValue: false),
);

final localSyncAutomatic = ValueNotifier<bool>(
  Hive.box('settings').get('localSyncAutomatic', defaultValue: true),
);

final localSyncLastSyncedAt = ValueNotifier<DateTime?>(
  _readDateTimeSetting('localSyncLastSyncedAt'),
);

// Non-storage notifiers

var sleepTimerNotifier = ValueNotifier<Duration?>(null);

// Server-Notifiers

final announcementURL = ValueNotifier<String?>(null);

DateTime? _readDateTimeSetting(String key) =>
    DateTime.tryParse(Hive.box('settings').get(key)?.toString() ?? '');

void reloadSettingsFromStorage() {
  final settings = Hive.box('settings');

  shouldWeCheckUpdates.value = settings.get(
    'shouldWeCheckUpdates',
    defaultValue: null,
  );
  playNextSongAutomatically.value = settings.get(
    'playNextSongAutomatically',
    defaultValue: false,
  );
  _lokifyAccent.value = _readLokifyAccent(settings);
  usePureBlackColor.value = settings.get(
    'usePureBlackColor',
    defaultValue: true,
  );
  wrappedEnabled.value = settings.get('wrappedEnabled', defaultValue: true);
  audioQualitySetting.value = settings.get(
    'audioQuality',
    defaultValue: 'high',
  );
  showAudioQualityBadge.value = settings.get(
    'showAudioQualityBadge',
    defaultValue: false,
  );
  syncedLyricsEnabled.value = settings.get(
    'syncedLyricsEnabled',
    defaultValue: true,
  );
  equalizerEnabled.value = settings.get(
    'equalizerEnabled',
    defaultValue: false,
  );
  equalizerBandGains.value = _readEqualizerGains();
  volumeBoostPercent.value = readVolumePercent(
    settings.get('volumeBoostPercent'),
  );
  savedEqualizerCustomGains.value = _readEqualizerGains(
    'savedEqualizerCustomGains',
  );
  selectedEqualizerPreset.value =
      settings.get('selectedEqualizerPreset') as String?;

  final restoredThemeIndex = settings.get('themeIndex', defaultValue: 2);
  if (restoredThemeIndex is int) themeModeSetting = restoredThemeIndex;

  final restoredLanguageCode = settings.get('languageCode', defaultValue: 'en');
  if (restoredLanguageCode is String) {
    languageSetting = getLocaleFromLanguageCode(restoredLanguageCode);
  }

  final restoredPlaylistSort = settings.get(
    'playlistSortType',
    defaultValue: PlaylistSortType.default_.name,
  );
  if (restoredPlaylistSort is String) {
    playlistSortSetting = restoredPlaylistSort;
  }

  final restoredOfflineSort = settings.get(
    'offlineSortType',
    defaultValue: OfflineSortType.default_.name,
  );
  if (restoredOfflineSort is String) {
    offlineSortSetting = restoredOfflineSort;
  }

  shuffleNotifier.value = settings.get('shuffleEnabled', defaultValue: false);
  final restoredRepeatIndex = settings.get('repeatMode', defaultValue: 0);
  if (restoredRepeatIndex is int &&
      restoredRepeatIndex >= 0 &&
      restoredRepeatIndex < AudioServiceRepeatMode.values.length) {
    repeatNotifier.value = AudioServiceRepeatMode.values[restoredRepeatIndex];
  }

  localSyncEnabled.value = settings.get(
    'localSyncEnabled',
    defaultValue: false,
  );
  localSyncAutomatic.value = settings.get(
    'localSyncAutomatic',
    defaultValue: true,
  );

  localSyncLastSyncedAt.value = _readDateTimeSetting('localSyncLastSyncedAt');
}
