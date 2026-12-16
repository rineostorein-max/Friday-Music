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

import 'package:audio_service/audio_service.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/widgets/glass_modal.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/main.dart';
import 'package:musify/services/common_services.dart';
import 'package:musify/services/local_files_service.dart';
import 'package:musify/services/playlist_download_service.dart';
import 'package:musify/services/playlists_manager.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/utilities/flutter_toast.dart';
import 'package:musify/utilities/mediaitem.dart';
import 'package:musify/utilities/playlist_dialogs.dart';
import 'package:musify/widgets/liquid_glass.dart';

class BottomActionsRow extends StatefulWidget {
  const BottomActionsRow({
    super.key,
    required this.metadata,
    required this.iconSize,
    required this.lyricsController,
    this.pills = false,
    this.onLyrics,
  });
  final MediaItem metadata;
  final double iconSize;
  final dynamic lyricsController;
  final bool pills;
  final VoidCallback? onLyrics;

  @override
  State<BottomActionsRow> createState() => _BottomActionsRowState();
}

class _BottomActionsRowState extends State<BottomActionsRow> {
  late final ValueNotifier<bool> _songLikeStatus;
  late final ValueNotifier<bool> _songOfflineStatus;
  String? get audioId => widget.metadata.extras?['ytid']?.toString();
  bool get isRadioStation => widget.metadata.extras?['isLive'] == true;
  bool get isLocalFile => isLocalSongId(audioId);

  @override
  void initState() {
    super.initState();
    if (isRadioStation) {
      _songLikeStatus = ValueNotifier<bool>(isRadioStationLiked(audioId ?? ''));
      userLikedRadioStations.addListener(_syncRadioLikeStatus);
    } else {
      _songLikeStatus = ValueNotifier<bool>(isSongAlreadyLiked(audioId));
      userLikedSongsList.addListener(_syncLikeStatus);
    }
    _songOfflineStatus = ValueNotifier<bool>(isSongAlreadyOffline(audioId));
    userOfflineSongs.addListener(_syncOfflineStatus);
  }

  final _offlineOperations = <String>{};

