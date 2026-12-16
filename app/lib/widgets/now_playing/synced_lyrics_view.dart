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
import 'package:material_ui/material_ui.dart';
import 'package:musify/main.dart';
import 'package:musify/models/position_data.dart';
import 'package:musify/services/lyrics/lyrics_models.dart';

/// Shows time-synced lyrics: the current line is highlighted and kept in view,
/// tapping a line seeks to it, and the timing can be nudged with +/- buttons
/// when a lyrics file is slightly early or late.
class SyncedLyricsView extends StatefulWidget {
  const SyncedLyricsView({
    super.key,
    required this.lyrics,
    this.expanded = false,
    this.preview = false,
    this.trackId,
  });

  final Lyrics lyrics;
  final bool expanded;
  final bool preview;
  final String? trackId;

  @override
  State<SyncedLyricsView> createState() => _SyncedLyricsViewState();
}

class _SyncedLyricsViewState extends State<SyncedLyricsView> {
  static const Duration _offsetStep = Duration(milliseconds: 500);
  static const Duration _manualScrollPause = Duration(seconds: 4);
  static const Duration _scrollDuration = Duration(milliseconds: 280);
  static const Duration _clockSamplePeriod = Duration(milliseconds: 100);
  static const Duration _clockJumpThreshold = Duration(milliseconds: 1500);

  final _lyricsScroll = ScrollController();
  StreamSubscription<PositionData>? _positionSubscription;
  StreamSubscription<PlaybackState>? _playbackSubscription;
  Timer? _clockTimer;
  Timer? _resumeFollowTimer;
  bool _manuallyScrolling = false;
  bool _scrollScheduled = false;
  bool _jumpOnNextScroll = false;
  Duration? _selectedPosition(Duration position) {
    final id = widget.trackId;
    return id == null
        ? position
        : audioHandler.lyricsClockPosition(id, position: position);
  }

  List<GlobalKey> _lineKeys = const [];
  Duration? _position;
  Duration _offset = Duration.zero;
  int _activeIndex = -1;

  List<LyricLine> get _lines => widget.lyrics.synced ?? const <LyricLine>[];

  @override
  void initState() {
    super.initState();
    _prepareLines();
    _position = _selectedPosition(audioHandler.currentPositionData.position);
    _activeIndex = _computeActiveIndex();
    _positionSubscription = audioHandler.positionDataStream.listen((data) {
      // A queued event can belong to the previous clip. For a selected track
      // sample the audio source identified by that track's media tag instead.
      _sampleClock(eventPosition: data.position);
    });
    if (widget.trackId != null) {
      _playbackSubscription = audioHandler.playbackState.listen((state) {
        _sampleClock();
        _updateClockTimer(state);
      });
    }
    _scheduleScrollToActive(animate: false);
  }

