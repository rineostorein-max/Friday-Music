import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:musify/services/audio_service.dart';
import 'package:musify/services/common_services.dart' show lyrics;
import 'package:musify/services/settings_manager.dart';

class _DelayedPlayer extends MusifyAudioHandler {
  _DelayedPlayer({super.recommendNext});

  final requests = <String, Completer<bool>>{};
  int stops = 0;

  @override
  Future<bool> playSong(
    Map song, {
    String? mediaId,
    int? transitionId,
    bool playWhenReady = true,
  }) => (requests[song['ytid'].toString()] = Completer<bool>()).future;

  @override
  Future<void> stop() async => stops++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'rapid Next advances by intent and rejects older async completions',
    () async {
      final dir = await Directory.systemTemp.createTemp('lokify-next-race-');
      Hive.init(dir.path);
      for (final name in ['settings', 'user', 'userNoBackup']) {
        await Hive.openBox<dynamic>(name);
      }
      addTearDown(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });
      final player = _DelayedPlayer();
      addTearDown(player.audioPlayer.dispose);
      offlineMode.value = true;
      playNextSongAutomatically.value = false;
      addTearDown(() {
        offlineMode.value = false;
        lyrics.value = null;
      });
      final first = player.playPlaylistSong(
        playlist: {
          'title': ' Malayalam Mix ',
          'list': [
            for (final title in ['A', 'B', 'C', 'D'])
              {'ytid': title, 'title': title, 'artist': 'Fixture'},
          ],
        },
        songIndex: 0,
      );
      player.requests['A']!.complete(true);
      await first;
      expect(
        player.mediaItem.value?.extras?['playbackOriginTitle'],
        'Malayalam Mix',
      );

      lyrics.value = 'Old text';
      final b = player.skipToNext();
      final c = player.skipToNext();
      final d = player.skipToNext();
      await player
          .skipToNext(); // An excess tap must not stop D while it loads.
      expect(player.stops, 0);
      expect(lyrics.value, isNull);
      expect(player.mediaItem.value?.title, 'D');
      expect(player.currentQueueIndex, 3);

      player.requests['D']!.complete(true);
      await d;
      player.requests['B']!.complete(false);
      player.requests['C']!.complete(false);
      await Future.wait([b, c]);
      expect(player.currentQueueIndex, 3);
      expect(player.mediaItem.value?.title, 'D');
      expect(player.stops, 0);
      expect(
        player.mediaItem.value?.extras?['playbackOriginTitle'],
        'Malayalam Mix',
      );

      final standalone = player.addPlaylistToQueue([
        {'ytid': 'E', 'title': 'E', 'playbackOriginTitle': 'Stale title'},
      ], replace: true);
      player.requests['E']!.complete(true);
      await standalone;
      expect(player.mediaItem.value?.title, 'E');
      expect(player.mediaItem.value?.extras?['playbackOriginTitle'], isNull);
    },
  );
  test('tail Next advances from pause, shares lookup, and leaves Previous available', () async {
    final dir = await Directory.systemTemp.createTemp('lokify-next-tail-');
    Hive.init(dir.path);
    for (final name in ['settings', 'user', 'userNoBackup']) {
      await Hive.openBox<dynamic>(name);
    }
    final originalAutoNext = playNextSongAutomatically.value;
    final originalOffline = offlineMode.value;
    final candidate = Completer<Map<String, dynamic>?>();
    var fetches = 0;
    late Set<String> excluded;
    final player = _DelayedPlayer(
      recommendNext: (id, {seedSong, excludedYtIds = const {}}) async {
        fetches++;
        expect(id, 'A');
        expect(seedSong?['title'], 'A');
        excluded = excludedYtIds;
        return candidate.future;
      },
    );
    addTearDown(() async {
      playNextSongAutomatically.value = originalAutoNext;
      offlineMode.value = originalOffline;
      await player.audioPlayer.dispose();
      await Hive.close();
      await dir.delete(recursive: true);
    });
    offlineMode.value = false;
    playNextSongAutomatically.value = true;
    final first = player.addPlaylistToQueue([
      {'ytid': 'A', 'title': 'A'},
    ], replace: true);
    player.requests['A']!.complete(true);
    await first;
    expect(player.audioPlayer.playing, isFalse);
    expect(player.canSkipToNext, isTrue);
    expect(player.hasPrevious, isFalse);

    final next = player.skipToNext();
    final redundantNext = player.skipToNext();
    expect(fetches, 1);
    expect(excluded, {'A'});
    candidate.complete({'ytid': 'B', 'title': 'B'});
    for (
      var attempt = 0;
      attempt < 12 && !player.requests.containsKey('B');
      attempt++
    ) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(player.mediaItem.value?.title, 'B');
    expect(player.hasPrevious, isTrue);
    player.requests['B']!.complete(true);
    await Future.wait([next, redundantNext]);
    expect(player.queue.value.map((item) => item.title), ['A', 'B']);

    final previous = player.skipToPrevious();
    expect(player.mediaItem.value?.title, 'A');
    player.requests['A']!.complete(true);
    await previous;
    expect(player.canSkipToNext, isTrue);
  });
}
