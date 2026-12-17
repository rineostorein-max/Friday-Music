import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart' show MediaItem;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:just_audio/just_audio.dart';
import 'package:musify/services/audio_service.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/services/local_files_service.dart';
import 'package:musify/utilities/mediaitem.dart';

// Exercise the production selection, URL resolution, source construction and
// play handoff. Substitute only the network and native audio implementation.
class _NativePlayer extends AudioPlayer {
  _NativePlayer()
    : super(handleInterruptions: false, handleAudioSessionActivation: false);

  IndexedAudioSource? _loaded;
  bool _playing = false;
  Future<void> Function()? onLoad;
  Future<void> Function()? onReady;
  Future<void> Function(String)? onStart;
  final starts = <String>[];
  final seeksOnLoad = <Duration?>[];
  final errors = StreamController<PlayerException>.broadcast();
  Duration clock = Duration.zero;

  @override
  Duration get position => clock;

  @override
  Stream<PlayerException> get errorStream => errors.stream;

  @override
  Future<void> dispose() async {
    await errors.close();
    await super.dispose();
  }

  @override
  bool get playing => _playing;

  // Match the native player's loaded-source getter when resuming playback.
  @override
  AudioSource? get audioSource => _loaded;

  @override
  ProcessingState get processingState =>
      _loaded == null ? ProcessingState.idle : ProcessingState.ready;

