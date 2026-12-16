import 'dart:async';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/main.dart' show audioHandler;
import 'package:musify/models/position_data.dart';
import 'package:musify/services/audio_service.dart';
import 'package:musify/widgets/mini_player.dart';
import 'package:musify/widgets/mini_player_progress_ring.dart';

class _MiniFixture extends BaseAudioHandler implements MusifyAudioHandler {
  final updates = StreamController<PositionData>.broadcast();
  bool sourceReady = true;
  bool hasHistory = false;
  bool canRequestAutoplay = false;
  int previousTaps = 0;
  int nextTaps = 0;
  int playTaps = 0;
  PositionData position = PositionData(
    Duration.zero,
    Duration.zero,
    const Duration(seconds: 60),
  );

  @override
  Stream<PositionData> get positionDataStream => updates.stream;

  @override
  PositionData get currentPositionData => position;

  @override
  Stream<PlaybackState> get playbackStateStream => playbackState.stream;

  @override
  bool lyricsClockMatches(String itemId) =>
      sourceReady && mediaItem.value?.id == itemId;

  @override
  bool get hasPrevious =>
      hasHistory || (playbackState.value.queueIndex ?? 0) > 0;

  @override
  bool get canSkipToNext =>
      canRequestAutoplay ||
      (playbackState.value.queueIndex ?? 0) < queue.value.length - 1;

  @override
  Future<void> skipToNext({bool playWhenReady = true}) async {
    nextTaps++;
  }

  @override
  Future<void> skipToPrevious({bool playWhenReady = true}) async {
    previousTaps++;
  }

