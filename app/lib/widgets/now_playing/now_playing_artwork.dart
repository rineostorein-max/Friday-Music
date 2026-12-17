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
import 'package:musify/widgets/glass_modal.dart';
import 'package:musify/constants/app_brand.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/main.dart';
import 'package:musify/services/common_services.dart';
import 'package:musify/services/local_files_service.dart';
import 'package:musify/services/lyrics/lyrics_models.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/utilities/async_loader.dart';
import 'package:musify/utilities/mediaitem.dart';
import 'package:musify/widgets/flip_card.dart';
import 'package:musify/widgets/friday_artwork_shimmer.dart';
import 'package:musify/widgets/now_playing/synced_lyrics_view.dart';
import 'package:musify/widgets/song_artwork.dart';
import 'package:share_plus/share_plus.dart';

class NowPlayingArtwork extends StatelessWidget {
  const NowPlayingArtwork({
    super.key,
    required this.size,
    required this.metadata,
    required this.lyricsController,
    this.coverSize,
    this.onLyrics,
  });
  final Size size;
  final MediaItem metadata;
  final FlipCardController lyricsController;
  final double? coverSize;
  final VoidCallback? onLyrics;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final screenWidth = size.width;
    final screenHeight = size.height;
    final isLandscape = screenWidth > screenHeight;
    final isDesktop = screenWidth > 800;
    final imageSize =
        coverSize ??
        (isDesktop
            ? screenHeight * 0.38
            : isLandscape
            ? screenHeight * 0.45
            : screenWidth < 360
            ? screenWidth * 0.75
            : screenWidth < 600
            ? screenWidth * 0.80
            : screenWidth * 0.65);

    final borderRadius = coverSize == null ? 24.0 : 12.0;
    final canShowLyrics =
        !offlineMode.value &&
        !(metadata.extras?['isLive'] ?? false) &&
        !isLocalSongId(metadata.extras?['ytid']);
    final cover = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.15),
            blurRadius: 24,
            offset: const Offset(0, 8),
            spreadRadius: 2,
          ),
        ],
      ),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(borderRadius),
            child: StreamBuilder<PlaybackState>(
              stream: audioHandler.playbackState.distinct(
                (previous, current) =>
                    previous.processingState == current.processingState,
              ),
              initialData: audioHandler.playbackState.value,
              builder: (context, snapshot) {
                // Do not start a large cover download while the player is
                // still resolving/loading the selected stream.
                if (isMediaArtworkPending(metadata) ||
                    snapshot.data?.processingState ==
                        AudioProcessingState.loading) {
                  return SizedBox.square(
                    dimension: imageSize,
                    child: FridayArtworkShimmer(borderRadius: borderRadius),
                  );
                }
                return SongArtworkWidget(
                  metadata: metadata,
                  fullResolution: true,
                  size: imageSize,
                  errorWidgetIconSize: size.width / 8,
                  borderRadius: borderRadius,
                );
              },
            ),
          ),
          Positioned(
            right: 10,
            bottom: 10,
            child: _AudioQualityBadge(metadata: metadata),
          ),
        ],
      ),
    );
    if (coverSize != null) {
      final lyrics = canShowLyrics ? onLyrics : null;
      if (lyrics == null) return cover;
      return Semantics(
        button: true,
        label: context.l10n!.lyrics,
        child: GestureDetector(
          onTap: lyrics,
          behavior: HitTestBehavior.opaque,
          child: cover,
        ),
      );
    }
    return FlipCard(
      rotateSide: RotateSide.right,
      onTapFlipping: canShowLyrics,
      controller: lyricsController,
      frontWidget: cover,
      backWidget: Container(
        width: imageSize,
        height: imageSize,
        decoration: BoxDecoration(
          color: colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(borderRadius),
          boxShadow: [
            BoxShadow(
              color: colorScheme.shadow.withValues(alpha: 0.15),
              blurRadius: 24,
              offset: const Offset(0, 8),
              spreadRadius: 2,
            ),
          ],
        ),
        child: NowPlayingLyrics(metadata: metadata),
      ),
    );
  }
}

/// Fetches and caches lyrics lazily per song.
class NowPlayingLyrics extends StatefulWidget {
  const NowPlayingLyrics({
    super.key,
    required this.metadata,
    this.expanded = false,
    this.preview = false,
  });
  final MediaItem metadata;
  final bool expanded;
  final bool preview;