  @override
  void didUpdateWidget(SyncedLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.lyrics, widget.lyrics) ||
        oldWidget.trackId != widget.trackId ||
        oldWidget.preview != widget.preview) {
      _prepareLines();
      _offset = Duration.zero;
      _position = _selectedPosition(audioHandler.currentPositionData.position);
      _activeIndex = _computeActiveIndex();
      _resumeFollowing();
      _scheduleScrollToActive(animate: false);
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _resumeFollowTimer?.cancel();
    unawaited(_positionSubscription?.cancel());
    unawaited(_playbackSubscription?.cancel());
    _lyricsScroll.dispose();
    super.dispose();
  }

  void _prepareLines() {
    _lineKeys = widget.preview
        ? const []
        : List<GlobalKey>.generate(_lines.length, (_) => GlobalKey());
  }

  int _computeActiveIndex() {
    final position = _position;
    return position == null
        ? -1
        : widget.lyrics.lineIndexAt(position + _offset);
  }

  void _updateClockTimer(PlaybackState state) {
    // Full Lyrics uses the same source clock as playback. Coarse or
    // deduplicated transport events can otherwise miss short lyric cues,
    // particularly immediately after a seek or when a clip changes.
    if (widget.expanded &&
        state.playing &&
        state.processingState == AudioProcessingState.ready) {
      _clockTimer ??= Timer.periodic(_clockSamplePeriod, (_) => _sampleClock());
    } else {
      _clockTimer?.cancel();
      _clockTimer = null;
    }
  }

  void _sampleClock({Duration? eventPosition}) {
    if (!mounted) return;
    final previous = _position;
    final position = _selectedPosition(
      widget.trackId == null && eventPosition != null
          ? eventPosition
          : audioHandler.currentPositionData.position,
    );
    _position = position;
    final jumped =
        previous != null &&
        position != null &&
        (position - previous).abs() >= _clockJumpThreshold;
    if (jumped) _resumeFollowing();
    final index = _computeActiveIndex();
    if (index == _activeIndex && !jumped) return;
    if (index != _activeIndex) setState(() => _activeIndex = index);
    _scheduleScrollToActive(animate: !jumped && previous != null);
  }

  void _resumeFollowing() {
    _resumeFollowTimer?.cancel();
    _resumeFollowTimer = null;
    _manuallyScrolling = false;
  }

  bool _onLyricsScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if ((notification is ScrollStartNotification &&
            notification.dragDetails != null) ||
        (notification is ScrollUpdateNotification &&
            notification.dragDetails != null) ||
        (notification is OverscrollNotification &&
            notification.dragDetails != null)) {
      _resumeFollowTimer?.cancel();
      _manuallyScrolling = true;
    } else if (notification is ScrollEndNotification && _manuallyScrolling) {
      _resumeFollowTimer?.cancel();
      _resumeFollowTimer = Timer(_manualScrollPause, () {
        _resumeFollowing();
        // Catch up even if playback has not crossed another cue yet.
        _scheduleScrollToActive();
      });
    }
    return false;
  }

  void _scheduleScrollToActive({bool animate = true}) {
    if (widget.preview) return;
    _jumpOnNextScroll |= !animate;
    if (_scrollScheduled) return;
    _scrollScheduled = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _scrollScheduled = false;
        final jump = _jumpOnNextScroll;
        _jumpOnNextScroll = false;
        if (!mounted || _manuallyScrolling || !_lyricsScroll.hasClients) return;
        if (_activeIndex < 0) {
          // A backwards seek before the first timed line shows the beginning.
          // An unresolved clock during a track change must not move this view.
          if (_position != null && _lyricsScroll.offset != 0) {
            _lyricsScroll.jumpTo(0);
          }
          return;
        }
        if (_activeIndex >= _lineKeys.length) return;

        final line = _lineKeys[_activeIndex].currentContext?.findRenderObject();
        if (line == null || !line.attached) return;

        // Only move the lyrics viewport, never the surrounding player.
        unawaited(
          _lyricsScroll.position.ensureVisible(
            line,
            alignment: 0.4,
            duration: jump || MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : _scrollDuration,
            curve: Curves.easeOutCubic,
          ),
        );
      })
      // Resume-follow and seeking can schedule a scroll without a state
      // change. A post-frame callback alone does not request a frame.
      ..ensureVisualUpdate();
  }

  void _changeOffset(Duration delta) {
    setState(() {
      _offset = delta == Duration.zero ? Duration.zero : _offset + delta;
      _activeIndex = _computeActiveIndex();
    });
    _resumeFollowing();
    _scheduleScrollToActive();
  }

  void _seekToLine(LyricLine line) {
    final target = line.start - _offset;
    final seekTo = target.isNegative ? Duration.zero : target;
    final id = widget.trackId;
    _resumeFollowing();
    final seek = id == null
        ? audioHandler.seek(seekTo)
        : audioHandler.seekLyrics(id, seekTo);
    unawaited(
      seek.then((_) {
        if (!mounted) return;
        _sampleClock();
        _scheduleScrollToActive(animate: false);
      }),
    );
  }

  String get _offsetLabel {
    if (_offset == Duration.zero) return '0.0s';
    final seconds = _offset.inMilliseconds / 1000;
    return '${seconds > 0 ? '+' : ''}${seconds.toStringAsFixed(1)}s';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textColor = colorScheme.onSurface;
    final lines = _lines;

    if (widget.preview) {
      final motion = !MediaQuery.disableAnimationsOf(context);
      final current = _activeIndex;
      final line = current < 0 || current >= lines.length
          ? '♪'
          : lines[current].text.trim();
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: AnimatedSwitcher(
            duration: motion
                ? const Duration(milliseconds: 245)
                : Duration.zero,
            reverseDuration: motion
                ? const Duration(milliseconds: 110)
                : Duration.zero,
            switchInCurve: const Interval(.46, 1, curve: Curves.easeOut),
            switchOutCurve: Curves.easeOut,
            transitionBuilder: (child, animation) =>
                FadeTransition(opacity: animation, child: child),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.center,
              children: [
                if (previous.isNotEmpty) ExcludeSemantics(child: previous.last),
                if (current != null) current,
              ],
            ),
            child: line.isEmpty || line == '♪'
                ? Icon(
                    Icons.music_note_rounded,
                    key: const ValueKey('lokify-instrumental-note'),
                    color: textColor.withValues(alpha: .75),
                  )
                : Text(
                    line,
                    key: ValueKey(('lokify-live-line', current)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 21,
                      height: 1.28,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      shadows: [Shadow(color: Colors.black54, blurRadius: 3)],
                    ),
                  ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: _onLyricsScroll,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Keep the beginning tight under the track heading. The
                // bottom inset still lets the final timed line rise into view.
                final bottomPadding = constraints.maxHeight * 0.4;
                return SingleChildScrollView(
                  controller: _lyricsScroll,
                  primary: false,
                  padding: EdgeInsets.fromLTRB(
                    20,
                    widget.expanded ? 0 : 8,
                    20,
                    bottomPadding,
                  ),
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: widget.expanded
                        ? CrossAxisAlignment.stretch
                        : CrossAxisAlignment.center,
                    children: [
                      for (var i = 0; i < lines.length; i++)
                        _buildLine(i, lines[i], textColor),
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Text(
                          '© ${widget.lyrics.source}',
                          style: TextStyle(
                            fontSize: 12,
                            color: textColor.withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
        _buildOffsetControls(textColor),
      ],
    );
  }

  Widget _buildLine(int index, LyricLine line, Color baseColor) {
    final isActive = index == _activeIndex;
    return GestureDetector(
      key: _lineKeys[index],
      behavior: HitTestBehavior.opaque,
      onTap: () => _seekToLine(line),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: DefaultTextStyle(
          style: TextStyle(
            fontSize: widget.expanded ? 27 : 20,
            height: 1.4,
            fontWeight: isActive ? FontWeight.w800 : FontWeight.w500,
            color: isActive ? Colors.white : baseColor.withValues(alpha: .45),
            shadows: isActive
                ? const [Shadow(color: Colors.black54, blurRadius: 3)]
                : null,
          ),
          textAlign: widget.expanded ? TextAlign.start : TextAlign.center,
          child: Text(line.text.isEmpty ? '♪' : line.text),
        ),
      ),
    );
  }

  Widget _buildOffsetControls(Color color) {
    final dimmed = color.withValues(alpha: 0.6);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            color: dimmed,
            icon: const Icon(FluentIcons.subtract_24_regular),
            onPressed: () => _changeOffset(-_offsetStep),
          ),
          GestureDetector(
            onTap: () => _changeOffset(Duration.zero),
            child: Text(
              _offsetLabel,
              style: TextStyle(fontSize: 12, color: dimmed),
            ),
          ),
          IconButton(
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            color: dimmed,
            icon: const Icon(FluentIcons.add_24_regular),
            onPressed: () => _changeOffset(_offsetStep),
          ),
        ],
      ),
    );
  }
}
