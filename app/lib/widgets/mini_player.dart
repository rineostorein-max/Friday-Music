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

import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/main.dart';
import 'package:musify/models/position_data.dart';
import 'package:musify/screens/now_playing_page.dart';
import 'package:musify/widgets/liquid_glass.dart';
import 'package:musify/widgets/marquee.dart';
import 'package:musify/widgets/mini_player_progress_ring.dart';
import 'package:musify/widgets/song_artwork.dart';
import 'package:rxdart/rxdart.dart';

typedef _PlayerSnapshot = ({MediaItem? item, PlaybackState playback});

class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key});

  static const double playerHeight = 72;
  static const double _borderRadius = 38;
  static const double _artworkSize = 52;
  static const double _artworkRadius = 28;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  // A queue-only edit (e.g. remove a pending track) can change the enabled
  // buttons without emitting new artwork or a different playback state.
  late final Stream<_PlayerSnapshot> _snapshots = Rx.combineLatest3(
    audioHandler.mediaItem,
    audioHandler.playbackState,
    audioHandler.queue,
    (MediaItem? item, PlaybackState playback, List<MediaItem> _) =>
        (item: item, playback: playback),
  );

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      child: StreamBuilder<_PlayerSnapshot>(
        stream: _snapshots,
        builder: (context, snapshot) {
          final data = snapshot.data;
          final metadata = data?.item;
          if (data == null || metadata == null) return const SizedBox.shrink();

          return _MiniPlayerBody(
            metadata: metadata,
            playbackState: data.playback,
            hasNext: audioHandler.canSkipToNext,
            hasPrevious: audioHandler.hasPrevious,
          );
        },
      ),
    );
  }
}

class _MiniPlayerBody extends StatefulWidget {
  const _MiniPlayerBody({
    required this.metadata,
    required this.playbackState,
    required this.hasNext,
    required this.hasPrevious,
  });

  final MediaItem metadata;
  final PlaybackState playbackState;
  final bool hasNext;
  final bool hasPrevious;

  @override
  State<_MiniPlayerBody> createState() => _MiniPlayerBodyState();
}

