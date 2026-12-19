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
import 'package:material_ui/material_ui.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/main.dart';
import 'package:musify/widgets/flip_card.dart';
import 'package:musify/widgets/home_playback_tint.dart';
import 'package:musify/widgets/liquid_glass.dart';
import 'package:musify/widgets/now_playing/bottom_actions_row.dart';
import 'package:musify/widgets/now_playing/now_playing_artwork.dart';
import 'package:musify/widgets/now_playing/now_playing_controls.dart';
import 'package:musify/widgets/playback_icon_button.dart';
import 'package:musify/widgets/player_vertical_swipe.dart';
import 'package:musify/widgets/queue_list_view.dart';

const nowPlayingRouteName = '/now-playing';
final _openNowPlayingNavigators = <NavigatorState>{};

/// Puts the full player above the shell (and its mini player and tab bar).
/// The optional builder lets the navigation behavior be tested independently
/// of platform audio plugins.
void showNowPlaying(BuildContext context, {WidgetBuilder? pageBuilder}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  if (!_openNowPlayingNavigators.add(navigator)) return;

  // Drop an active text field before pushing over the shell. Otherwise the
  // nested tab's focus history restores the field (and IME) on player pop.
  FocusManager.instance.primaryFocus?.unfocus();

  unawaited(
    navigator
        .push<void>(
          PageRouteBuilder<void>(
            settings: const RouteSettings(name: nowPlayingRouteName),
            pageBuilder: (context, _, _) =>
                pageBuilder?.call(context) ?? const NowPlayingPage(),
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
        )
        .whenComplete(() {
          _openNowPlayingNavigators.remove(navigator);
        }),
  );
}

class NowPlayingPage extends StatefulWidget {
  const NowPlayingPage({super.key});

  @override
  State<NowPlayingPage> createState() => _NowPlayingPageState();
}

class _NowPlayingPageState extends State<NowPlayingPage> {
  final _lyricsController = FlipCardController();
  bool _dragStartedAtTop = false;
  double _pull = 0;

  void _minimize() {
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).maybePop();
    }
  }

  void _openQueue() {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) => FractionallySizedBox(
          heightFactor: .78,
          child: LiquidGlass(
            radius: 30,
            frosted: true,
            dense: true,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  const _PlayerGrabber(),
                  Expanded(child: QueueWidget()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _onPlayerScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification is ScrollStartNotification) {
      _dragStartedAtTop =
          notification.dragDetails != null &&
          notification.metrics.extentBefore <= 1;
      _pull = 0;
    } else if (notification is ScrollEndNotification) {
      _dragStartedAtTop = false;
    }
    if (!_dragStartedAtTop) return false;

    if (notification is OverscrollNotification &&
        notification.dragDetails != null &&
        notification.overscroll < 0) {
      _pull -= notification.overscroll;
    } else if (notification is ScrollUpdateNotification &&
        notification.metrics.pixels < notification.metrics.minScrollExtent &&
        notification.dragDetails != null) {
      _pull += notification.dragDetails!.delta.dy;
    } else if (notification.metrics.extentBefore > 1) {
      // Scrolling into the lyrics is not a swipe to minimize.
      _dragStartedAtTop = false;
    }
    if (_pull >= PlayerVerticalSwipe.distance) {
      _dragStartedAtTop = false;
      _minimize();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final screenWidth = size.width;
    final baseIconSize = screenWidth < 360
        ? 36.0
        : screenWidth < 400
        ? 40.0
        : 44.0;
    final miniIconSize = screenWidth < 360 ? 18.0 : 22.0;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: StreamBuilder<MediaItem?>(
          stream: audioHandler.mediaItem,
          builder: (context, snapshot) {
            if (snapshot.data == null || !snapshot.hasData) {
              return Column(
                children: [
                  _buildAppBar(context, null),
                  const Expanded(
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
              );
            }
            final metadata = snapshot.data!;
            return Stack(
              fit: StackFit.expand,
              children: [
                HomePlaybackTint(
                  artwork: metadata.artUri,
                  active: true,
                  fadeAt: .96,
                  ambient: true,
                ),
                Column(
                  children: [
                    _buildAppBar(
                      context,
                      metadata.extras?['playbackOriginTitle']?.toString(),
                      onQueue: _openQueue,
                    ),
                    Expanded(
                      child: NotificationListener<ScrollNotification>(
                        onNotification: _onPlayerScroll,
                        child: _PlayerLayout(
                          metadata: metadata,
                          size: size,
                          adjustedIconSize: baseIconSize,
                          adjustedMiniIconSize: miniIconSize,
                          lyricsController: _lyricsController,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildAppBar(
    BuildContext context,
    String? originTitle, {
    VoidCallback? onQueue,
  }) => PlayerVerticalSwipe(
    up: false,
    onSwipe: _minimize,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 5, 16, 7),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: IconButton(
              key: const ValueKey('lokify-player-back'),
              iconSize: 30,
              color: Theme.of(context).colorScheme.onSurface,
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              icon: const Icon(Icons.keyboard_arrow_down_rounded),
              onPressed: () => Navigator.maybePop(context),
            ),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Now playing',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontSize: 13,
                    letterSpacing: .35,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (originTitle != null && originTitle.isNotEmpty)
                  Text(
                    originTitle,
                    key: const ValueKey('lokify-playback-origin'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            width: 48,
            child: onQueue == null
                ? null
                : IconButton(
                    key: const ValueKey('friday-player-queue'),
                    icon: const Icon(Icons.queue_music_rounded),
                    tooltip: context.l10n!.queue,
                    onPressed: onQueue,
                  ),
          ),
        ],
      ),
    ),
  );
}

class _PlayerLayout extends StatelessWidget {
  const _PlayerLayout({
    required this.metadata,
    required this.size,
    required this.adjustedIconSize,
    required this.adjustedMiniIconSize,
    required this.lyricsController,
  });

  final MediaItem metadata;
  final Size size;
  final double adjustedIconSize, adjustedMiniIconSize;
  final FlipCardController lyricsController;

  @override
  Widget build(BuildContext context) {
    final isLive = metadata.extras?['isLive'] == true;
    final showLyrics = !isLive;
    final colors = Theme.of(context).colorScheme;
    void fullLyrics() => openFullLyrics(context, metadata);
    final actions = BottomActionsRow(
      metadata: metadata,
      iconSize: adjustedMiniIconSize,
      lyricsController: lyricsController,
      pills: true,
      onLyrics: fullLyrics,
    );
    final controls = isLive
        ? Column(
            children: [
              Text(
                metadata.title,
                style: Theme.of(context).textTheme.titleLarge,
                maxLines: 2,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              actions,
              const SizedBox(height: 12),
              Center(
                child: PlaybackIconButton(
                  iconSize: 34,
                  iconColor: colors.surface,
                  backgroundColor: colors.onSurface,
                ),
              ),
            ],
          )
        : NowPlayingControls(
            size: size,
            audioId: metadata.extras?['ytid'],
            adjustedIconSize: adjustedIconSize,
            adjustedMiniIconSize: adjustedMiniIconSize,
            metadata: metadata,
            immersive: true,
            songActions: actions,
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 650 && size.width > size.height;
        final coverWidth = (constraints.maxWidth * (wide ? .44 : 1) - 32).clamp(
          114.0,
          510.0,
        );
        // Keep enough room for the first lyrics under the controls instead
        // of reserving a blank, full-viewport "above the fold" page.
        final reserved = wide
            ? (showLyrics ? 126.0 : 32.0)
            : (showLyrics ? 348.0 : 285.0);
        final cover = (constraints.maxHeight - reserved).clamp(
          114.0,
          coverWidth,
        );
        final artwork = Center(
          child: NowPlayingArtwork(
            key: const ValueKey('lokify-player-artwork'),
            size: size,
            metadata: metadata,
            lyricsController: lyricsController,
            coverSize: cover,
            onLyrics: showLyrics ? fullLyrics : null,
          ),
        );
        final glassControls = Padding(
          padding: EdgeInsets.fromLTRB(
            constraints.maxWidth < 360 ? 4 : 12,
            18,
            constraints.maxWidth < 360 ? 4 : 12,
            12,
          ),
          child: controls,
        );
        final front = wide
            ? Row(
                children: [
                  Expanded(child: artwork),
                  const SizedBox(width: 26),
                  Expanded(child: glassControls),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [artwork, const SizedBox(height: 18), glassControls],
              );
        return CustomScrollView(
          key: const PageStorageKey<String>('lokify-player-manual-scroll'),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 980 : 540),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                    child: Align(alignment: Alignment.topCenter, child: front),
                  ),
                ),
              ),
            ),
            if (showLyrics)
              SliverToBoxAdapter(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                      child: LiquidGlass(
                        radius: 24,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: _InlineLyrics(
                          metadata: metadata,
                          onExpand: fullLyrics,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _InlineLyrics extends StatelessWidget {
  const _InlineLyrics({required this.metadata, required this.onExpand});

  final MediaItem metadata;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: context.l10n!.lyrics,
    child: GestureDetector(
      key: const ValueKey('lokify-inline-lyrics'),
      behavior: HitTestBehavior.opaque,
      onTap: onExpand,
      child: SizedBox(
        height: MediaQuery.textScalerOf(context).scale(108).clamp(104.0, 180.0),
        child: IgnorePointer(
          child: NowPlayingLyrics(
            key: ValueKey(metadata.id),
            metadata: metadata,
            preview: true,
          ),
        ),
      ),
    ),
  );
}

void openFullLyrics(BuildContext context, MediaItem metadata) {
  Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'lokify-full-lyrics'),
      builder: (_) => _FullLyrics(initialSong: metadata),
    ),
  );
}

class _FullLyrics extends StatelessWidget {
  const _FullLyrics({required this.initialSong});
  final MediaItem initialSong;

  @override
  Widget build(BuildContext context) => StreamBuilder<MediaItem?>(
    stream: audioHandler.mediaItem,
    initialData: initialSong,
    builder: (context, snapshot) {
      final song = snapshot.data ?? initialSong;
      final colors = Theme.of(context).colorScheme;
      return Scaffold(
        backgroundColor: colors.surface,
        body: Stack(
          fit: StackFit.expand,
          children: [
            HomePlaybackTint(artwork: song.artUri, active: true, fadeAt: 1),
            SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    key: const ValueKey('lokify-full-lyrics-track'),
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                    child: LiquidGlass(
                      radius: 30,
                      dense: true,
                      child: Row(
                        children: [
                          BackButton(color: colors.onSurface),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    context.l10n!.lyrics,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                  Text(
                                    song.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  if (song.artist case final artist?
                                      when artist.trim().isNotEmpty)
                                    Text(
                                      artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: NowPlayingLyrics(
                      key: ValueKey('full-lyrics-${song.id}'),
                      metadata: song,
                      expanded: true,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _PlayerGrabber extends StatelessWidget {
  const _PlayerGrabber();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 4),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.outline,
        borderRadius: BorderRadius.circular(4),
      ),
      child: const SizedBox(width: 36, height: 4),
    ),
  );
}
