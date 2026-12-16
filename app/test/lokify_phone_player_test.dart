import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/localization/app_localizations.dart';
import 'package:musify/main.dart' show audioHandler;
import 'package:musify/models/position_data.dart';
import 'package:musify/screens/now_playing_page.dart';
import 'package:musify/services/audio_service.dart';
import 'package:musify/services/common_services.dart'
    show lastFetchedLyrics, userLikedSongsList, userOfflineSongs;
import 'package:musify/services/lyrics/lyrics_models.dart';
import 'package:musify/services/settings_manager.dart' show offlineMode;
import 'package:musify/widgets/hero_play_pause.dart';
import 'package:musify/widgets/home_playback_tint.dart';
import 'package:musify/widgets/liquid_glass.dart';
import 'package:musify/widgets/mini_player.dart';
import 'package:musify/widgets/now_playing/bottom_actions_row.dart';
import 'package:musify/widgets/now_playing/now_playing_artwork.dart';
import 'package:musify/widgets/now_playing/synced_lyrics_view.dart';
import 'package:musify/widgets/playback_icon_button.dart';

class _PlayerFixture extends BaseAudioHandler implements MusifyAudioHandler {
  int playCount = 0;
  bool selectedClockReady = true;

  @override
  bool lyricsClockMatches(String itemId) =>
      selectedClockReady && mediaItem.value?.id == itemId;
  Duration selectedClockPosition = Duration.zero;
  Duration? clipStart;

  @override
  Duration? lyricsClockPosition(String itemId, {Duration? position}) =>
      lyricsClockMatches(itemId)
      ? originalLyricsPosition(selectedClockPosition, clipStart: clipStart)
      : null;

  int dismissCount = 0;
  @override
  Stream<PlaybackState> get playbackStateStream => playbackState.stream;
  @override
  Future<void> dismissMiniPlayer(String itemId) async {
    if (mediaItem.value?.id != itemId) return;
    dismissCount++;
    playbackState.add(PlaybackState());
    mediaItem.add(null);
  }

  final positions = StreamController<PositionData>.broadcast();
  @override
  Future<void> skipToNext({bool playWhenReady = true}) async {}
  @override
  Future<void> skipToPrevious({bool playWhenReady = true}) async {}
  @override
  bool get hasNext => true;
  @override
  bool get canSkipToNext => hasNext;
  @override
  bool get hasPrevious => false;
  @override
  int get currentQueueIndex => 0;
  @override
  PositionData get currentPositionData => PositionData(
    const Duration(seconds: 8),
    const Duration(seconds: 30),
    const Duration(minutes: 4),
  );
  @override
  Stream<PositionData> get positionDataStream => positions.stream;
  @override
  Stream<List<Map>> get queueAsMapStream => Stream.value(const [
    {'ytid': 'sample', 'title': 'Malayalam example', 'artist': 'Artist'},
  ]);

