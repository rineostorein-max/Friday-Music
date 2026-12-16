import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/localization/app_localizations.dart';
import 'package:musify/main.dart' show audioHandler;
import 'package:musify/models/position_data.dart';
import 'package:musify/screens/now_playing_page.dart';
import 'package:musify/services/audio_service.dart';
import 'package:musify/services/lyrics_manager.dart';

class _LyricsTransport extends BaseAudioHandler implements MusifyAudioHandler {
  final ticks = StreamController<PositionData>.broadcast();
  Duration position = Duration.zero;
  Duration clipStart = Duration.zero;
  bool sourceReady = true;

  @override
  Stream<PositionData> get positionDataStream => ticks.stream;
  @override
  PositionData get currentPositionData =>
      PositionData(position, position, const Duration(minutes: 2));
  @override
  Duration? lyricsClockPosition(String itemId, {Duration? position}) =>
      sourceReady && itemId == mediaItem.value?.id
      ? (position ?? this.position) + clipStart
      : null;

  @override
  Future<void> seekLyrics(String itemId, Duration originalPosition) async {
    if (itemId == mediaItem.value?.id) {
      clipStart = Duration.zero;
      position = originalPosition;
    }
  }

  @override
  Future<void> skipToNext({bool playWhenReady = true}) async {}
  @override
  Future<void> skipToPrevious({bool playWhenReady = true}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _seedLyrics(MediaItem song, String linePrefix) async {
  final timestamps = [
    for (var second = 1; second <= 40; second++)
      '[00:${second.toString().padLeft(2, '0')}.00]$linePrefix $second',
  ].join('\n');
  final client = MockClient(
    (request) async => http.Response(
      jsonEncode([
        {
          'trackName': song.title,
          'artistName': song.artist,
          'duration': song.duration!.inSeconds,
          'syncedLyrics': timestamps,
        },
      ]),
      200,
    ),
  );
  final lyrics = await LyricsManager(client: client).fetchLyricsResult(
    TrackInfo(
      title: song.title,
      artist: song.artist!,
      duration: song.duration,
      videoId: song.extras!['ytid'] as String,
    ),
  );
  expect(lyrics?.isSynced, isTrue);
}

void main() {
  testWidgets(
    'Full Lyrics follows the decoded clock at entry, after seeks and track changes',
    (tester) async {
      const first = MediaItem(
        id: 'entry-a',
        title: 'Fixture alpha',
        artist: 'Singer',
        duration: Duration(minutes: 2),
        extras: {'ytid': 'fixture-a'},
      );
      const second = MediaItem(
        id: 'entry-b',
        title: 'Fixture beta',
        artist: 'Singer',
        duration: Duration(minutes: 2),
        extras: {'ytid': 'fixture-b'},
      );
      final folder = await tester.runAsync(() async {
        final folder = Directory.systemTemp.createTempSync('full-lyrics-');
        Hive.init(folder.path);
        await Hive.openBox<dynamic>('settings');
        await _seedLyrics(first, 'Alpha');
        await _seedLyrics(second, 'Beta');
        return folder;
      });
      addTearDown(() async {
        LyricsManager.clearCache();
        await Hive.close();
        folder?.deleteSync(recursive: true);
      });

      final handler = _LyricsTransport()
        ..position = const Duration(seconds: 23);
      handler.mediaItem.add(first);
      handler.playbackState.add(
        PlaybackState(
          playing: true,
          processingState: AudioProcessingState.ready,
        ),
      );
      audioHandler = handler;
      addTearDown(handler.ticks.close);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => openFullLyrics(context, first),
                child: const Text('Lyrics'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Lyrics'));
      await tester.pumpAndSettle();

      Color? lineColor(String text) =>
          DefaultTextStyle.of(tester.element(find.text(text))).style.color;
      final viewport = find.byType(Scrollable);
      double scrollOffset() =>
          tester.state<ScrollableState>(viewport).position.pixels;

      expect(lineColor('Alpha 23'), Colors.white);
      expect(lineColor('Alpha 22'), isNot(Colors.white));
      expect(scrollOffset(), greaterThan(400));

      // No PositionData event: Full Lyrics still samples the matching source.
      handler.position = const Duration(seconds: 24);
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpAndSettle();
      expect(lineColor('Alpha 24'), Colors.white);
      expect(lineColor('Alpha 23'), isNot(Colors.white));

      // Touch scrolling momentarily takes precedence over karaoke follow.
      final followOffset = scrollOffset();
      final gesture = await tester.startGesture(tester.getCenter(viewport));
      await gesture.moveBy(const Offset(0, 24));
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.moveBy(const Offset(0, 75));
      await tester.pump(const Duration(milliseconds: 150));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(scrollOffset(), lessThan(followOffset));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(scrollOffset(), closeTo(followOffset, 1));

      // Moving to a clipped range still uses the original song timestamp.
      handler
        ..clipStart = const Duration(seconds: 32)
        ..position = const Duration(seconds: 1);
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpAndSettle();
      expect(lineColor('Alpha 33'), Colors.white);

      handler
        ..clipStart = Duration.zero
        ..position = Duration.zero;
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpAndSettle();
      expect(lineColor('Alpha 1'), isNot(Colors.white));
      expect(scrollOffset(), 0);

      // Optimistic Next changes metadata before the native source is ready.
      handler
        ..sourceReady = false
        ..position = const Duration(seconds: 28)
        ..mediaItem.add(second);
      await tester.pumpAndSettle();
      expect(find.text('Alpha 1'), findsNothing);
      expect(lineColor('Beta 28'), isNot(Colors.white));
      expect(scrollOffset(), 0);

      handler
        ..sourceReady = true
        ..position = const Duration(seconds: 17);
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpAndSettle();
      expect(lineColor('Beta 17'), Colors.white);
      expect(scrollOffset(), greaterThan(0));

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