  @override
  State<NowPlayingLyrics> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<NowPlayingLyrics> {
  String? _resolvedKey;
  late Future<Lyrics?> _lyricsFuture;

  @override
  void initState() {
    super.initState();
    _resolveIfNeeded();
  }

  @override
  void didUpdateWidget(NowPlayingLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    _resolveIfNeeded();
  }

  void _resolveIfNeeded() {
    if (offlineMode.value ||
        isLocalSongId(widget.metadata.extras?['ytid']) ||
        (widget.metadata.extras?['ytid']?.toString() ?? '').isEmpty) {
      _resolvedKey = null;
      _lyricsFuture = Future.value();
      return;
    }
    final id = widget.metadata.extras?['ytid']?.toString();
    final key =
        '$id|${widget.metadata.duration?.inSeconds}|${widget.metadata.artist}|${widget.metadata.title}';
    if (key == _resolvedKey) return;
    _resolvedKey = key;
    _lyricsFuture = getSongLyricsResult(
      widget.metadata.artist,
      widget.metadata.title,
      duration: widget.metadata.duration,
      album: widget.metadata.album,
      videoId: id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    Widget unavailable() {
      final label = Localizations.localeOf(context).languageCode == 'en'
          ? 'No lyrics'
          : context.l10n!.lyricsNotAvailable;
      if (widget.preview) {
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.music_note_rounded, color: colorScheme.onSurfaceVariant),
            Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ],
        );
      }
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Align(
          alignment: Alignment.topCenter,
          child: Text(
            label,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }

    return AsyncLoader<Lyrics?>(
      key: ValueKey((widget.metadata.id, _resolvedKey)),
      future: _lyricsFuture,
      loadingWidget: widget.preview
          ? const Center(
              child: SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : const Center(child: CircularProgressIndicator()),
      emptyWidget: unavailable(),
      errorBuilder: (ctx, error, stack) => unavailable(),
      builder: (context, lyrics) {
        if (lyrics == null || lyrics.isEmpty) return unavailable();

        // Re-evaluated when the setting changes, so toggling it takes effect
        // without reloading the lyrics.
        final body = ValueListenableBuilder<bool>(
          valueListenable: syncedLyricsEnabled,
          builder: (context, syncedEnabled, _) {
            if (lyrics.isSynced && syncedEnabled) {
              return SyncedLyricsView(
                key: ValueKey(widget.metadata.id),
                lyrics: lyrics,
                trackId: widget.metadata.id,
                expanded: widget.expanded,
                preview: widget.preview,
              );
            }

            if (widget.preview) {
              // There is no source clock mapping for these lines, or timed
              // display is disabled. Never pin unrelated opening lines.
              return Center(
                child: Icon(
                  Icons.music_note_rounded,
                  key: const ValueKey('lokify-untimed-note'),
                  color: colorScheme.onSurfaceVariant,
                ),
              );
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 3, 20, 12),
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: widget.expanded
                    ? CrossAxisAlignment.stretch
                    : CrossAxisAlignment.center,
                children: [
                  if (!lyrics.isSynced)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Timing unavailable',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: colorScheme.onSurfaceVariant),
                      ),
                    ),
                  SelectableText(
                    formatPlainLyrics(lyrics),
                    style: TextStyle(
                      fontSize: widget.expanded ? 24 : 18,
                      fontWeight: FontWeight.w500,
                      color: colorScheme.onSurfaceVariant,
                      height: 1.6,
                    ),
                    textAlign: widget.expanded
                        ? TextAlign.start
                        : TextAlign.center,
                  ),
                ],
              ),
            );
          },
        );
        if (!widget.expanded) return body;
        return Column(
          children: [
            Expanded(child: body),
            TextButton.icon(
              onPressed: () => _selectLyrics(context, lyrics),
              icon: const Icon(FluentIcons.share_24_regular, size: 18),
              label: Text(context.l10n!.share),
            ),
          ],
        );
      },
    );
  }

  Future<void> _selectLyrics(BuildContext context, Lyrics lyrics) async {
    final lines = lyrics.text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    if (lines.isEmpty) return;
    final picked = <int>{};
    final result = await showGlassBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (modal) => FractionallySizedBox(
        heightFactor: .83,
        child: StatefulBuilder(
          builder: (context, setChoice) => Column(
            children: [
              ListTile(
                title: const Text('Select lyrics'),
                subtitle: const Text('Choose up to four lines to share'),
                trailing: IconButton(
                  icon: const Icon(FluentIcons.dismiss_24_regular),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: () => Navigator.pop(modal),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: lines.length,
                  itemBuilder: (_, i) => CheckboxListTile(
                    value: picked.contains(i),
                    title: Text(lines[i]),
                    onChanged: picked.length < 4 || picked.contains(i)
                        ? (value) => setChoice(() {
                            if (value ?? false) {
                              picked.add(i);
                            } else {
                              picked.remove(i);
                            }
                          })
                        : null,
                  ),
                ),
              ),
              SafeArea(
                top: false,
                minimum: const EdgeInsets.all(14),
                child: FilledButton.icon(
                  onPressed: picked.isEmpty
                      ? null
                      : () {
                          final ordered = picked.toList()..sort();
                          Navigator.pop(
                            modal,
                            '${ordered.map((i) => lines[i]).join('\n')}\n\n'
                            '— ${widget.metadata.title} · ${widget.metadata.artist ?? appDisplayName}',
                          );
                        },
                  icon: const Icon(FluentIcons.share_24_regular),
                  label: Text(context.l10n!.share),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (result == null || !context.mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        text: result,
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }
}

typedef _AudioQualityInfo = ({int bitrateKbps, String codec});

String _normalizeCodec(String codec) => switch (codec) {
  final c when c.startsWith('opus') => 'Opus',
  final c when c.startsWith('mp4a') => 'AAC',
  final c => c,
};

/// Resolves a song's stored or playback audio quality, or null if unavailable.
Future<_AudioQualityInfo?> _resolveAudioQuality(String ytid) async {
  if (isLocalSongId(ytid)) return null;
  final offlineSong = getOfflineSongByYtid(ytid);
  final offlineBitrate = offlineSong['audioBitrateKbps'] as int?;
  final offlineCodec = offlineSong['audioCodec'] as String?;
  if (offlineBitrate != null && offlineCodec != null) {
    return (bitrateKbps: offlineBitrate, codec: _normalizeCodec(offlineCodec));
  }
  if (offlineSong.isNotEmpty || offlineMode.value) return null;

  // Free for a song that is playing: the stream it picked is already resolved
  // and cached, so this reads it back instead of asking YouTube again.
  final stream = await fetchBestAudioStream(ytid);
  if (stream == null) return null;

  return (
    bitrateKbps: stream.bitrate.kiloBitsPerSecond.round(),
    codec: _normalizeCodec(stream.audioCodec),
  );
}

/// Shows the current song's resolved audio bitrate and codec.
class _AudioQualityBadge extends StatefulWidget {
  const _AudioQualityBadge({required this.metadata});
  final MediaItem metadata;

  @override
  State<_AudioQualityBadge> createState() => _AudioQualityBadgeState();
}

class _AudioQualityBadgeState extends State<_AudioQualityBadge> {
  String? _resolvedYtid;
  Future<_AudioQualityInfo?>? _infoFuture;

  @override
  void initState() {
    super.initState();
    _resolveIfNeeded();
  }

  @override
  void didUpdateWidget(_AudioQualityBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    _resolveIfNeeded();
  }

  void _resolveIfNeeded() {
    final ytid = widget.metadata.extras?['ytid']?.toString();
    if (ytid == _resolvedYtid) return;
    _resolvedYtid = ytid;

    final shouldResolve =
        showAudioQualityBadge.value && ytid != null && ytid.isNotEmpty;
    _infoFuture = shouldResolve ? _resolveAudioQuality(ytid) : null;
  }

  @override
  Widget build(BuildContext context) {
    final infoFuture = _infoFuture;
    if (infoFuture == null) return const SizedBox.shrink();

    return FutureBuilder<_AudioQualityInfo?>(
      future: infoFuture,
      builder: (context, snapshot) {
        final info = snapshot.data;
        if (info == null) return const SizedBox.shrink();

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '${info.bitrateKbps} kbps • ${info.codec}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      },
    );
  }
}
