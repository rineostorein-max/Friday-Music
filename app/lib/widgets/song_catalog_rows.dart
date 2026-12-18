import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:musify/services/home_song_catalog.dart';
import 'package:musify/widgets/song_bar.dart';

class CatalogSongRow extends StatelessWidget {
  const CatalogSongRow({
    super.key,
    required this.song,
    required this.activeSong,
    required this.playing,
    this.onPlay,
  });
  final Map song;
  final String? activeSong;
  final bool playing;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final selected = activeSong == song['ytid'];
    return Semantics(
      selected: selected,
      child: SongBar(
        song,
        true,
        onPlay: onPlay,
        currentlyPlaying: playing && selected,
        backgroundColor: selected
            ? colors.secondaryContainer
            : colors.surfaceContainerLow.withValues(alpha: .84),
        borderRadius: BorderRadius.circular(12),
        barPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      ),
    );
  }
}

class CatalogLoadStatus extends StatelessWidget {
  const CatalogLoadStatus({super.key, required this.catalog, this.onLoadMore});
  final HomeSongCatalog catalog;
  final VoidCallback? onLoadMore;

  @override
  Widget build(BuildContext context) {
    if (catalog.loading && onLoadMore != null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16, horizontal: 20),
        child: Column(
          children: [
            LinearProgressIndicator(minHeight: 2),
            SizedBox(height: 8),
            Text('Loading songs…'),
          ],
        ),
      );
    }
    if (!catalog.hasMore || catalog.loading) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Center(
        child: TextButton.icon(
          onPressed:
              onLoadMore ?? () => unawaited(catalog.loadNext(retry: true)),
          icon: Icon(
            catalog.retryRequired
                ? Icons.refresh_rounded
                : Icons.expand_more_rounded,
          ),
          label: Text(catalog.retryRequired ? 'Try again' : 'Load more songs'),
        ),
      ),
    );
  }
}

class SongCatalogSliver extends StatelessWidget {
  const SongCatalogSliver({
    super.key,
    required this.catalog,
    required this.activeSong,
    required this.playing,
    this.placeholderSongs = const [],
    this.allowPagination = true,
    this.onLoadMore,
  });

  final HomeSongCatalog catalog;
  final List<Map> placeholderSongs;
  final bool allowPagination;
  final VoidCallback? onLoadMore;
  final String? activeSong;
  final bool playing;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: catalog,
    builder: (context, _) {
      final live = catalog.length > 0;
      final count = live ? catalog.length : placeholderSongs.length;
      return SliverMainAxisGroup(
        slivers: [
          if (count > 0)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 15, 4, 10),
                child: Text(
                  'All songs',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          SliverList.builder(
            itemCount: count,
            itemBuilder: (context, index) {
              final song = live
                  ? catalog.songAt(index)
                  : placeholderSongs[index];
              return Padding(
                key: ValueKey(song['ytid']),
                padding: const EdgeInsets.only(bottom: 5),
                child: CatalogSongRow(
                  song: song,
                  activeSong: activeSong,
                  playing: playing,
                ),
              );
            },
          ),
          if (allowPagination)
            SliverToBoxAdapter(
              child: CatalogLoadStatus(
                catalog: catalog,
                onLoadMore: onLoadMore,
              ),
            ),
        ],
      );
    },
  );
}
