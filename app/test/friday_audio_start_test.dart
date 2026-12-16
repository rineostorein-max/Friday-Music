import 'dart:io';

import 'package:audio_service/audio_service.dart' show MediaItem;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:just_audio/just_audio.dart';
import 'package:musify/services/audio_service.dart';
import 'package:musify/services/settings_manager.dart';

// Exercise the production selection, URL resolution, source construction and
// play handoff. Substitute only the network and native audio implementation.
class _NativePlayer extends AudioPlayer {
  _NativePlayer()
    : super(handleInterruptions: false, handleAudioSessionActivation: false);

  IndexedAudioSource? _loaded;
  bool _playing = false;
  Future<void> Function()? onLoad;
  Future<void> Function()? onReady;
  final starts = <String>[];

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
    await onReady?.call();
    return const Duration(seconds: 90);
  }

  @override
  Future<void> play() async {
    _playing = true;
    starts.add((_loaded!.tag as MediaItem).extras!['ytid'] as String);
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
}
