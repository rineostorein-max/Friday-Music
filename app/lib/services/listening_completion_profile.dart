import 'dart:async';

import 'package:hive_ce/hive_ce.dart';
import 'package:musify/main.dart' show logger;

const _profileKey = 'localSongCompletionV1';
const _boxName = 'userNoBackup';

Map<dynamic, dynamic> _read() {
  if (!Hive.isBoxOpen(_boxName)) return {};
  final value = Hive.box(_boxName).get(_profileKey);
  return value is Map ? Map.of(value) : {};
}

/// Rolling mean of actual listening time, not the slider position after seeks.
double? completionProfileValue(Object? value) =>
    value is num && value.isFinite && value >= 0 && value <= 1
    ? value.toDouble()
    : null;

Map<String, double> readListeningCompletion() => {
  for (final entry in _read().entries)
    if (entry.key is String)
      if (completionProfileValue(entry.value) case final double ratio)
        entry.key as String: ratio,
};

void rememberListeningCompletion(String id, Duration listened, Duration total) {
  if (!Hive.isBoxOpen(_boxName) ||
      listened < const Duration(seconds: 3) ||
      total <= Duration.zero) {
    return;
  }
  final records = _read();
  final ratio = (listened.inMilliseconds / total.inMilliseconds).clamp(
    0.0,
    1.0,
  );
  final old = completionProfileValue(records.remove(id));
  records[id] = old == null ? ratio : old * .65 + ratio * .35;
  while (records.length > 128) {
    records.remove(records.keys.first);
  }
  unawaited(
    Hive.box(_boxName)
        .put(_profileKey, records)
        .catchError(
          (Object error) =>
              logger.log('Could not save local completion', error: error),
        ),
  );
}

Future<void> clearListeningCompletion() async {
  if (Hive.isBoxOpen(_boxName)) await Hive.box(_boxName).delete(_profileKey);
}