class _MiniPlayerBodyState extends State<_MiniPlayerBody> {
  static const double _swipeUpVelocity = -300;

  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  void _openNowPlaying() {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => const NowPlayingPage(),
        reverseTransitionDuration: const Duration(milliseconds: 250),
        transitionsBuilder: (_, animation, _, child) => SlideTransition(
          position: animation.drive(
            Tween(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).chain(CurveTween(curve: Curves.easeInOut)),
          ),
          child: child,
        ),
      ),
    );
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if ((details.primaryVelocity ?? 0) < _swipeUpVelocity) _openNowPlaying();
  }

  bool _dismissArmed = false;
  bool _dismissing = false;
  Offset _drag = Offset.zero;

  void _armDismiss(LongPressStartDetails _) {
    if (_dismissing) return;
    setState(() {
      _pressed = false;
      _dismissArmed = true;
      _drag = Offset.zero;
    });
  }

  void _moveDismiss(LongPressMoveUpdateDetails details) {
    if (!_dismissArmed || _dismissing) return;
    setState(() => _drag = details.offsetFromOrigin);
  }

  void _resetDismiss() {
    if (!_dismissArmed || _dismissing) return;
    setState(() {
      _dismissArmed = false;
      _drag = Offset.zero;
    });
  }

  void _endDismiss(LongPressEndDetails _) {
    if (!_dismissArmed || _dismissing) return;
    final threshold = (MediaQuery.sizeOf(context).width * .24).clamp(
      72.0,
      124.0,
    );
    if (_drag.dx.abs() < threshold || _drag.dx.abs() <= 1.25 * _drag.dy.abs()) {
      _resetDismiss();
      return;
    }
    setState(() => _dismissing = true);
    unawaited(_dismiss());
  }

  Future<void> _dismiss() async {
    try {
      await audioHandler.dismissMiniPlayer(widget.metadata.id);
    } finally {
      if (mounted) {
        setState(() {
          _dismissing = false;
          _dismissArmed = false;
          _drag = Offset.zero;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final metadata = widget.metadata;
    final interactiveWidth = MediaQuery.sizeOf(context).width;

    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              () => LongPressGestureRecognizer(
                duration: const Duration(milliseconds: 900),
              ),
              (recognizer) => recognizer
                ..onLongPressStart = _armDismiss
                ..onLongPressMoveUpdate = _moveDismiss
                ..onLongPressEnd = _endDismiss
                ..onLongPressCancel = _resetDismiss,
            ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: _openNowPlaying,
        onVerticalDragEnd: _onVerticalDragEnd,
        child: AnimatedSlide(
          offset: _dismissing
              ? Offset(_drag.dx.sign, 0)
              : Offset(_drag.dx / interactiveWidth, 0),
          duration: _dismissArmed && !_dismissing
              ? Duration.zero
              : const Duration(milliseconds: 155),
          curve: Curves.easeOutCubic,
          child: AnimatedScale(
            key: const ValueKey('lokify-mini-player-scale'),
            scale: _dismissArmed ? .92 : (_pressed ? .98 : 1),
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            child: SizedBox(
              height: MiniPlayer.playerHeight,
              child: LiquidGlass(
                radius: MiniPlayer._borderRadius,
                selected: widget.playbackState.playing,
                frosted: true,
                shadow: true,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    _Artwork(
                      metadata: metadata,
                      processingState: widget.playbackState.processingState,
                    ),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        switchInCurve: Curves.easeIn,
                        switchOutCurve: Curves.easeOut,
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.centerLeft,
                          children: [...previous, if (current != null) current],
                        ),
                        transitionBuilder: (child, animation) =>
                            FadeTransition(opacity: animation, child: child),
                        child: _Metadata(
                          key: ValueKey(metadata.id),
                          title: metadata.title,
                          artist: metadata.artist,
                        ),
                      ),
                    ),
                    _Controls(
                      playbackState: widget.playbackState,
                      hasNext: widget.hasNext,
                      hasPrevious: widget.hasPrevious,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({required this.metadata, required this.processingState});

  final MediaItem metadata;
  final AudioProcessingState processingState;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 9),
      child: Stack(
        alignment: Alignment.center,
        children: [
          _buildArtwork(context),
          RepaintBoundary(
            child: StreamBuilder<PositionData>(
              stream: audioHandler.positionDataStream,
              builder: (context, _) {
                // Re-read the position for the current source: a queued
                // position event can arrive after the selected artwork changes.
                final progress =
                    processingState == AudioProcessingState.loading ||
                        processingState == AudioProcessingState.idle ||
                        !audioHandler.lyricsClockMatches(metadata.id)
                    ? 0.0
                    : miniPlayerProgress(
                        audioHandler.currentPositionData,
                        fallbackDuration: metadata.duration,
                        completed:
                            processingState == AudioProcessingState.completed,
                      );
                return MiniPlayerProgressRing(
                  size: MiniPlayer._artworkSize + 6,
                  progress: progress,
                  trackColor: colors.surfaceContainerHighest,
                  progressColor: colors.primary,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildArtwork(BuildContext context) => Hero(
    tag: 'now_playing_artwork',
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MiniPlayer._artworkRadius),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.shadow.withValues(alpha: 0.1),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: SongArtworkWidget(
        metadata: metadata,
        size: MiniPlayer._artworkSize,
        errorWidgetIconSize: 24,
        borderRadius: MiniPlayer._artworkRadius,
      ),
    ),
  );
}

class _Metadata extends StatelessWidget {
  const _Metadata({required this.title, required this.artist, super.key});

  final String title;
  final String? artist;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasArtist = artist != null && artist!.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MarqueeWidget(
            manualScrollEnabled: false,
            animationDuration: const Duration(seconds: 8),
            backDuration: const Duration(seconds: 2),
            pauseDuration: const Duration(seconds: 2),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colorScheme.secondary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.1,
              ),
            ),
          ),
          if (hasArtist) ...[
            const SizedBox(height: 2),
            Text(
              artist!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.playbackState,
    required this.hasNext,
    required this.hasPrevious,
  });

  final PlaybackState playbackState;
  final bool hasNext;
  final bool hasPrevious;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _CircularControl(
          name: 'previous',
          tooltip: context.l10n?.skipToPrevious ?? 'Previous track',
          onPressed: hasPrevious
              ? () {
                  if (audioHandler.hasPrevious) {
                    unawaited(audioHandler.skipToPrevious());
                  }
                }
              : null,
          icon: FluentIcons.previous_24_filled,
        ),
        _PlayButton(playbackState: playbackState),
        _CircularControl(
          name: 'next',
          tooltip: context.l10n?.skipToNext ?? 'Next track',
          onPressed: hasNext
              ? () {
                  if (audioHandler.canSkipToNext) {
                    unawaited(audioHandler.skipToNext());
                  }
                }
              : null,
          icon: FluentIcons.next_24_filled,
        ),
      ],
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.playbackState});

  final PlaybackState playbackState;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final processingState = playbackState.processingState;
    final isPlaying = playbackState.playing;
    final isLoading =
        processingState == AudioProcessingState.loading ||
        processingState == AudioProcessingState.buffering;
    final isCompleted = processingState == AudioProcessingState.completed;

    final IconData icon;
    final VoidCallback onPressed;
    if (isCompleted) {
      icon = FluentIcons.arrow_counterclockwise_24_filled;
      onPressed = audioHandler.playAgain;
    } else if (isPlaying) {
      icon = FluentIcons.pause_16_filled;
      onPressed = audioHandler.pause;
    } else {
      icon = FluentIcons.play_16_filled;
      onPressed = audioHandler.play;
    }

    return _CircularControl(
      name: 'play-pause',
      icon: icon,
      onPressed: isLoading ? null : onPressed,
      foregroundColor: colorScheme.primary,
      paused: !isPlaying && !isLoading && !isCompleted,
      loading: isLoading,
    );
  }
}

/// A common visual plate and accessible tap target keep the three buttons
/// aligned even when a skip action is disabled or playback is buffering.
class _CircularControl extends StatelessWidget {
  const _CircularControl({
    required this.name,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.foregroundColor,
    this.paused = false,
    this.loading = false,
  });

  final String name;
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? foregroundColor;
  final bool paused;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          IgnorePointer(
            child: SizedBox.square(
              key: paused
                  ? const ValueKey('lokify-mini-player-paused-outline')
                  : null,
              dimension: 40,
              child: DecoratedBox(
                key: ValueKey('lokify-mini-player-circle-$name'),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors.secondaryContainer,
                  border: Border.all(
                    color: paused
                        ? Colors.white
                        : colors.outline.withValues(alpha: 0.7),
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
          if (loading)
            SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
              ),
            )
          else
            Positioned.fill(
              child: IconButton(
                tooltip: tooltip,
                onPressed: onPressed,
                color: foregroundColor ?? colors.onSecondaryContainer,
                splashColor: Colors.transparent,
                highlightColor: Colors.transparent,
                hoverColor: Colors.transparent,
                icon: Icon(icon, size: 22),
              ),
            ),
        ],
      ),
    );
  }
}
