import 'dart:async';

import 'package:audio_service/audio_service.dart' show AudioProcessingState;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/constants/app_brand.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/main.dart' show audioHandler;
import 'package:musify/screens/now_playing_page.dart';
import 'package:musify/services/echo_discovery.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/home_song_catalog.dart';
import 'package:musify/services/router_service.dart';
import 'package:musify/services/settings_manager.dart' show offlineMode;
import 'package:musify/widgets/friday_artwork_shimmer.dart';
import 'package:musify/widgets/friday_deferred_artwork.dart';
import 'package:musify/widgets/friday_startup.dart';
import 'package:musify/utilities/friday_list_artwork.dart';
import 'package:musify/widgets/hero_play_pause.dart';
import 'package:musify/widgets/liquid_glass.dart';
import 'package:musify/widgets/song_catalog_rows.dart';
import 'package:youtube_music_explode_dart/youtube_music_explode_dart.dart'
    show MusicAlbum, MusicArtist, YoutubeMusicExplode;

class EchoDiscovery extends StatefulWidget {
  const EchoDiscovery({
    super.key,
    required this.feed,
    required this.onRefresh,
    this.edition = 0,
    this.activeSong,
    this.playing = false,
    this.catalog,
    this.allowPagination = true,
    this.startupPreview,
    this.category = HomeCategory.malayalam,
    this.onCategoryChanged,
    this.immersiveHero = false,
  });
  final Future<EchoDiscoveryFeed> feed;
  final VoidCallback onRefresh;
  final int edition;
  final String? activeSong;
  final bool playing;
  final HomeSongCatalog? catalog;
  final bool allowPagination;
  final bool immersiveHero;
  final EchoDiscoveryFeed? startupPreview;
  final HomeCategory category;
  final ValueChanged<HomeCategory>? onCategoryChanged;

  @override
  State<EchoDiscovery> createState() => _EchoDiscoveryState();
}