  @override
  Future<void> play() async {
    playTaps++;
    playbackState.add(playbackState.value.copyWith(playing: true));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'narrow mini player keeps equally spaced circles as controls change state',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final player = _MiniFixture();
      audioHandler = player;
      addTearDown(player.updates.close);
      const first = MediaItem(id: 'first', title: 'First');
      const next = MediaItem(id: 'next', title: 'Next');
      player.mediaItem.add(first);
      player.queue.add(const [first]);
      player.playbackState.add(
        PlaybackState(
          processingState: AudioProcessingState.ready,
          queueIndex: 0,
        ),
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: MiniPlayer())),
        ),
      );
      await tester.pumpAndSettle();
      final previousButton = find.byWidgetPredicate(
        (w) => w is IconButton && w.tooltip == 'Previous track',
      );
      final nextButton = find.byWidgetPredicate(
        (w) => w is IconButton && w.tooltip == 'Next track',
      );
      final play = find.byIcon(FluentIcons.play_16_filled);
      final outline = find.byKey(
        const ValueKey('lokify-mini-player-paused-outline'),
      );
      void expectCircles({required bool paused}) {
        final centers = <Offset>[];
        Color? commonFill;
        for (final name in ['previous', 'play-pause', 'next']) {
          final circle = find.byKey(
            ValueKey('lokify-mini-player-circle-$name'),
          );
          expect(tester.getSize(circle), const Size.square(40));
          centers.add(tester.getCenter(circle));
          final plate =
              tester.widget<DecoratedBox>(circle).decoration as BoxDecoration;
          expect(plate.shape, BoxShape.circle);
          expect(plate.color, isNotNull);
          commonFill ??= plate.color;
          expect(plate.color, commonFill);
          final border = (plate.border! as Border).top;
          expect(border.width, 1.5);
          if (name == 'play-pause' && paused) {
            expect(border.color, Colors.white);
          } else {
            final theme = Theme.of(tester.element(circle));
            expect(
              border.color,
              theme.colorScheme.outline.withValues(alpha: .7),
            );
          }
        }
        expect(centers[0].dy, centers[1].dy);
        expect(centers[1].dy, centers[2].dy);
        expect(centers[1].dx - centers[0].dx, 48);
        expect(centers[2].dx - centers[1].dx, 48);
      }

      expectCircles(paused: true);
      expect(previousButton, findsOneWidget);
      expect(nextButton, findsOneWidget);
      expect(
        tester.getCenter(previousButton).dx,
        lessThan(tester.getCenter(play).dx),
      );
      expect(
        tester.getCenter(nextButton).dx,
        greaterThan(tester.getCenter(play).dx),
      );
      expect(tester.widget<IconButton>(previousButton).onPressed, isNull);
      expect(tester.widget<IconButton>(nextButton).onPressed, isNull);
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: outline,
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration.shape, BoxShape.circle);
      expect((decoration.border! as Border).top.color, Colors.white);
      expect(find.byType(MiniPlayerProgressRing), findsOneWidget);

      player.queue.add(const [first, next]);
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(nextButton).onPressed, isNotNull);
      await tester.tap(nextButton);
      await tester.pumpAndSettle();
      expect(player.nextTaps, 1);

      player.queue.add(const [first]);
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(nextButton).onPressed, isNull);
      player.hasHistory = true;
      player.mediaItem.add(next);
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(previousButton).onPressed, isNotNull);
      await tester.tap(previousButton);
      await tester.pumpAndSettle();
      expect(player.previousTaps, 1);

      player.canRequestAutoplay = true;
      await tester.tap(play);
      await tester.pumpAndSettle();
      expect(player.playTaps, 1);
      expect(outline, findsNothing);
      expect(find.byIcon(FluentIcons.pause_16_filled), findsOneWidget);
      expect(tester.widget<IconButton>(nextButton).onPressed, isNotNull);
      expectCircles(paused: false);
      player.playbackState.add(
        player.playbackState.value.copyWith(
          processingState: AudioProcessingState.buffering,
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expectCircles(paused: false);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    },
  );

  testWidgets('mini player ring follows playback beside the album art', (
    tester,
  ) async {
    final player = _MiniFixture();
    audioHandler = player;
    addTearDown(player.updates.close);
    const first = MediaItem(id: 'first', title: 'First');
    const next = MediaItem(id: 'next', title: 'Next');
    player.mediaItem.add(first);
    player.queue.add([first, next]);
    player.playbackState.add(
      PlaybackState(playing: true, processingState: AudioProcessingState.ready),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: MiniPlayer())),
      ),
    );
    await tester.pumpAndSettle();
    final ringFinder = find.byType(MiniPlayerProgressRing);
    double progress() =>
        tester.widget<MiniPlayerProgressRing>(ringFinder).progress;
    expect(progress(), 0);
    expect(tester.getCenter(ringFinder), tester.getCenter(find.byType(Hero)));

    player.position = PositionData(
      const Duration(seconds: 30),
      Duration.zero,
      const Duration(seconds: 60),
    );
    player.updates.add(player.position);
    await tester.pumpAndSettle();
    expect(progress(), .5);
    player.sourceReady = false;
    player.mediaItem.add(next);
    player.playbackState.add(
      PlaybackState(
        processingState: AudioProcessingState.loading,
        queueIndex: 1,
      ),
    );
    // The Play/Pause button's loading spinner intentionally never settles.
    await tester.pump();
    await tester.pump();
    expect(progress(), 0);
    player.sourceReady = true;
    player.playbackState.add(
      PlaybackState(
        processingState: AudioProcessingState.completed,
        queueIndex: 1,
      ),
    );
    await tester.pumpAndSettle();
    expect(progress(), 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  test(
    'progress follows the playback clock, with safe zero and end states',
    () {
      PositionData sample(int position, int duration) => PositionData(
        Duration(seconds: position),
        Duration.zero,
        Duration(seconds: duration),
      );
      expect(miniPlayerProgress(sample(0, 100)), 0);
      expect(miniPlayerProgress(sample(33, 100)), .33);
      expect(miniPlayerProgress(sample(80, 100)), .8);
      expect(miniPlayerProgress(sample(24, 0)), 0);
      expect(miniPlayerProgress(sample(-1, 100)), 0);
      expect(miniPlayerProgress(sample(120, 100)), 1);
      expect(miniPlayerProgress(sample(98, 100), completed: true), 1);
      expect(
        miniPlayerProgress(
          sample(24, 0),
          fallbackDuration: const Duration(seconds: 100),
        ),
        .24,
      );
    },
  );

  test('ring starts at twelve and sweeps clockwise', () {
    const painter = MiniPlayerProgressPainter(
      progress: .25,
      trackColor: Colors.grey,
      progressColor: Colors.purple,
    );
    final rect = Rect.fromCircle(center: const Offset(29, 29), radius: 27.75);
    expect(
      (Canvas canvas) => painter.paint(canvas, const Size.square(58)),
      paints
        ..circle(color: Colors.grey)
        ..arc(
          rect: rect,
          startAngle: -math.pi / 2,
          sweepAngle: math.pi / 2,
          useCenter: false,
          color: Colors.purple,
        ),
    );
  });
}