  Future<void> _setOffline(MediaItem metadata, String id, bool remove) async {
    if (_offlineOperations.contains(id)) return;
    if (remove) {
      final loc = context.l10n!;
      final ok = await showGlassDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(loc.removeOffline),
          content: Text(metadata.title),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(loc.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(loc.confirm),
            ),
          ],
        ),
      );
      if (!mounted || ok != true || audioId != id || !_songOfflineStatus.value)
        return;
    }
    if (!_offlineOperations.add(id)) return;
    setState(() {});
    var ok = false;
    try {
      ok = remove
          ? await OfflinePlaylistService().removeSongFromOfflineAndResync(id)
          : await makeSongOffline(mediaItemToMap(metadata));
    } catch (error) {
      logger.log('Error toggling offline status', error: error);
    } finally {
      _offlineOperations.remove(id);
      if (mounted) {
        _syncOfflineStatus();
        setState(() {});
        if (!ok && audioId == id)
          showToast(context, context.l10n!.downloadFailed);
      }
    }
  }

  Widget _buildOfflineAction(
    BuildContext context,
    ColorScheme colors,
    double size,
  ) {
    final id = audioId;
    if (_offlineOperations.contains(id)) {
      const progress = SizedBox.square(
        dimension: 17,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          semanticsLabel: 'Downloading',
        ),
      );
      return widget.pills
          ? TextButton.icon(
              onPressed: null,
              icon: progress,
              label: const Text('Downloading…'),
            )
          : const Padding(padding: EdgeInsets.all(12), child: progress);
    }
    return ValueListenableBuilder<bool>(
      valueListenable: _songOfflineStatus,
      builder: (context, saved, _) {
        final label = saved ? 'Downloaded ✓' : context.l10n!.download;
        final icon = saved
            ? Icons.download_done_rounded
            : Icons.download_rounded;
        final onPressed =
            id == null || id.isEmpty || (!saved && offlineMode.value)
            ? null
            : () => _setOffline(widget.metadata, id, saved);
        return widget.pills
            ? _pill(
                colors,
                icon,
                label,
                onPressed,
                active: saved,
                selectedTint: saved ? const Color(0xff22a447) : null,
              )
            : IconButton(
                icon: Icon(
                  icon,
                  color: saved ? colors.primary : colors.onSurfaceVariant,
                ),
                iconSize: size,
                tooltip: label,
                onPressed: onPressed,
              );
      },
    );
  }

  void _syncLikeStatus() {
    final newStatus = isSongAlreadyLiked(audioId);
    if (_songLikeStatus.value != newStatus) {
      _songLikeStatus.value = newStatus;
    }
  }

  void _syncRadioLikeStatus() {
    final newStatus = isRadioStationLiked(audioId ?? '');
    if (_songLikeStatus.value != newStatus) {
      _songLikeStatus.value = newStatus;
    }
  }

  void _syncOfflineStatus() {
    final newStatus = isSongAlreadyOffline(audioId);
    if (_songOfflineStatus.value != newStatus) {
      _songOfflineStatus.value = newStatus;
    }
  }

  @override
  void didUpdateWidget(BottomActionsRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldAudioId = oldWidget.metadata.extras?['ytid']?.toString();
    final oldIsRadioStation = oldWidget.metadata.extras?['isLive'] == true;
    final likeSourceChanged = oldIsRadioStation != isRadioStation;

    if (likeSourceChanged) {
      if (oldIsRadioStation) {
        userLikedRadioStations.removeListener(_syncRadioLikeStatus);
      } else {
        userLikedSongsList.removeListener(_syncLikeStatus);
      }

      if (isRadioStation) {
        userLikedRadioStations.addListener(_syncRadioLikeStatus);
      } else {
        userLikedSongsList.addListener(_syncLikeStatus);
      }
    }

    if (likeSourceChanged || oldAudioId != audioId) {
      _songLikeStatus.value = isRadioStation
          ? isRadioStationLiked(audioId ?? '')
          : isSongAlreadyLiked(audioId);
    }
    if (oldAudioId != audioId) {
      _songOfflineStatus.value = isSongAlreadyOffline(audioId);
    }
  }

  @override
  void dispose() {
    if (isRadioStation) {
      userLikedRadioStations.removeListener(_syncRadioLikeStatus);
    } else {
      userLikedSongsList.removeListener(_syncLikeStatus);
    }
    userOfflineSongs.removeListener(_syncOfflineStatus);
    _songLikeStatus.dispose();
    _songOfflineStatus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = context.l10n!;

    final screenWidth = MediaQuery.sizeOf(context).width;
    final responsiveIconSize = screenWidth < 360
        ? widget.iconSize * 0.85
        : widget.iconSize;

    final actions = <Widget>[
      if (!isRadioStation && !isLocalFile)
        _buildOfflineAction(context, colorScheme, responsiveIconSize),
      if (!isRadioStation)
        _buildSimpleActionButton(
          context: context,
          icon: FluentIcons.text_quote_24_regular,
          colorScheme: colorScheme,
          size: responsiveIconSize,
          onPressed: widget.onLyrics ?? widget.lyricsController.flipcard,
          tooltip: l10n.lyrics,
        ),
      if (!offlineMode.value && !isRadioStation && !isLocalFile)
        _buildPlaylistAction(context, colorScheme, responsiveIconSize),
      if (!offlineMode.value && !isLocalFile) ...[
        _buildActionButton(
          context: context,
          icon: FluentIcons.heart_24_regular,
          activeIcon: FluentIcons.heart_24_filled,
          colorScheme: colorScheme,
          size: responsiveIconSize,
          statusNotifier: _songLikeStatus,
          activeColor: const Color(0xff22a447),
          onPressed: () async {
            final id = audioId;
            if (id == null) return;

            final originalValue = _songLikeStatus.value;
            _songLikeStatus.value = !originalValue;

            try {
              if (isRadioStation) {
                if (originalValue) {
                  await removeRadioStationFromLiked(id);
                } else {
                  await addRadioStationToLiked(id);
                }
              } else {
                await updateSongLikeStatus(
                  audioId,
                  !originalValue,
                  songData: mediaItemToMap(widget.metadata),
                );
              }
            } catch (e) {
              _songLikeStatus.value = originalValue; // revert on failure
              logger.log('Error toggling like status', error: e);
            }
          },
          tooltip: l10n.likedSongs,
        ),
      ],
      _buildSleepTimerButton(context, colorScheme, responsiveIconSize),
    ];

    if (widget.pills) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final action in actions)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: action,
              ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: actions,
      ),
    );
  }

  Widget _buildPlaylistAction(
    BuildContext context,
    ColorScheme colors,
    double size,
  ) => ListenableBuilder(
    listenable: Listenable.merge([userCustomPlaylists, userPlaylistFolders]),
    builder: (context, _) {
      final id = audioId;
      final saved =
          id != null &&
          id.isNotEmpty &&
          getUserCustomPlaylists().any((playlist) {
            final tracks = playlist['list'];
            return tracks is List &&
                tracks.whereType<Map>().any(
                  (song) => song['ytid']?.toString() == id,
                );
          });
      // Darker amber keeps the text legible on the light theme.
      final tint = colors.brightness == Brightness.dark
          ? const Color(0xffffd54f)
          : const Color(0xff866600);
      final label = context.l10n!.addToPlaylist;
      const icon = FluentIcons.album_add_24_regular;
      void addToPlaylist() => showAddToPlaylistDialog(
        context,
        song: mediaItemToMap(widget.metadata),
      );

      return Semantics(
        selected: saved,
        child: widget.pills
            ? _pill(
                colors,
                icon,
                label,
                addToPlaylist,
                active: saved,
                selectedTint: saved ? tint : null,
                foregroundColor: saved ? tint : null,
              )
            : IconButton(
                icon: Icon(icon),
                color: saved ? tint : colors.onSurfaceVariant,
                iconSize: size,
                tooltip: label,
                onPressed: addToPlaylist,
              ),
      );
    },
  );

  Widget _buildActionButton({
    required BuildContext context,
    required IconData icon,
    required IconData activeIcon,
    required ColorScheme colorScheme,
    required double size,
    required ValueNotifier<bool> statusNotifier,
    required VoidCallback? onPressed,
    Color? activeColor,
    String? tooltip,
  }) {
    return ValueListenableBuilder<bool>(
      valueListenable: statusNotifier,
      builder: (_, isActive, __) {
        if (widget.pills) {
          return _pill(
            colorScheme,
            isActive ? activeIcon : icon,
            tooltip ?? '',
            onPressed,
            active: isActive,
            iconColor: isActive ? activeColor : null,
          );
        }
        return IconButton(
          icon: Icon(
            isActive ? activeIcon : icon,
            color: isActive
                ? (activeColor ?? colorScheme.primary)
                : colorScheme.onSurfaceVariant,
          ),
          iconSize: size,
          tooltip: tooltip,
          style: IconButton.styleFrom(
            backgroundColor: isActive
                ? (activeColor ?? colorScheme.primary).withValues(alpha: 0.15)
                : Colors.transparent,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: onPressed,
        );
      },
    );
  }

  Widget _buildSimpleActionButton({
    required BuildContext context,
    required IconData icon,
    required ColorScheme colorScheme,
    required double size,
    required VoidCallback onPressed,
    String? tooltip,
  }) {
    if (widget.pills) return _pill(colorScheme, icon, tooltip ?? '', onPressed);
    return IconButton(
      icon: Icon(icon, color: colorScheme.onSurfaceVariant),
      iconSize: size,
      tooltip: tooltip,
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: onPressed,
    );
  }

  Widget _pill(
    ColorScheme colors,
    IconData icon,
    String text,
    VoidCallback? onPressed, {
    bool active = false,
    Color? iconColor,
    Color? selectedTint,
    Color? foregroundColor,
  }) => LiquidGlass(
    radius: 24,
    selected: active,
    selectedTint: selectedTint,
    child: TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: foregroundColor ?? colors.onSurface,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        visualDensity: VisualDensity.compact,
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 17, color: iconColor),
      label: Text(text),
    ),
  );

  Widget _buildSleepTimerButton(
    BuildContext context,
    ColorScheme colorScheme,
    double size,
  ) {
    return ValueListenableBuilder<Duration?>(
      valueListenable: sleepTimerNotifier,
      builder: (_, value, __) {
        final isActive = value != null;
        return IconButton(
          icon: Icon(
            isActive
                ? FluentIcons.timer_24_filled
                : FluentIcons.timer_24_regular,
            color: isActive
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
          ),
          iconSize: size,
          tooltip: context.l10n!.sleepTimer,
          style: IconButton.styleFrom(
            backgroundColor: isActive
                ? colorScheme.primary.withValues(alpha: 0.15)
                : Colors.transparent,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: () {
            if (isActive) {
              audioHandler.cancelSleepTimer();
              sleepTimerNotifier.value = null;
              showToast(
                context,
                context.l10n!.sleepTimerCancelled,
                duration: const Duration(seconds: 1, milliseconds: 500),
              );
            } else {
              _showSleepTimerDialog(context);
            }
          },
        );
      },
    );
  }
}