class _EchoDiscoveryState extends State<EchoDiscovery>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  final _page = PageController(keepPage: false);
  HomeCategory? _standaloneCategory;
  HomeCategory get _category => _standaloneCategory ?? widget.category;
  int _index = 0;
  final _previous = <int, Set<String>>{};
  final _visible = <int, Set<String>>{};

  @override
  void didUpdateWidget(EchoDiscovery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.category != widget.category) {
      _previous.clear();
      _visible.clear();
    }
    if (oldWidget.edition != widget.edition ||
        oldWidget.category != widget.category) {
      if (oldWidget.category == widget.category) {
        _previous
          ..clear()
          ..addAll(_visible);
      }
      _index = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _page.hasClients) _page.jumpToPage(0);
      });
    }
  }

  Future<void> _playMix(List<Map> songs, String title, [int index = 0]) async {
    if (songs.isEmpty || index < 0 || index >= songs.length) return;
    final playback = audioHandler.playPlaylistSong(
      playlist: {'title': title, 'list': songs},
      songIndex: index,
    );
    showNowPlaying(context);
    await playback;
  }

  Future<void> _toggleHero(List<Map> songs, int index) async {
    if (widget.activeSong == songs[index]['ytid']) {
      if (widget.playing) {
        await audioHandler.pause();
      } else if (audioHandler.playbackState.value.processingState ==
          AudioProcessingState.completed) {
        await audioHandler.playAgain();
      } else {
        await audioHandler.play();
      }
      return;
    }
    await _playMix(songs, '$appDisplayName · ${_category.label}', index);
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  void _filter(HomeCategory category) {
    if (category == _category) return;
    if (_page.hasClients) _page.jumpToPage(0);
    if (widget.onCategoryChanged case final onChanged?) {
      onChanged(category);
    } else {
      setState(() {
        _standaloneCategory = category;
        _previous.clear();
        _visible.clear();
        _index = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          key: const ValueKey('lokify-home-categories'),
          height: (MediaQuery.textScalerOf(context).scale(14) + 32).clamp(
            46.0,
            76.0,
          ),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: HomeCategory.values.length,
              padding: EdgeInsets.symmetric(
                horizontal: widget.immersiveHero ? 16 : 0,
                vertical: 2,
              ),
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, index) {
                final category = HomeCategory.values[index];
                return ChoiceChip(
                  label: Text(category.label),
                  labelStyle: theme.textTheme.labelLarge,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 5),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  selected: _category == category,
                  onSelected: (_) => _filter(category),
                  showCheckmark: false,
                  shape: const StadiumBorder(),
                  backgroundColor: theme.colorScheme.surfaceContainerHigh
                      .withValues(alpha: .61),
                  selectedColor: theme.colorScheme.primaryContainer.withValues(
                    alpha: .94,
                  ),
                  side: BorderSide(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: .58,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        FutureBuilder<EchoDiscoveryFeed>(
          future: widget.feed,
          builder: (context, snapshot) {
            final fetching =
                snapshot.connectionState == ConnectionState.waiting;
            final feed = snapshot.data?.category == _category
                ? snapshot.data
                : null;
            final catalog = widget.catalog;
            if (catalog == null || !catalog.noRepeat) {
              return _buildSections(context, fetching ? null : feed, fetching);
            }
            return ListenableBuilder(
              listenable: catalog,
              builder: (context, _) {
                // Freeze loaded top shelves for this edition. Otherwise new
                // albums/artists above All Songs push the list down mid-swipe.
                final preview = widget.startupPreview?.category == _category
                    ? widget.startupPreview
                    : null;
                final frozen = !fetching && (feed?.songs.isNotEmpty ?? false)
                    ? feed
                    : null;
                final live = EchoDiscoveryFeed(
                  frozen?.releases.isNotEmpty == true
                      ? frozen!.releases
                      : catalog.albums.isNotEmpty
                      ? catalog.albums
                      : preview?.releases ?? const [],
                  frozen?.songs ??
                      (catalog.length == 0
                          ? preview?.songs ?? const []
                          : catalog.songs.take(50).toList(growable: false)),
                  artists: frozen?.artists.isNotEmpty == true
                      ? frozen!.artists
                      : catalog.artists.isNotEmpty
                      ? catalog.artists
                      : preview?.artists ?? const [],
                  category: _category,
                  taste: feed?.taste ?? preview?.taste ?? const HomeTaste(),
                );
                return _buildSections(
                  context,
                  live,
                  catalog.length == 0 && (fetching || catalog.loading),
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildSections(
    BuildContext context,
    EchoDiscoveryFeed? feed,
    bool fetching,
  ) {
    final theme = Theme.of(context);
    final noRepeat = widget.catalog?.noRepeat ?? false;
    final editorial = noRepeat || offlineMode.value
        ? const <Map>[]
        : editorialHomeSongs(_category);
    final sources = [...?feed?.songs, ...editorial];
    final taste = feed?.taste ?? const HomeTaste();
    List<Map> makeShelf(
      int salt, {
      int? limit,
      Set<String> exclude = const {},
    }) {
      final candidates = sources.where((s) => !exclude.contains(s['ytid']));
      final useTaste = _category != HomeCategory.trending;
      return noRepeat
          ? widget.catalog!.mixShelves(
              rankFreshHomeSongs(candidates, taste, useTaste: useTaste),
              (song) => song,
              limit ?? sources.length,
            )
          : rankHomeSongs(
              candidates,
              taste,
              edition: widget.edition,
              salt: salt,
              previous: _previous[salt] ?? const {},
              limit: limit,
              useTaste: useTaste,
            );
    }

    final picks = makeShelf(0, limit: 7);
    final excluded = picks.take(4).map((s) => s['ytid'].toString()).toSet();
    final suggestions = makeShelf(5, limit: 12, exclude: excluded);
    final more = makeShelf(
      9,
      limit: 12,
      exclude: suggestions.take(4).map((s) => s['ytid'].toString()).toSet(),
    );
    final albumIds = <String>{};
    final artistIds = <String>{};
    final albums = (feed?.releases ?? const <MusicAlbum>[])
        .where(
          (album) =>
              album.id.trim().isNotEmpty &&
              album.title.trim().isNotEmpty &&
              albumIds.add(album.id),
        )
        .take(10)
        .toList(growable: false);
    final artists = [
      for (final (artist, song)
          in feed?.artists ?? const <(MusicArtist, Map)>[])
        if (artist.id.trim().isNotEmpty &&
            artist.name.trim().isNotEmpty &&
            artistIds.add(artist.id))
          (artist, song),
    ].take(10).toList(growable: false);
    if (!fetching) {
      for (final (salt, section) in [(0, picks), (5, suggestions), (9, more)]) {
        _visible[salt] = section
            .take(4)
            .map((song) => song['ytid'].toString())
            .toSet();
      }
    }
    final moreTitle = _category == HomeCategory.malayalam
        ? 'More Malayalam songs'
        : 'More ${_category.label} songs';
    if (sources.isEmpty) {
      if (fetching) return const SizedBox.shrink();
      if (offlineMode.value) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          children: [
            Text(
              _category == HomeCategory.trending
                  ? 'Trending chart unavailable'
                  : noRepeat
                  ? 'No new songs found for ${_category.label}'
                  : 'No songs found for ${_category.label}',
            ),
            TextButton(
              onPressed:
                  widget.allowPagination && widget.catalog?.hasMore == true
                  ? () => unawaited(widget.catalog!.loadNext(retry: true))
                  : widget.onRefresh,
              child: const Text('Try again'),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 3),
        SizedBox(
          height: widget.immersiveHero
              ? (MediaQuery.sizeOf(context).height * .53).clamp(285.0, 465.0)
              : (MediaQuery.sizeOf(context).width * .68).clamp(214.0, 330.0),
          child: PageView.builder(
            key: const ValueKey('friday-hero-pager'),
            controller: _page,
            pageSnapping: true,
            onPageChanged: (i) => setState(() => _index = i),
            itemCount: picks.length,
            itemBuilder: (context, i) => Padding(
              padding: EdgeInsets.symmetric(
                horizontal: widget.immersiveHero ? 0 : 4,
              ),
              child: _FeatureCard(
                key: ValueKey('lokify-feature-$i'),
                immersive: widget.immersiveHero,
                song: Map<String, dynamic>.from(picks[i]),
                onTap: () => unawaited(_toggleHero(picks, i)),
                playing:
                    widget.playing && widget.activeSong == picks[i]['ytid'],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(
              picks.length,
              (i) => AnimatedContainer(
                key: ValueKey('friday-hero-dot-$i'),
                duration: const Duration(milliseconds: 150),
                height: 5,
                width: i == _index ? 18 : 5,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: i == _index
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: widget.immersiveHero ? 16 : 0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Heading(
                title: 'Quick picks',
                action: TextButton(
                  onPressed: suggestions.isEmpty
                      ? null
                      : () => unawaited(_playMix(suggestions, 'Quick picks')),
                  child: const Text('Play all'),
                ),
              ),
              _SongShelf(
                key: ValueKey('mix-${_category.name}-${widget.edition}'),
                songs: suggestions,
                activeSong: widget.activeSong,
                playing: widget.playing,
                catalog: widget.allowPagination ? widget.catalog : null,
                onPlay: (i) =>
                    unawaited(_playMix(suggestions, 'Quick picks', i)),
              ),
              _Heading(
                title: moreTitle,
                action: IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  tooltip: 'Refresh song picks',
                  onPressed: fetching ? null : widget.onRefresh,
                ),
              ),
              _SongShelf(
                key: ValueKey('more-songs-${_category.name}-${widget.edition}'),
                listKey: const ValueKey('more-horizontal-song-catalog'),
                songs: more,
                activeSong: widget.activeSong,
                playing: widget.playing,
                catalog: widget.allowPagination ? widget.catalog : null,
                onPlay: (i) => unawaited(_playMix(more, moreTitle, i)),
              ),
              if (albums.isNotEmpty) ...[
                const _Heading(title: 'Albums & releases'),
                _AlbumShelf(albums: albums),
              ],
              if (artists.isNotEmpty) ...[
                const _Heading(title: 'Artists'),
                _ArtistShelf(
                  key: ValueKey('artist-${_category.name}-${widget.edition}'),
                  artists: artists,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.title, this.action});
  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 22, 0, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        if (action != null) action!,
      ],
    ),
  );
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    super.key,
    required this.song,
    required this.onTap,
    required this.playing,
    this.immersive = false,
  });
  final Map<String, dynamic> song;
  final VoidCallback onTap;
  final bool playing;
  final bool immersive;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${playing ? 'Pause' : 'Play'} ${song['title']}',
    child: Material(
      color: Theme.of(context).colorScheme.primaryContainer,
      borderRadius: BorderRadius.circular(immersive ? 0 : 28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _Art(
              url: listArtworkUrl(
                song['lowResImage'] ?? song['image'] ?? song['highResImage'],
              ),
              width: immersive ? 360 : 200,
            ),
            const _CoverSheen(),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, .36, 1],
                  colors: [
                    const Color(0x60000000),
                    const Color(0x0e000000),
                    immersive
                        ? Theme.of(context).colorScheme.surface
                        : const Color(0xef090817),
                  ],
                ),
              ),
            ),
            if (!immersive)
              Positioned(
                top: 14,
                left: 14,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0x8f181521),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    child: Text(
                      appFeatureLabel,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.3,
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: immersive ? 20 : 16,
              right: immersive ? 20 : 12,
              bottom: immersive ? 22 : 16,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (immersive) ...[
                          Text(
                            'Quick picks',
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 5),
                        ],
                        Text(
                          song['title']?.toString() ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: immersive
                                ? Theme.of(context).colorScheme.onSurface
                                : Colors.white,
                            fontSize: immersive ? 30 : 26,
                            height: 1.1,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          song['movie']?.toString() ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: immersive
                                ? Theme.of(context).colorScheme.onSurfaceVariant
                                : Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (immersive)
                    FilledButton.tonalIcon(
                      onPressed: onTap,
                      icon: LokifyHeroPlaybackIcon(playing: playing),
                      label: Text(playing ? 'Pause' : 'Play'),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                      ),
                    )
                  else
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: Colors.white,
                      child: LokifyHeroPlaybackIcon(playing: playing),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CoverSheen extends StatelessWidget {
  const _CoverSheen();

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: [0, .31, .63],
          colors: [Color(0x53FFFFFF), Color(0x0DFFFFFF), Colors.transparent],
        ),
      ),
    ),
  );
}

class _Art extends StatelessWidget {
  const _Art({required this.url, required this.width, this.fallback});
  final Widget? fallback;
  final String? url;
  final int width;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final placeholder =
        fallback ??
        ColoredBox(
          color: c.secondaryContainer,
          child: Center(
            child: Icon(
              Icons.graphic_eq_rounded,
              color: c.onSecondaryContainer,
              size: 40,
            ),
          ),
        );
    if (url == null || !url!.startsWith('https://')) return placeholder;
    if (FridayStartupWarmupScope.maybeOf(context)?.waitingForHome == true) {
      return const FridayArtworkShimmer();
    }
    return FridayDeferredArtwork(
      key: ValueKey(url),
      placeholder: const FridayArtworkShimmer(),
      builder: (_) => CachedNetworkImage(
        imageUrl: listArtworkUrl(url)!,
        fadeInDuration: const Duration(milliseconds: 160),
        fadeOutDuration: const Duration(milliseconds: 100),
        memCacheWidth: width,
        maxWidthDiskCache: width,
        fit: BoxFit.cover,
        placeholder: (_, _) => const FridayArtworkShimmer(),
        errorWidget: (_, _, _) => placeholder,
      ),
    );
  }
}

class _SongShelf extends StatelessWidget {
  const _SongShelf({
    super.key,
    required this.songs,
    required this.activeSong,
    required this.playing,
    required this.onPlay,
    this.catalog,
    this.listKey = const ValueKey('horizontal-song-catalog'),
  });
  final Key listKey;
  final List<Map> songs;
  final String? activeSong;
  final bool playing;
  final ValueChanged<int> onPlay;
  final HomeSongCatalog? catalog;

  @override
  Widget build(BuildContext context) => catalog == null
      ? _buildShelf(context)
      : ListenableBuilder(
          listenable: catalog!,
          builder: (context, _) => _buildShelf(context),
        );

  Widget _buildShelf(BuildContext context) {
    const perPage = 4;
    final seen = songs.map((song) => song['ytid']).toSet();
    final items = [
      ...songs,
      ...?catalog?.songs.where((song) => seen.add(song['ytid'])),
    ];
    final chunks = (items.length + perPage - 1) ~/ perPage;
    final canLoad = catalog?.hasMore ?? false;
    if (items.isEmpty && !canLoad) return const SizedBox.shrink();
    return SizedBox(
      height: 270,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 &&
              notification.metrics.axis == Axis.horizontal &&
              notification.metrics.extentAfter <
                  notification.metrics.viewportDimension * 1.3 &&
              ((notification is ScrollUpdateNotification &&
                      (notification.scrollDelta ?? 0) > 0) ||
                  (notification is OverscrollNotification &&
                      notification.overscroll > 0))) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted && catalog != null) {
                unawaited(catalog!.loadNext());
              }
            });
          }
          return false;
        },
        child: PageView.builder(
          key: listKey,
          pageSnapping: true,
          itemCount: chunks + (canLoad ? 1 : 0),
          itemBuilder: (_, page) => Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: SizedBox(
                  width: double.infinity,
                  child: page == chunks
                      ? catalog!.loading
                            ? const Center(child: Text('Finding more songs…'))
                            : CatalogLoadStatus(catalog: catalog!)
                      : Column(
                          children: [
                            for (
                              var i = page * perPage;
                              i < (page + 1) * perPage && i < items.length;
                              i++
                            )
                              Padding(
                                key: ValueKey(items[i]['ytid']),
                                padding: const EdgeInsets.only(bottom: 4),
                                child: CatalogSongRow(
                                  song: items[i],
                                  playing: playing,
                                  activeSong: activeSong,
                                  onPlay: i < songs.length
                                      ? () => onPlay(i)
                                      : null,
                                ),
                              ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AlbumShelf extends StatelessWidget {
  const _AlbumShelf({required this.albums});
  final List<MusicAlbum> albums;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 158,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      cacheExtent: 0,
      itemCount: albums.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, index) {
        final album = albums[index];
        return SizedBox(
          width: 110,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => context.push(
              NavigationManager.albumPath(context, album.id),
              extra: {
                'ytid': album.id,
                'title': album.title,
                'image': album.thumbnailUrl,
              },
            ),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: SizedBox.square(
                    dimension: 106,
                    child: _Art(url: album.thumbnailUrl, width: 192),
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  album.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _ArtistShelf extends StatefulWidget {
  const _ArtistShelf({super.key, required this.artists});
  final List<(MusicArtist, Map)> artists;

  @override
  State<_ArtistShelf> createState() => _ArtistShelfState();
}

class _ArtistShelfState extends State<_ArtistShelf> {
  final _photos = <String, Future<String?>>{};
  final _clients = <YoutubeMusicExplode>{};

  @override
  void didUpdateWidget(_ArtistShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    final currentIds = widget.artists.map((entry) => entry.$1.id).toSet();
    _photos.removeWhere((id, _) => !currentIds.contains(id));
  }

  @override
  void dispose() {
    for (final client in _clients) {
      client.close();
    }
    _clients.clear();
    super.dispose();
  }

  Future<String?> _photo(MusicArtist artist) async {
    if (artist.thumbnailUrl?.startsWith('https://') ?? false) {
      return artist.thumbnailUrl;
    }
    if (offlineMode.value) return null;
    final client = YoutubeMusicExplode();
    _clients.add(client);
    try {
      final matches = await client.music
          .searchArtists(artist.name)
          .timeout(const Duration(seconds: 4));
      return matches
          .where((match) => match.id == artist.id)
          .firstOrNull
          ?.thumbnailUrl;
    } on Object {
      return null;
    } finally {
      if (_clients.remove(client)) client.close();
    }
  }

  String _initials(String name) => name
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .take(2)
      .map((word) => String.fromCharCode(word.runes.first).toUpperCase())
      .join();

  @override
  Widget build(BuildContext context) {
    final artists = widget.artists;
    final prefetching =
        FridayStartupWarmupScope.maybeOf(context)?.waitingForHome == true;
    if (artists.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 128,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        cacheExtent: 0,
        itemCount: artists.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final (artist, song) = artists[index];
          final id = artist.id;
          final colors = Theme.of(context).colorScheme;
          final fallback = ColoredBox(
            color: colors.surfaceContainerHigh,
            child: Center(
              child: Text(
                _initials(artist.name),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          );
          return SizedBox(
            width: 98,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => context.push(
                NavigationManager.artistPath(context, id),
                extra: {
                  'title': artist.name,
                  'ytid': id,
                  'sourceSongId': song['ytid'],
                },
              ),
              child: Column(
                children: [
                  ClipOval(
                    child: SizedBox.square(
                      dimension: 74,
                      child: FutureBuilder<String?>(
                        key: ValueKey(id),
                        future: prefetching
                            ? null
                            : _photos.putIfAbsent(id, () => _photo(artist)),
                        builder: (_, snapshot) => _Art(
                          url: snapshot.data,
                          width: 160,
                          fallback: fallback,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    artist.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Echo's pill-shaped shortcut grid, backed by Lokify's saved library.
class EchoLibraryShortcuts extends StatelessWidget {
  const EchoLibraryShortcuts({super.key, required this.onCreatePlaylist});
  final VoidCallback onCreatePlaylist;

  @override
  Widget build(BuildContext context) {
    final loc = context.l10n!;
    final items = [
      (
        loc.offlineSongs,
        Icons.download_for_offline_rounded,
        '/library/userSongs/offline',
      ),
      (loc.likedSongs, Icons.favorite_rounded, '/library/userSongs/liked'),
      (loc.recentlyPlayed, Icons.history_rounded, '/library/userSongs/recents'),
      ('Create playlist', Icons.playlist_add_rounded, null),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, c) {
              final width = c.maxWidth > 760
                  ? (c.maxWidth - 30) / 4
                  : (c.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  for (final (label, icon, path) in items)
                    SizedBox(
                      width: width,
                      child: LiquidGlass(
                        radius: 20,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .onSurface,
                            alignment: AlignmentDirectional.centerStart,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size.fromHeight(62),
                          ),
                          onPressed: path == null
                              ? onCreatePlaylist
                              : () => context.push(path),
                          child: Row(
                            children: [
                              Icon(
                                icon,
                                size: 19,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
