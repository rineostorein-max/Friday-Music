import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:musify/services/audio_service.dart';
import 'package:musify/services/settings_manager.dart';

// Keep the real queue/selection path and replace only source loading. This
// lets us finish older requests after a new tap without using the network.
class _SelectionTestHandler extends MusifyAudioHandler {
  final requests = <String>[];
  final hold = <String, Completer<bool>>{};
  final failures = <String>{};

  @override
  Future<bool> playSong(
    Map song, {
    String? mediaId,
    int? transitionId,
    bool playWhenReady = true,
  }) async {
    final id = song['ytid'] as String;
    requests.add(id);
    final pending = hold[id];
    if (pending != null) return pending.future;
    return !failures.contains(id);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory storage;

  setUpAll(() async {
    storage = await Directory.systemTemp.createTemp('friday-track-selection-');
    Hive.init(storage.path);
    for (final box in ['settings', 'user', 'userNoBackup', 'cache']) {
      await Hive.openBox<dynamic>(box);
    }
    offlineMode.value = true;
    playNextSongAutomatically.value = false;
  });

  tearDownAll(() async {
    await Hive.close();
    await storage.delete(recursive: true);
  });

  final first = {'ytid': 'first', 'title': 'First'};
  final second = {'ytid': 'second', 'title': 'Second'};
  final third = {'ytid': 'third', 'title': 'Third'};

  test('latest direct tap stays selected after old load fails', () async {
    final handler = _SelectionTestHandler();
    final oldSource = Completer<bool>();
    handler.hold['first'] = oldSource;
    try {
      final oldSelection = handler.playSelectedTrack(first, replaceQueue: true);
      await handler.playSelectedTrack(second, replaceQueue: true);
      oldSource.complete(false);
      await oldSelection;

      expect(handler.requests, ['first', 'second']);
      expect(handler.currentSong?['ytid'], 'second');
      expect(handler.mediaItem.valueOrNull?.title, 'Second');
    } finally {
      await handler.audioPlayer.dispose();
    }
  });

  test('two playlist taps load the entries that were tapped', () async {
    final handler = _SelectionTestHandler();
    final playlist = {
      'title': 'Test playlist',
      'list': [first, second, third],
    };
    try {
      await handler.playPlaylistSong(playlist: playlist, songIndex: 1);
      await handler.playPlaylistSong(playlist: playlist, songIndex: 2);

      expect(handler.requests, ['second', 'third']);
      expect(handler.currentSong?['ytid'], 'third');
      expect(handler.mediaItem.valueOrNull?.title, 'Third');
    } finally {
      await handler.audioPlayer.dispose();
    }
  });

  test(
    'Play after a failed selection retries only the requested song',
    () async {
      final handler = _SelectionTestHandler();
      try {
        await handler.playSelectedTrack(first, replaceQueue: true);
        handler.failures.add('second');
        await handler.playSelectedTrack(second, replaceQueue: false);
        expect(handler.mediaItem.valueOrNull?.title, 'Second');

        handler.failures.clear();
        await handler.play();
        expect(handler.requests, ['first', 'second', 'second']);
        expect(handler.currentSong?['ytid'], 'second');
      } finally {
        await handler.audioPlayer.dispose();
      }
    },
  );
}