void _showSleepTimerDialog(BuildContext context) {
  final colorScheme = Theme.of(context).colorScheme;

  showGlassDialog(
    context: context,
    builder: (context) {
      final duration = sleepTimerNotifier.value ?? Duration.zero;
      var hours = duration.inMinutes ~/ 60;
      var minutes = duration.inMinutes % 60;

      return StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(FluentIcons.timer_24_regular, color: colorScheme.primary),
                const SizedBox(width: 12),
                Text(
                  context.l10n!.sleepTimer,
                  style: TextStyle(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.l10n!.selectDuration,
                  style: TextStyle(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 24),
                _buildTimeSelector(
                  context: context,
                  label: context.l10n!.hours,
                  value: hours,
                  colorScheme: colorScheme,
                  onDecrement: () {
                    if (hours > 0) setState(() => hours--);
                  },
                  onIncrement: () => setState(() => hours++),
                ),
                const SizedBox(height: 16),
                _buildTimeSelector(
                  context: context,
                  label: context.l10n!.minutes,
                  value: minutes,
                  colorScheme: colorScheme,
                  onDecrement: () {
                    if (minutes > 0) setState(() => minutes--);
                  },
                  onIncrement: () {
                    if (minutes < 59) setState(() => minutes++);
                  },
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    ...[15, 30, 45, 60].map((mins) {
                      return ActionChip(
                        label: Text('$mins min'),
                        backgroundColor: colorScheme.surfaceContainerHighest,
                        labelStyle: TextStyle(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        onPressed: () {
                          setState(() {
                            hours = mins ~/ 60;
                            minutes = mins % 60;
                          });
                        },
                      );
                    }),
                    ActionChip(
                      label: Text(context.l10n!.endOfSong),
                      backgroundColor: colorScheme.surfaceContainerHighest,
                      labelStyle: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      onPressed: () {
                        audioHandler.setSleepTimerEndOfSong();
                        showToast(
                          context,
                          context.l10n!.sleepTimerSet,
                          duration: const Duration(
                            seconds: 1,
                            milliseconds: 500,
                          ),
                        );
                        Navigator.pop(context);
                      },
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                style: TextButton.styleFrom(
                  foregroundColor: colorScheme.onSurfaceVariant,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(context.l10n!.cancel),
              ),
              FilledButton(
                onPressed: () {
                  final duration = Duration(hours: hours, minutes: minutes);
                  if (duration.inSeconds > 0) {
                    audioHandler.setSleepTimer(duration);
                    showToast(
                      context,
                      context.l10n!.sleepTimerSet,
                      duration: const Duration(seconds: 1, milliseconds: 500),
                    );
                  }
                  Navigator.pop(context);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(context.l10n!.setTimer),
              ),
            ],
          );
        },
      );
    },
  );
}

Widget _buildTimeSelector({
  required BuildContext context,
  required String label,
  required int value,
  required ColorScheme colorScheme,
  required VoidCallback onDecrement,
  required VoidCallback onIncrement,
}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.w500,
            fontSize: 16,
          ),
        ),
        Row(
          children: [
            IconButton(
              icon: Icon(
                FluentIcons.line_horizontal_1_24_regular,
                color: colorScheme.onSurfaceVariant,
              ),
              style: IconButton.styleFrom(
                backgroundColor: colorScheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: onDecrement,
            ),
            Container(
              width: 48,
              alignment: Alignment.center,
              child: Text(
                '$value',
                style: TextStyle(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                ),
              ),
            ),
            IconButton(
              icon: Icon(
                FluentIcons.add_24_regular,
                color: colorScheme.onSurfaceVariant,
              ),
              style: IconButton.styleFrom(
                backgroundColor: colorScheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: onIncrement,
            ),
          ],
        ),
      ],
    ),
  );
}
