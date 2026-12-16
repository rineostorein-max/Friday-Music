import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

// Successful HTTPS music requests also prove reachability when independent
// connectivity probes are slow or filtered by the current network. No URLs,
// song IDs, or network addresses are retained here.
final _musicClock = Stopwatch()..start();
Duration? _lastMusicSuccess;

void recordFridayMusicReachability() {
  _lastMusicSuccess = _musicClock.elapsed;
}

bool hasRecentFridayMusicReachability() {
  final success = _lastMusicSuccess;
  return success != null &&
      _musicClock.elapsed - success < const Duration(seconds: 20);
}

/// Watch the active Android network without adding a native plugin. Detect a
/// lost network interface quickly, then validate reachability separately so
/// that Wi-Fi without internet doesn't leave the player in online mode.
class AutoOfflineMonitor {
  AutoOfflineMonitor({
    required this.mode,
    Future<Set<String>?> Function()? readLinks,
    Future<bool> Function()? checkInternet,
    bool Function()? recentMusicSuccess,
    this.sampleInterval = const Duration(seconds: 1),
    this.onlineRecheck = const Duration(seconds: 8),
    this.offlineRecheck = const Duration(seconds: 2),
  }) : _readLinks = readLinks ?? _localLinks,
       _checkInternet = checkInternet ?? _HttpsReachability().check,
       _recentMusicSuccess =
           recentMusicSuccess ?? hasRecentFridayMusicReachability;

  final ValueNotifier<bool> mode;
  final Duration sampleInterval;
  final Duration onlineRecheck;
  final Duration offlineRecheck;
  final Future<Set<String>?> Function() _readLinks;
  final Future<bool> Function() _checkInternet;
  final bool Function() _recentMusicSuccess;
  final Stopwatch _clock = Stopwatch()..start();

  Timer? _timer;
  bool _watching = false;
  bool _haveSnapshot = false;
  bool _previouslyValidatedInterface = false;
  int _epoch = 0;
  int _failedProbes = 0;
  bool _wasWithoutLink = false;
  Set<String>? _lastLinks;
  Duration? _lastProbe;

  void start() {
    if (_watching) return;
    _watching = true;
    _haveSnapshot = false;
    _lastProbe = null;
    _failedProbes = 0;
    unawaited(_sample(++_epoch));
  }

  void pause() {
    if (!_watching) return;
    _watching = false;
    _epoch++;
    _timer?.cancel();
  }

  Future<void> _sample(int epoch) async {
    try {
      final links = await _readLinks();
      if (epoch != _epoch) return;
      final changed = !_haveSnapshot || !setEquals(links, _lastLinks);
      _haveSnapshot = true;
      _lastLinks = links;

      if (links?.isNotEmpty == true && _wasWithoutLink) {
        // A replacement Wi-Fi/data link can fetch Home now. Validation is
        // independent and only falls back if repeated checks actually fail.
        _wasWithoutLink = false;
        _failedProbes = 0;
        mode.value = false;
      }

      if (links?.isEmpty == true) {
        _wasWithoutLink = true;
        if (_previouslyValidatedInterface) {
          // If the device has previously returned usable interface metadata,
          // no non-loopback address means there is no route to try. Avoid
          // every wireless probe until a link returns.
          _failedProbes = 0;
          mode.value = true;
          return;
        }
        // Older devices may not expose interface metadata reliably. On the
        // first observation, show Offline Songs immediately but verify it.
        if (changed) mode.value = true;
      }

      if (links?.isNotEmpty != false &&
          !_wasWithoutLink &&
          !mode.value &&
          _recentMusicSuccess()) {
        _failedProbes = 0;
        return;
      }

      final lastProbe = _lastProbe;
      final recheck = mode.value || _failedProbes != 0
          ? offlineRecheck
          : onlineRecheck;
      if (changed ||
          lastProbe == null ||
          _clock.elapsed - lastProbe >= recheck) {
        final reachable = await _checkInternet();
        if (epoch != _epoch) return;
        _lastProbe = _clock.elapsed;
        final verifiedMusic =
            links?.isNotEmpty != false &&
            !_wasWithoutLink &&
            _recentMusicSuccess();
        if (reachable || verifiedMusic) {
          if (links?.isNotEmpty == true) _previouslyValidatedInterface = true;
          _failedProbes = 0;
          mode.value = false;
        } else if (++_failedProbes >= 2) {
          mode.value = true;
        }
      }
    } finally {
      if (epoch == _epoch && _watching) {
        _timer = Timer(sampleInterval, () => unawaited(_sample(epoch)));
      }
    }
  }

  static Future<Set<String>?> _localLinks() async {
    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        includeLinkLocal: false,
      ).timeout(const Duration(milliseconds: 750));
      return {
        for (final link in interfaces)
          for (final address in link.addresses)
            '${link.index}:${address.address}',
      };
    } on Exception {
      // Unavailable interface metadata is not proof of an outage.
      return null;
    }
  }
}

typedef _Probe = ({String host, String path, int expected});

class _HttpsReachability {
  static const _probes = <_Probe>[
    (host: 'music.youtube.com', path: '/', expected: 0),
    (host: 'www.gstatic.com', path: '/generate_204', expected: 204),
    (host: 'cp.cloudflare.com', path: '/generate_204', expected: 204),
    (
      host: 'github.com',
      path: '/rineostorein-max/Lokify-Android',
      expected: 200,
    ),
  ];
  int _preferred = 0;

  Future<bool> check() async {
    final preferred = _preferred;
    final clients = <HttpClient>{};
    final firstSuccess = Completer<bool>();
    var pending = _probes.length;
    Future<void> attempt(int i) async {
      final result = await _head(_probes[i], clients);
      if (firstSuccess.isCompleted) return;
      if (result) {
        _preferred = i;
        firstSuccess.complete(true);
      } else if (--pending == 0) {
        firstSuccess.complete(false);
      }
    }

    try {
      unawaited(attempt(preferred));
      // Usually the last known good host handles the check alone. Give it
      // a short head start; if it's blocked, don't wait its entire timeout
      // before trying two independent routes.
      final fallbacks = Timer(const Duration(milliseconds: 600), () {
        if (firstSuccess.isCompleted) return;
        for (var i = 0; i < _probes.length; i++) {
          if (i != preferred) unawaited(attempt(i));
        }
      });
      try {
        return await firstSuccess.future;
      } finally {
        fallbacks.cancel();
      }
    } finally {
      for (final client in clients) {
        client.close(force: true);
      }
    }
  }

  static Future<bool> _head(_Probe probe, Set<HttpClient> clients) async {
    const timeout = Duration(milliseconds: 3450);
    final client = HttpClient()..connectionTimeout = timeout;
    clients.add(client);
    try {
      return await (() async {
        // A captive portal redirect or HTML response is not validated internet.
        // Use static HEAD requests: don't transmit track data or download a body.
        final request = await client.headUrl(Uri.https(probe.host, probe.path));
        request.followRedirects = false;
        final response = await request.close();
        final status = response.statusCode;
        // An HTTPS response from the music provider also proves transport
        // reachability (it does not assert catalog or playback availability).
        return probe.expected == 0
            ? status >= 200 && status < 500
            : status == probe.expected;
      })().timeout(timeout);
    } on Exception {
      return false;
    } finally {
      clients.remove(client);
      client.close(force: true);
    }
  }
}