  @override
  SequenceState get sequenceState => SequenceState(
    sequence: [if (_loaded case final source?) source],
    currentIndex: _loaded == null ? null : 0,
    shuffleIndices: [if (_loaded != null) 0],
    shuffleModeEnabled: false,
    loopMode: LoopMode.off,
  );

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    await onLoad?.call();
    _loaded = source as IndexedAudioSource;
    seeksOnLoad.add(initialPosition);
    await onReady?.call();
    return const Duration(seconds: 90);
  }

  @override
  Future<void> play() async {
    _playing = true;
    final id = (_loaded!.tag as MediaItem).extras!['ytid'] as String;
    starts.add(id);
    await onStart?.call(id);
  }

  @override
  Future<void> pause() async => _playing = false;

  @override
  Future<void> stop() async => _playing = false;

  @override
  Future<void> setLoopMode(LoopMode mode) async {}

  @override
  Future<void> setShuffleModeEnabled(bool enabled) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory storage;

  setUpAll(() async {
    storage = await Directory.systemTemp.createTemp('friday-audio-start-');
    Hive.init(storage.path);
    for (final box in ['settings', 'user', 'userNoBackup', 'cache']) {
      await Hive.openBox<dynamic>(box);
    }
    offlineMode.value = false;
    playNextSongAutomatically.value = false;
    wrappedEnabled.value = false;
  });

  tearDownAll(() async {
    await Hive.close();
    await storage.delete(recursive: true);
  });

  final prior = {'ytid': 'prior', 'title': 'Previous track'};
  final selected = {'ytid': 'selected', 'title': 'Selected track'};
  String url(String id) => 'https://example.test/music/$id.mp3';

  test('an old-source pause cannot suppress the next Android track', () async {
    final player = _NativePlayer();
    final handler = MusifyAudioHandler(
      player: player,
      loadPlaybackUrl: (id, _, {failedUrl}) async => url(id),
      useDesktopPlaybackIntents: false,
    );
    try {
      await handler.playSelectedTrack(prior, replaceQueue: true);
      player.onLoad = handler.pause;
      await handler.playSelectedTrack(selected, replaceQueue: true);
      expect(player.starts, ['prior', 'selected']);
      expect(handler.mediaItem.valueOrNull?.title, 'Selected track');
    } finally {
      await handler.stop();
      await player.dispose();
    }
  });

  test(
    'an intentional pause targeting the new ready source still works',
    () async {
      final player = _NativePlayer();
      final handler = MusifyAudioHandler(
        player: player,
        loadPlaybackUrl: (id, _, {failedUrl}) async => url(id),
        useDesktopPlaybackIntents: false,
      );
      try {
        await handler.playSelectedTrack(prior, replaceQueue: true);
        player.onReady = handler.pause;
        await handler.playSelectedTrack(selected, replaceQueue: true);
        expect(player.starts, ['prior']);
        expect(handler.mediaItem.valueOrNull?.title, 'Selected track');
        await handler.play();
        expect(player.starts, ['prior', 'selected']);
      } finally {
        await handler.stop();
        await player.dispose();
      }
    },
  );

  test(
    'one transient stream miss retries and starts the exact selected ID',
    () async {
      final player = _NativePlayer();
      final ids = <String>[];
      final handler = MusifyAudioHandler(
        player: player,
        loadPlaybackUrl: (id, _, {failedUrl}) async {
          ids.add(id);
          return ids.length == 1 ? null : url(id);
        },
      );
      try {
        await handler.playSelectedTrack(selected, replaceQueue: true);
        expect(ids, ['selected', 'selected']);
        expect(player.starts, ['selected']);
      } finally {
        await handler.stop();
        await player.dispose();
      }
    },
  );

  // Give the simulated platform event and its queued recovery a turn to run.
  Future<void> drain() async {
    for (var i = 0; i < 8; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test(
    'metadata and audio are available without waiting for artwork',
    () async {
      final player = _NativePlayer();
      final streamUrl = Completer<String?>();
      final handler = MusifyAudioHandler(
        player: player,
        loadPlaybackUrl: (_, _, {failedUrl}) => streamUrl.future,
        useDesktopPlaybackIntents: false,
      );
      const high = 'https://lh3.googleusercontent.com/song=w640-h640';
      const low = 'https://lh3.googleusercontent.com/song=w192-h192';
      try {
        final started = handler.playSelectedTrack({
          ...selected,
          'highResImage': high,
        }, replaceQueue: true);
        final item = handler.mediaItem.valueOrNull!;
        expect(item.title, 'Selected track');
        expect(item.artUri, isNull);
        expect(mediaItemArtworkSource(item, fullResolution: true), isNull);
        expect(player.starts, isEmpty);
        Uri? coverAtNativeStart;
        player.onStart = (_) async {
          coverAtNativeStart = handler.mediaItem.valueOrNull?.artUri;
        };
        streamUrl.complete(url('selected'));
        await started;
        expect(player.starts, ['selected']);
        expect(coverAtNativeStart, isNull);
        final loaded = handler.mediaItem.valueOrNull!;
        expect(loaded.artUri.toString(), low);
        expect(mediaItemArtworkSource(loaded, fullResolution: true), high);
      } finally {
        if (!streamUrl.isCompleted) streamUrl.complete(null);
        await handler.stop();
        await player.dispose();
      }
    },
  );

  test(
    'local playback starts before an evicted embedded cover is restored',
    () async {
      final player = _NativePlayer();
      final restore = Completer<bool>();
      final localAudio = await File('${storage.path}/local-track.mp3').create();
      localFilesCacheDirPath = storage.path;
      final originalLocalFiles = localFiles.value;
      final song = {
        'ytid': 'local:nonblocking',
        'title': 'Local track',
        'audioPath': localAudio.path,
        'hasLocalArtwork': true,
      };
      localFiles.value = [song];
      final handler = MusifyAudioHandler(
        player: player,
        restoreLocalArtwork: (_) => restore.future,
        useDesktopPlaybackIntents: false,
      );
      try {
        await handler
            .playSelectedTrack(song, replaceQueue: true)
            .timeout(const Duration(seconds: 1));
        expect(player.starts, ['local:nonblocking']);
        expect(
          handler.mediaItem.valueOrNull?.extras?['localArtworkRestored'],
          isNull,
        );
        restore.complete(true);
        await drain();
        expect(
          handler.mediaItem.valueOrNull?.extras?['localArtworkRestored'],
          isTrue,
        );
      } finally {
        if (!restore.isCompleted) restore.complete(false);
        localFiles.value = originalLocalFiles;
        localFilesCacheDirPath = null;
        await handler.stop();
        await player.dispose();
      }
    },
  );

  test(
    'mid-track errors resume the same track and later selections work',
    () async {
      final player = _NativePlayer();
      final retries = <String>[];
      final handler = MusifyAudioHandler(
        player: player,
        loadPlaybackUrl: (id, _, {failedUrl}) async {
          if (failedUrl == null) return url(id);
          retries.add(id);
          expect(failedUrl, Uri.parse(url(id)));
          return '${url(id)}?fresh';
        },
        useDesktopPlaybackIntents: false,
      );
      try {
        for (var i = 0; i < 8; i++) {
          final id = 'track-$i';
          await handler.playSelectedTrack({
            'ytid': id,
            'title': id,
          }, replaceQueue: true);
          player.clock = const Duration(seconds: 17);
          player.errors.add(PlayerException(0, 'Stream expired', 0));
          player.errors.add(PlayerException(0, 'Duplicate event', 0));
          await drain();
          expect(player.starts.sublist(player.starts.length - 2), [id, id]);
          expect(player.seeksOnLoad.last, player.clock);
          expect(handler.mediaItem.valueOrNull?.title, id);
        }
        expect(retries, List.generate(8, (i) => 'track-$i'));
      } finally {
        await handler.stop();
        await player.dispose();
      }
    },
  );

  test(
    'a failed start retries once and does not wedge the next song',
    () async {
      final player = _NativePlayer();
      final retries = <String>[];
      final handler = MusifyAudioHandler(
        player: player,
        loadPlaybackUrl: (id, _, {failedUrl}) async {
          if (failedUrl == null) return url(id);
          retries.add(id);
          return '${url(id)}?fresh';
        },
        useDesktopPlaybackIntents: false,
      );
      player.onStart = (id) async {
        if (id == 'prior') throw StateError('Native playback failed');
      };
      try {
        await handler.playSelectedTrack(prior, replaceQueue: true);
        await drain();
        expect(retries, ['prior']);
        expect(player.starts, ['prior', 'prior']);
        expect(player.playing, isFalse);
        await handler.playSelectedTrack(selected, replaceQueue: true);
        expect(player.starts.last, 'selected');
        expect(player.playing, isTrue);
      } finally {
        await handler.stop();
        await player.dispose();
      }
    },
  );

  test(
    'a pending stream retry cannot override the next user selection',
    () async {
      final player = _NativePlayer();
      final retryStarted = Completer<void>();
      final fresh = Completer<String?>();
      final handler = MusifyAudioHandler(
        player: player,
        loadPlaybackUrl: (id, _, {failedUrl}) async {
          if (failedUrl == null) return url(id);
          retryStarted.complete();
          return fresh.future;
        },
        useDesktopPlaybackIntents: false,
      );
      try {
        await handler.playSelectedTrack(prior, replaceQueue: true);
        player.errors.add(PlayerException(0, 'Disconnected', 0));
        await retryStarted.future.timeout(const Duration(seconds: 2));
        await handler.playSelectedTrack(selected, replaceQueue: true);
        fresh.complete('${url('prior')}?fresh');
        await drain();
        expect(player.starts, ['prior', 'selected']);
        expect(handler.mediaItem.valueOrNull?.title, 'Selected track');
      } finally {
        await handler.stop();
        await player.dispose();
      }
    },
  );
}
