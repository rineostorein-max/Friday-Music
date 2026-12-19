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

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/widgets/friday_editorial_header.dart';
import 'package:musify/widgets/liquid_glass.dart';
import 'package:musify/widgets/glass_modal.dart';
import 'package:musify/constants/app_constants.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/main.dart' show logger;
import 'package:musify/services/playlist_download_service.dart';
import 'package:musify/services/playlists_manager.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/utilities/app_utils.dart';
import 'package:musify/utilities/async_loader.dart';
import 'package:musify/utilities/flutter_toast.dart';
import 'package:musify/utilities/offline_playlist_dialogs.dart';
import 'package:musify/utilities/playlist_dialogs.dart';
import 'package:musify/utilities/playlist_utils.dart';
import 'package:musify/widgets/confirmation_dialog.dart';
import 'package:musify/widgets/echo_discovery.dart';
import 'package:musify/widgets/mini_player_bottom_space.dart';
import 'package:musify/widgets/playlist_bar.dart';
import 'package:musify/widgets/section_header.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  _LibraryPageState createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  late Future<List<dynamic>> _addedPlaylistsFuture;

  @override
  void initState() {
    super.initState();
    _addedPlaylistsFuture = getUserPlaylistsForLibrary();
    userPlaylists.addListener(_refreshAddedPlaylists);
    userPlaylistFolders.addListener(_refreshAddedPlaylists);
    offlineMode.addListener(_onOfflineModeChanged);
  }

  @override
  void dispose() {
    userPlaylists.removeListener(_refreshAddedPlaylists);
    userPlaylistFolders.removeListener(_refreshAddedPlaylists);
    offlineMode.removeListener(_onOfflineModeChanged);
    super.dispose();
  }

  void _onOfflineModeChanged() {
    if (!offlineMode.value) _refreshAddedPlaylists();
  }

  void _refreshAddedPlaylists() {
    setState(() {
      _addedPlaylistsFuture = getUserPlaylistsForLibrary();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        pinnedPlaylistIds,
        offlineMode,
        userCustomPlaylists,
        userPlaylistFolders,
        offlinePlaylistService.offlinePlaylists,
        userLikedPlaylists,
        onlinePlaylists,
        userPlaylists,
      ]),
      builder: (context, _) => _buildLibrary(context),
    );
  }

  Widget _buildLibrary(BuildContext context) {
    return Scaffold(
      appBar: GlassAppBar(title: Text(context.l10n!.library)),
      body: Padding(
        padding: commonSingleChildScrollViewPadding,
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(4, 5, 4, 10),
                child: FridayEditorialHeader(
                  eyebrow: 'YOUR COLLECTION',
                  title: 'Make it yours',
                  description: 'Favorites, downloads and playlists in one place.',
                  icon: Icons.library_music_rounded,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: EchoLibraryShortcuts(
                onCreatePlaylist: _showCreateLocalPlaylistDialog,
              ),
            ),
            ..._buildPinnedSlivers(),
            ..._buildUserPlaylistsSlivers(),
            if (!offlineMode.value) ..._buildLikedPlaylistsSlivers(),
            ..._buildLikedArtistsSlivers(),
            const SliverMiniPlayerBottomSpace(),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildPinnedSlivers() {
    final ids = pinnedPlaylistIds.value;
    if (ids.isEmpty) return [];

    final isOff = offlineMode.value;
    final items = resolvePinnedPlaylists(ids).where((p) {
      return !isOff ||
          offlinePlaylistService.isPlaylistDownloaded(
            p['ytid']?.toString() ?? '',
          );
    }).toList();

    if (items.isEmpty) return [];

    return [
      SliverToBoxAdapter(
        child: SectionHeader(
          title: context.l10n!.pinnedPlaylists,
          icon: FluentIcons.pin_24_filled,
        ),
      ),
      _buildSliverPlaylistList(items),
    ];
  }

  List<Widget> _buildUserPlaylistsSlivers() {
    final colorScheme = Theme.of(context).colorScheme;

    final rawOfflinePlaylists = offlinePlaylistService.offlinePlaylists.value;
    final visibleOfflinePlaylists = rawOfflinePlaylists
        .where((p) => p is Map && !PlaylistUtils.isArtistPlaylist(p))
        .toList();
    // Present old folder-backed playlists as ordinary rows without moving
    // them on disk. Existing saved items and nested membership stay intact.
    final customPlaylists = <String, Map>{};
    for (final entry in getUserCustomPlaylists()) {
      final id = entry['ytid']?.toString();
      if (id != null && id.isNotEmpty) {
        customPlaylists.putIfAbsent(id, () => entry);
      }
    }
    final slivers = <Widget>[
      SliverToBoxAdapter(
        child: SectionHeader(
          title: context.l10n!.library,
          icon: FluentIcons.library_24_filled,
        ),
      ),
      if (customPlaylists.isNotEmpty)
        _buildSliverPlaylistList(
          customPlaylists.values.toList(),
          hasItemsBefore: true,
          localPlaylistMenu: true,
        )
      else
        SliverLayoutBuilder(
          builder: (context, constraints) => SliverToBoxAdapter(
            child: SizedBox(
              height:
                  (constraints.viewportMainAxisExtent -
                          2 * constraints.precedingScrollExtent)
                      .clamp(56.0, 1200.0),
              child: Center(
                child: Text(
                  'No playlists created yet',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                ),
              ),
            ),
          ),
        ),
    ];

    final offlinePlaylists = visibleOfflinePlaylists
        .where(
          (entry) => !customPlaylists.containsKey(entry['ytid']?.toString()),
        )
        .toList();

    if (offlinePlaylists.isNotEmpty) {
      slivers
        ..add(
          SliverToBoxAdapter(
            child: SectionHeader(
              title: context.l10n!.offlinePlaylists,
              icon: FluentIcons.cloud_off_24_filled,
            ),
          ),
        )
        ..add(
          _buildSliverPlaylistList(offlinePlaylists, isOfflinePlaylists: true),
        );
    }

    if (!offlineMode.value &&
        (userPlaylists.value.isNotEmpty ||
            userPlaylistFolders.value.any(
              (folder) => (folder['playlists'] as List? ?? []).any(
                (p) => p is Map && p['source'] == 'user-youtube',
              ),
            ))) {
      slivers.add(
        SliverToBoxAdapter(
          child: Column(
            children: [
              SectionHeader(
                title: context.l10n!.addedPlaylists,
                icon: FluentIcons.add_circle_24_filled,
                actionButton: IconButton(
                  padding: const EdgeInsets.only(right: 5),
                  onPressed: () => showCreatePlaylistDialog(context),
                  icon: Icon(
                    FluentIcons.add_24_regular,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              AsyncLoader<List<dynamic>>(
                future: _addedPlaylistsFuture,
                emptyWidget: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    context.l10n!.noPlaylistsAdded,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                builder: _buildPlaylistListView,
              ),
            ],
          ),
        ),
      );
    }

    return slivers;
  }

  List<Widget> _buildLikedPlaylistsSlivers() {
    final likedPlaylists = getLikedPlaylistItems();
    if (likedPlaylists.isEmpty) return [];
    return [
      SliverToBoxAdapter(
        child: SectionHeader(
          title: context.l10n!.likedPlaylists,
          icon: FluentIcons.heart_24_filled,
        ),
      ),
      _buildSliverPlaylistList(likedPlaylists),
    ];
  }

  List<Widget> _buildLikedArtistsSlivers() {
    final likedArtists = getLikedArtistItems(offlineOnly: offlineMode.value);
    if (likedArtists.isEmpty) return [];
    return [
      SliverToBoxAdapter(
        child: SectionHeader(
          title: context.l10n!.artist,
          icon: FluentIcons.person_24_filled,
        ),
      ),
      _buildSliverPlaylistList(likedArtists),
    ];
  }

  Widget _buildSliverPlaylistList(
    List playlists, {
    bool isOfflinePlaylists = false,
    bool hasItemsAfter = false,
    bool hasItemsBefore = false,
    bool localPlaylistMenu = false,
  }) {
    return SliverPadding(
      padding: hasItemsAfter ? EdgeInsets.zero : commonListViewBottomPadding,
      sliver: SliverList.builder(
        itemCount: playlists.length,
        itemBuilder: (BuildContext context, index) {
          final playlist = playlists[index];
          final isArtist = playlist['source']?.toString() == 'youtube-artist';
          final borderRadius = getItemBorderRadius(
            index,
            playlists.length,
            hasItemsBefore: hasItemsBefore,
            hasItemsAfter: hasItemsAfter,
          );
          return PlaylistBar(
            key: listItemKey('library_playlist', index, playlist),
            playlist['title'],
            localPlaylistMenu: localPlaylistMenu,
            playlistId: playlist['ytid'],
            playlistArtwork: playlist['image'],
            cubeIcon: isArtist
                ? FluentIcons.person_24_filled
                : FluentIcons.text_bullet_list_24_filled,
            isAlbum: isArtist ? false : playlist['isAlbum'],
            playlistData:
                isArtist ||
                    playlist['source'] == 'user-created' ||
                    playlist['source'] == 'user-youtube' ||
                    isOfflinePlaylists
                ? playlist
                : null,
            onDelete:
                playlist['source'] == 'user-created' ||
                    playlist['source'] == 'user-youtube' ||
                    isOfflinePlaylists
                ? () => isOfflinePlaylists
                      ? _showRemoveOfflinePlaylistDialog(playlist)
                      : _showRemovePlaylistDialog(
                          playlist,
                          preserveOfflineCopy: localPlaylistMenu,
                        )
                : null,
            borderRadius: borderRadius,
          );
        },
      ),
    );
  }

  Widget _buildPlaylistListView(
    BuildContext context,
    List playlists, {
    bool isOfflinePlaylists = false,
    bool hasItemsAfter = false,
    bool hasItemsBefore = false,
  }) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: playlists.length,
      padding: hasItemsAfter ? EdgeInsets.zero : commonListViewBottomPadding,
      itemBuilder: (BuildContext context, index) {
        final playlist = playlists[index];
        final borderRadius = getItemBorderRadius(
          index,
          playlists.length,
          hasItemsBefore: hasItemsBefore,
          hasItemsAfter: hasItemsAfter,
        );
        return PlaylistBar(
          key: listItemKey('library_playlist', index, playlist),
          playlist['title'],
          playlistId: playlist['ytid'],
          playlistArtwork: playlist['image'],
          isAlbum: playlist['isAlbum'],
          playlistData:
              playlist['source'] == 'user-created' ||
                  playlist['source'] == 'user-youtube' ||
                  isOfflinePlaylists
              ? playlist
              : null,
          onDelete:
              playlist['source'] == 'user-created' ||
                  playlist['source'] == 'user-youtube' ||
                  isOfflinePlaylists
              ? () => isOfflinePlaylists
                    ? _showRemoveOfflinePlaylistDialog(playlist)
                    : _showRemovePlaylistDialog(playlist)
              : null,
          borderRadius: borderRadius,
        );
      },
    );
  }

  void _showRemoveOfflinePlaylistDialog(Map playlist) {
    final playlistId = playlist['ytid']?.toString() ?? '';
    if (playlistId.isEmpty) return;
    showRemoveOfflinePlaylistDialog(context, playlistId);
  }

  void _showRemovePlaylistDialog(
    Map playlist, {
    bool preserveOfflineCopy = false,
  }) => showGlassDialog(
    context: context,
    builder: (BuildContext context) {
      return ConfirmationDialog(
        confirmationMessage: context.l10n!.removePlaylistQuestion,
        submitMessage: preserveOfflineCopy
            ? context.l10n!.deletePlaylist
            : context.l10n!.remove,
        onCancel: () {
          Navigator.of(context).pop();
        },
        onSubmit: () {
          Navigator.of(context).pop();

          final playlistId = playlist['ytid']?.toString() ?? '';

          if (playlistId.isEmpty) {
            logger.log('Playlist ID is missing, cannot remove playlist.');
            showToast(context, context.l10n!.error);
            return;
          }

          removeUserPlaylistEntry(playlist);
          if (!preserveOfflineCopy &&
              offlinePlaylistService.isPlaylistDownloaded(playlistId)) {
            unawaited(offlinePlaylistService.removeOfflinePlaylist(playlistId));
          }
        },
      );
    },
  );

  Future<void> _showCreateLocalPlaylistDialog() async {
    final name = await showGlassDialog<String>(
      context: context,
      builder: (dialogContext) {
        var title = '';
        void submit() {
          final value = title.trim();
          if (value.isEmpty) {
            showToast(dialogContext, dialogContext.l10n!.enterPlaylistName);
            return;
          }
          Navigator.of(dialogContext).pop(value);
        }

        return AlertDialog(
          icon: const Icon(FluentIcons.text_bullet_list_24_filled),
          title: const Text('Create playlist'),
          content: TextField(
            autofocus: true,
            decoration: InputDecoration(
              labelText: dialogContext.l10n!.playlistName,
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) => title = value,
            onSubmitted: (_) => submit(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(dialogContext.l10n!.cancel),
            ),
            FilledButton(
              onPressed: submit,
              child: Text(dialogContext.l10n!.create),
            ),
          ],
        );
      },
    );
    if (!mounted || name == null) return;
    final (message, _) = createCustomPlaylist(name, null, context);
    showToast(context, message);
  }
}