  @override
  Future<void> play() async {
    playCount++;
    playbackState.add(
      PlaybackState(playing: true, processingState: AudioProcessingState.ready),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'phone player fits borderless lyrics below playback and supports both entry points',
    (tester) async {
      final folder = await tester.runAsync(() async {
        final temp = Directory.systemTemp.createTempSync('lokify-phone-');
        Hive.init(temp.path);
        for (final name in ['settings', 'user', 'userNoBackup']) {
          await Hive.openBox<dynamic>(name);
        }
        return temp;
      });
      addTearDown(() async {
        await Hive.close();
        folder?.deleteSync(recursive: true);
      });

      lastFetchedLyrics = 'Artist - Malayalam example|sample|0';
      addTearDown(() => lastFetchedLyrics = null);
      final handler = _PlayerFixture();
      audioHandler = handler;
      addTearDown(handler.positions.close);
      const song = MediaItem(
        id: 'sample',
        title: 'Malayalam example',
        artist: 'Artist',
        extras: {'ytid': 'sample', 'playbackOriginTitle': 'Malayalam Mix'},
      );
      handler.mediaItem.add(song);
      handler.queue.add(const [song]);
      handler.playbackState.add(
        PlaybackState(processingState: AudioProcessingState.ready),
      );

      tester.view.physicalSize = const Size(360, 820);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 34, bottom: 12);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: ThemeData(
            appBarTheme: const AppBarThemeData(toolbarHeight: 64),
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => const NowPlayingPage(),
                  ),
                ),
                child: const Text('Open player'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open player'));
      await tester.pumpAndSettle();
      expect(find.byType(NowPlayingArtwork), findsOneWidget);
      expect(find.text('Malayalam example'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(find.text('Queue'), findsNothing);
      expect(find.text('Download'), findsOneWidget);
      expect(find.byIcon(Icons.download_rounded), findsOneWidget);
      final playerBack = find.byKey(const ValueKey('lokify-player-back'));
      expect(
        find.descendant(
          of: playerBack,
          matching: find.byIcon(Icons.arrow_back_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(of: playerBack, matching: find.byType(LiquidGlass)),
        findsNothing,
      );

      final heading = find.text('Now playing');
      final origin = find.byKey(const ValueKey('lokify-playback-origin'));
      expect(tester.getCenter(heading).dx, closeTo(180, .01));
      expect(find.text('Malayalam Mix'), findsOneWidget);
      expect(tester.getCenter(origin).dx, closeTo(180, .01));
      expect(tester.getTopLeft(origin).dy, tester.getBottomLeft(heading).dy);
      expect(tester.widget<IconButton>(playerBack).iconSize, 30);
      expect(find.byIcon(Icons.ondemand_video_rounded), findsNothing);
      final actions = find.byType(BottomActionsRow);
      final like = find.descendant(
        of: actions,
        matching: find.byIcon(FluentIcons.heart_24_regular),
      );
      final timer = find.descendant(
        of: actions,
        matching: find.byIcon(FluentIcons.timer_24_regular),
      );
      expect(
        tester.getTopLeft(timer).dx,
        greaterThan(tester.getTopLeft(like).dx),
      );
      userLikedSongsList.value = [
        {'ytid': 'sample'},
      ];
      await tester.pumpAndSettle();
      expect(
        tester.widget<Icon>(find.byIcon(FluentIcons.heart_24_filled)).color,
        const Color(0xff22a447),
      );
      userLikedSongsList.value = [];
      await tester.pumpAndSettle();

      final inline = find.byKey(const ValueKey('lokify-inline-lyrics'));
      expect(inline.hitTestable(), findsOneWidget);
      expect(
        find.ancestor(of: inline, matching: find.byType(LiquidGlass)),
        findsNothing,
      );
      expect(
        find.descendant(of: inline, matching: find.text('No lyrics')),
        findsOneWidget,
      );
      final button = find.byType(PlaybackIconButton).first;
      expect(
        tester.getTopLeft(inline).dy - tester.getBottomLeft(button).dy,
        inInclusiveRange(0, 20),
      );
      await tester.tap(inline.hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byType(HomePlaybackTint), findsOneWidget);
      final fullLyrics = find.byWidgetPredicate(
        (w) => w is NowPlayingLyrics && w.expanded,
      );
      expect(fullLyrics, findsOneWidget);
      final track = find.byKey(const ValueKey('lokify-full-lyrics-track'));
      final header = find.byType(AppBar);
      expect(tester.getTopLeft(header).dy, closeTo(34, .01));
      expect(
        tester.getTopLeft(track).dy - tester.getBottomLeft(header).dy,
        inInclusiveRange(0, 3),
      );
      expect(
        tester.getTopLeft(fullLyrics).dy - tester.getBottomLeft(track).dy,
        inInclusiveRange(0, 3),
      );
      expect(
        find.descendant(of: track, matching: find.text('Malayalam example')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: track, matching: find.text('Artist')),
        findsOneWidget,
      );

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(inline.hitTestable(), findsOneWidget);
      await tester.tap(find.text('Lyrics').hitTestable());
      await tester.pumpAndSettle();
      expect(fullLyrics, findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Go to artist'), findsNothing);
      userOfflineSongs.value = [
        {'ytid': '11111111111'},
      ];
      offlineMode.value = true;
      handler.mediaItem.add(
        song.copyWith(id: 'saved-song', extras: {'ytid': '11111111111'}),
      );
      await tester.pumpAndSettle();
      expect(origin, findsNothing);
      final downloaded = find.text('Downloaded ✓');
      expect(downloaded, findsOneWidget);
      expect(
        tester
            .widget<LiquidGlass>(
              find
                  .ancestor(of: downloaded, matching: find.byType(LiquidGlass))
                  .first,
            )
            .selectedTint,
        const Color(0xff22a447),
      );
      expect(find.byIcon(Icons.download_done_rounded), findsOneWidget);
      expect(
        find.descendant(of: inline, matching: find.text('No lyrics')),
        findsOneWidget,
      );
      await tester.tap(playerBack);
      await tester.pumpAndSettle();
      expect(find.text('Open player'), findsOneWidget);
      userOfflineSongs.value = [];
      offlineMode.value = false;
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('hero glyph follows the playing state', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: LokifyHeroPlaybackIcon(playing: true)),
    );
    expect(find.byIcon(FluentIcons.pause_16_filled), findsOneWidget);
    await tester.pumpWidget(
      const MaterialApp(home: LokifyHeroPlaybackIcon(playing: false)),
    );
    expect(find.byIcon(FluentIcons.play_16_filled), findsOneWidget);
  });

  testWidgets('mini player dismisses only after hold and horizontal swipe', (
    tester,
  ) async {
    final handler = _PlayerFixture();
    audioHandler = handler;
    addTearDown(handler.positions.close);
    const song = MediaItem(id: 'gesture-fixture', title: 'Gesture song');
    handler.mediaItem.add(song);
    handler.queue.add(const [song]);
    handler.playbackState.add(
      PlaybackState(playing: true, processingState: AudioProcessingState.ready),
    );
    // Verify the hold, swipe and dismiss without touching the real service.
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          // The gesture test can settle independently from the continuously
          // animated playback indicator, which has its own motion test.
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const Scaffold(
          body: Align(alignment: Alignment.bottomCenter, child: MiniPlayer()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final miniScale = find.byKey(const ValueKey('lokify-mini-player-scale'));
    final metadata = find.text('Gesture song');
    expect(miniScale, findsOneWidget);

    var gesture = await tester.startGesture(tester.getCenter(metadata));
    await gesture.moveBy(const Offset(160, 0));
    await tester.pumpAndSettle();
    await gesture.up();
    expect(handler.dismissCount, 0);

    gesture = await tester.startGesture(tester.getCenter(metadata));
    await tester.pump(const Duration(milliseconds: 850));
    expect(tester.widget<AnimatedScale>(miniScale).scale, greaterThan(.92));
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.widget<AnimatedScale>(miniScale).scale, .92);
    await gesture.moveBy(const Offset(12, 42));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(handler.dismissCount, 0);
    expect(tester.widget<AnimatedScale>(miniScale).scale, 1);

    gesture = await tester.startGesture(tester.getCenter(metadata));
    await tester.pump(const Duration(milliseconds: 900));
    await gesture.moveBy(const Offset(-150, 5));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(handler.dismissCount, 1);
    expect(find.text('Gesture song'), findsNothing);
    expect(find.byType(NowPlayingPage), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('synced lyrics do not consume the old track clock', (
    tester,
  ) async {
    final handler = _PlayerFixture()..selectedClockReady = false;
    audioHandler = handler;
    addTearDown(handler.positions.close);
    handler.mediaItem.add(const MediaItem(id: 'target', title: 'Latest song'));
    final lyrics = Lyrics(
      source: 'fixture',
      synced: [
        const LyricLine(Duration.zero, 'Latest line'),
        const LyricLine(Duration(seconds: 7), 'Would match the old timestamp'),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SyncedLyricsView(
            lyrics: lyrics,
            preview: true,
            trackId: 'target',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.music_note_rounded), findsOneWidget);
    expect(find.text('Would match the old timestamp'), findsNothing);
    handler.selectedClockReady = true;
    handler.positions.add(
      PositionData(Duration.zero, Duration.zero, const Duration(minutes: 3)),
    );
    await tester.pumpAndSettle();
    final visible = find.text('Latest line');
    expect(visible, findsOneWidget);
    expect(tester.widget<Text>(visible).style?.color, Colors.white);

    // SponsorBlock advanced to a new clip, whose clock restarted at zero.
    handler.clipStart = const Duration(seconds: 7);
    handler.positions.add(
      PositionData(Duration.zero, Duration.zero, const Duration(minutes: 3)),
    );
    await tester.pumpAndSettle();
    expect(visible, findsNothing);
    expect(find.text('Would match the old timestamp'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('lyric time changes move only the inner view, not its parent', (
    tester,
  ) async {
    final handler = _PlayerFixture();
    audioHandler = handler;
    addTearDown(handler.positions.close);
    final outer = ScrollController();
    addTearDown(outer.dispose);
    final lyrics = Lyrics(
      source: 'fixture',
      synced: [
        for (var i = 0; i < 24; i++) LyricLine(Duration(seconds: i), 'Line $i'),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            controller: outer,
            child: Column(
              children: [
                const SizedBox(height: 480),
                SizedBox(height: 225, child: SyncedLyricsView(lyrics: lyrics)),
                const SizedBox(height: 360),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(outer.offset, 0);
    handler.positions.add(
      PositionData(
        const Duration(seconds: 19),
        const Duration(seconds: 24),
        const Duration(seconds: 24),
      ),
    );
    await tester.pumpAndSettle();
    final inner = tester.state<ScrollableState>(find.byType(Scrollable).last);
    expect(inner.position.pixels, greaterThan(0));
    expect(outer.offset, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'inline lyrics follow the track clock without moving the player',
    (tester) async {
      final handler = _PlayerFixture();
      audioHandler = handler;
      addTearDown(handler.positions.close);
      final outer = ScrollController();
      addTearDown(outer.dispose);
      final lyrics = Lyrics(
        source: 'fixture',
        synced: [
          for (var i = 0; i < 24; i++)
            LyricLine(Duration(seconds: i), 'Timed line $i'),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              controller: outer,
              child: Column(
                children: [
                  const SizedBox(height: 350),
                  SizedBox(
                    height: 106,
                    child: SyncedLyricsView(lyrics: lyrics, preview: true),
                  ),
                  const SizedBox(height: 370),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Timed line 8'), findsOneWidget);
      expect(find.text('Timed line 7'), findsNothing);
      expect(find.text('Timed line 9'), findsNothing);
      expect(tester.widget<Text>(find.text('Timed line 8')).maxLines, 2);
      expect(find.byType(Scrollable), findsOneWidget);
      handler.positions.add(
        PositionData(
          const Duration(seconds: 19),
          const Duration(seconds: 24),
          const Duration(seconds: 24),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Timed line 8'), findsNothing);
      expect(find.text('Timed line 18'), findsNothing);
      expect(find.text('Timed line 20'), findsNothing);
      expect(find.text('Timed line 19'), findsOneWidget);
      expect(outer.offset, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
