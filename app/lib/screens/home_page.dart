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
import 'package:musify/constants/app_brand.dart';
import 'package:musify/constants/app_constants.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/main.dart';
import 'package:musify/services/echo_discovery.dart';
import 'package:musify/services/friday_local_taste.dart';
import 'package:musify/services/friday_taste_pair.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/home_song_catalog.dart';
import 'package:musify/services/home_seen_ledger.dart';
import 'package:musify/services/home_startup_preview.dart';
import 'package:musify/services/settings_manager.dart'
    show announcementURL, offlineMode;
import 'package:musify/utilities/app_utils.dart';
import 'package:musify/widgets/announcement_box.dart';
import 'package:musify/widgets/bottom_tab_scope.dart';
import 'package:musify/widgets/developer_profile.dart';
import 'package:musify/widgets/echo_discovery.dart';
import 'package:musify/widgets/friday_startup.dart';
import 'package:musify/widgets/home_playback_tint.dart';
import 'package:musify/widgets/liquid_glass.dart';
import 'package:musify/widgets/mini_player_bottom_space.dart';
import 'package:musify/widgets/song_catalog_rows.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<EchoDiscoveryFeed> _discoveryFuture;
  EchoDiscoveryFeed? _lastSuccessfulDiscovery;
  EchoDiscoveryFeed? _startupPreview;
  int _discoveryEdition = 0;
  Timer? _nextBatchTimer;
  HomeSongCatalog? _backgroundCatalog;
  bool _refreshing = false;
  String? _lastSuccessfulProfile;
  HomeCategory _category = HomeCategory.malayalam;
  bool _explicitCategory = false;
  late HomeSongCatalog _catalog;
  HomeSongCatalog? _refreshCatalog;
  late final HomeSeenLedger _ledger = HomeSeenLedger.open(maxRecentIds: 150);
  final _homeScroll = ScrollController();
  bool _loadingMore = false;
  int _emptyPages = 0;

  HomeSongCatalog _newCatalog({Set<String> exclude = const {}}) =>
      HomeSongCatalog(
        ledger: _ledger,
        reuseRecentShelves: true,
        recordPageHistory: false,
        recentSongs: {..._ledger.songs, ...exclude},
        initialBatchSize: homeStartupBatchSize,
        pageBatchSize: 28,
        initialTimeBudget: const Duration(seconds: 10),
        prepareHomeShelves: true,
      );

  int _nextEdition() => advanceHomeDiscoveryEdition(
    (error) =>
        logger.log('Unable to persist Home query rotation', error: error),
  );

  Set<String> _visibleIds(Iterable<Map> rows) =>
      homeStartupTrackIds(rows.take(homeStartupBatchSize));

  void _onHomeScroll() {
    if (!_homeScroll.hasClients) return;
    final scroll = _homeScroll.position;
    final extent = scroll.maxScrollExtent;
    if (extent > 0 &&
        (scroll.pixels >= extent * .68 || scroll.extentAfter <= 420)) {
      unawaited(_loadMore());
    }
  }

  Future<void> _loadMore({bool retry = false}) async {
    if (!mounted || _refreshing || _loadingMore) return;
    final catalog = _catalog;
    if (!catalog.hasMore || catalog.loading) return;
    if (!retry &&
        (catalog.retryRequired || catalog.length == 0 || _emptyPages >= 2)) {
      return;
    }
    final before = catalog.length;
    final hadShelves = catalog.hasStartupShelves;
    _loadingMore = true;
    try {
      await catalog.loadNext(retry: retry);
    } finally {
      if (mounted && identical(_catalog, catalog)) {
        _loadingMore = false;
        if (!hadShelves && catalog.hasStartupShelves && catalog.length > 0) {
          _rememberDiscovery(
            EchoDiscoveryFeed(
              catalog.albums,
              catalog.songs.take(homeStartupBatchSize).toList(),
              artists: catalog.artists,
              category: _category,
              taste: _listeningTaste(),
            ),
            catalog,
          );
        }
        _emptyPages = catalog.length > before ? 0 : _emptyPages + 1;
        // Recheck after layout: a short or empty provider page may leave
        // the viewport below the prefetch threshold without more scrolling.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && identical(_catalog, catalog)) _onHomeScroll();
        });
      }
    }
  }

  late final _playing = audioHandler.playbackState
      .map((state) => state.playing)
      .distinct();
  late final _activeTrack = audioHandler.mediaItem.map(_trackKey).distinct();

  static (String?, Uri?) _trackKey(MediaItem? item) =>
      (item?.extras?['ytid']?.toString() ?? item?.id, item?.artUri);

  List<FridayTastePair> _pairs = const [];
  String get _profile =>
      _pairs.isEmpty ? '' : ':pair-v1:${_pairs.map(fridayPairKey).join(',')}';

  void _readPairs() {
    _pairs = _explicitCategory ? const [] : getFridayTastePairs();
    _category = _pairs.firstOrNull?.primaryLanguage ?? HomeCategory.malayalam;
  }

  HomeTaste _listeningTaste() {
    Map<String, double> weights(List<String> values) => {
      for (final (i, key) in values.indexed) key: 1 / (i + 1),
    };
    return HomeTaste(
      languages: {if (_pairs.isNotEmpty) _category.languageCode: 12},
      moods: weights(
        _pairs
            .map((pair) => pair.style?.name)
            .whereType<String>()
            .toSet()
            .toList(),
      ),
      artists: weights(getFridayTasteArtists().map(homeArtistKey).toList()),
    );
  }

  void _resetCatalog(
    HomeSongCatalog catalog,
    int edition,
    HomeCategory category,
  ) {
    catalog.reset(
      edition,
      category: category,
      pairedQueries: fridayPairQueries(_pairs, edition),
    );
  }

  Future<EchoDiscoveryFeed> _loadDiscovery(
    HomeSongCatalog catalog,
    int edition,
  ) async {
    final category = _category;
    final taste = _listeningTaste();
    _resetCatalog(catalog, edition, category);
    await catalog.loadNext(initial: true);
    // One short or incomplete provider pass is not a complete Home feed.
    // Try a continuation before surrendering to the cached snapshot.
    if (mounted &&
        (edition == _discoveryEdition || identical(catalog, _refreshCatalog)) &&
        (catalog.length == 0 || !catalog.hasStartupShelves) &&
        catalog.hasMore) {
      await catalog
          .loadNext(retry: true)
          .timeout(const Duration(seconds: 4), onTimeout: () {});
    }
    if (!mounted ||
        (edition != _discoveryEdition &&
            !identical(catalog, _refreshCatalog))) {
      return EchoDiscoveryFeed(const [], const [], category: category);
    }
    final backup = _startupPreview?.category == category
        ? _startupPreview
        : _lastSuccessfulDiscovery?.category == category &&
              _lastSuccessfulProfile == _profile
        ? _lastSuccessfulDiscovery
        : null;
    if (backup != null) {
      if (catalog.length == 0 && identical(catalog, _catalog)) {
        catalog.seedStartup(backup);
      } else {
        catalog.seedShelves(backup, fillOnly: true);
      }
    }
    catalog.rankInitialSongs(taste);
    return EchoDiscoveryFeed(
      catalog.albums,
      catalog.songs.toList(growable: false),
      artists: catalog.artists,
      category: category,
      taste: taste,
    );
  }

  void _rememberDiscovery(EchoDiscoveryFeed result, HomeSongCatalog catalog) {
    if (result.songs.isEmpty) return;
    _lastSuccessfulDiscovery = result;
    _lastSuccessfulProfile = _profile;
    _startupPreview = null;
    unawaited(
      saveHomeStartupPreview(result, profile: _profile).catchError((
        Object error,
      ) {
        logger.log('Unable to cache Home preview', error: error);
      }),
    );
    unawaited(
      catalog.publishShelves().catchError((Object error) {
        logger.log('Unable to persist Home discovery IDs', error: error);
      }),
    );
  }

  Future<EchoDiscoveryFeed> _loadInitialDiscovery() async {
    final catalog = _catalog;
    final edition = _discoveryEdition;
    final result = await _loadDiscovery(catalog, edition);
    if (!mounted ||
        _discoveryEdition != edition ||
        !identical(catalog, _catalog))
      return result;
    if (result.songs.isNotEmpty) _rememberDiscovery(result, catalog);
    if (!_refreshing) _scheduleNextBatch();
    return result;
  }

  void _scheduleNextBatch() {
    _nextBatchTimer?.cancel();
    _backgroundCatalog?.dispose();
    _backgroundCatalog = null;
    final category = _category;
    final edition = _discoveryEdition;
    _nextBatchTimer = Timer(const Duration(seconds: 4), () async {
      if (!mounted || _discoveryEdition != edition || _category != category) {
        return;
      }
      if (!_catalog.hasStartupShelves &&
          _catalog.hasMore &&
          !offlineMode.value) {
        await _loadMore(retry: true);
      }
      await _prepareNextBatch(category, edition);
    });
  }

  Future<void> _prepareNextBatch(HomeCategory category, int edition) async {
    final profile = _profile;
    if (!mounted ||
        offlineMode.value ||
        _category != category ||
        _discoveryEdition != edition ||
        hasStagedHomeStartupBatch(category, profile: profile)) {
      return;
    }
    final shown = _ledger;
    final current =
        _lastSuccessfulDiscovery?.category == category &&
            _lastSuccessfulProfile == profile
        ? _lastSuccessfulDiscovery
        : _startupPreview;
    final excluded = {
      ...shown.songs,
      ..._visibleIds(_catalog.songs),
      ...homeStartupTrackIds(current?.songs ?? const []),
    };
    final background = HomeSongCatalog(
      ledger: HomeSeenLedger(songs: excluded),
      songLimit: homeStartupBatchSize,
    );
    _backgroundCatalog = background;
    try {
      _resetCatalog(background, edition + 1, category);
      for (var page = 0; page < 6 && background.hasMore; page++) {
        await background.loadNext(initial: page == 0);
        if (!mounted ||
            offlineMode.value ||
            !identical(_backgroundCatalog, background) ||
            _discoveryEdition != edition) {
          return;
        }
        if (background.retryRequired) break;
        if (background.length >= homeStartupBatchSize) {
          final liveExcluded = {...excluded, ..._visibleIds(_catalog.songs)};
          if (await stageHomeStartupBatch(
            category,
            background.songs,
            profile: profile,
            current:
                _lastSuccessfulProfile == profile &&
                    _lastSuccessfulDiscovery?.category == category
                ? _lastSuccessfulDiscovery
                : current,
            exclude: liveExcluded,
            releases: background.albums,
            artists: background.artists,
          )) {
            return;
          }
        }
      }
    } on Object catch (error) {
      logger.log('Unable to prepare next Home batch', error: error);
    } finally {
      if (identical(_backgroundCatalog, background)) {
        _backgroundCatalog = null;
        background.dispose();
      }
    }
  }

  Future<void> _refreshHome() async {
    if (_refreshing || offlineMode.value) return;
    _nextBatchTimer?.cancel();
    _backgroundCatalog?.dispose();
    _backgroundCatalog = null;
    final nextEdition = _nextEdition();
    final visible = _visibleIds(
      _catalog.length > 0 ? _catalog.songs : _startupPreview?.songs ?? const [],
    );
    final staged = readFreshStagedHomeBatch(
      _category,
      _listeningTaste(),
      exclude: {..._ledger.songs, ...visible},
      profile: _profile,
    );
    final candidate = _newCatalog(exclude: visible);
    _refreshCatalog = candidate;
    setState(() => _refreshing = true);
    try {
      final EchoDiscoveryFeed result;
      if (staged != null &&
          staged.releases.isNotEmpty &&
          staged.artists.isNotEmpty) {
        _resetCatalog(candidate, nextEdition, _category);
        candidate.seedStartup(staged);
        result = staged;
      } else {
        result = await _loadDiscovery(candidate, nextEdition);
      }
      if (!mounted || !identical(_refreshCatalog, candidate)) return;
      if (result.songs.isEmpty ||
          (visible.isNotEmpty &&
              _visibleIds(result.songs).every(visible.contains))) {
        return;
      }
      if (_catalog.hasStartupShelves && !candidate.hasStartupShelves) {
        return;
      }
      final old = _catalog;
      setState(() {
        _refreshCatalog = null;
        _catalog = candidate;
        _emptyPages = 0;
        _loadingMore = false;
        _discoveryEdition = nextEdition;
        _rememberDiscovery(result, candidate);
        _discoveryFuture = Future.value(result);
        _refreshing = false;
      });
      old.dispose();
    } finally {
      if (identical(_refreshCatalog, candidate)) {
        _refreshCatalog = null;
        candidate.dispose();
        if (mounted) setState(() => _refreshing = false);
      }
      if (mounted && !_refreshing) {
        _scheduleNextBatch();
      }
    }
  }

  void _selectCategory(HomeCategory category) {
    if (_explicitCategory && _category == category) return;
    _refreshCatalog?.dispose();
    _refreshCatalog = null;
    _nextBatchTimer?.cancel();
    _backgroundCatalog?.dispose();
    _backgroundCatalog = null;
    _explicitCategory = true;
    _pairs = const [];
    final old = _catalog;
    setState(() {
      _catalog = _newCatalog();
      _category = category;
      _startupPreview = readHomeStartupPreview(category, _listeningTaste());
      _refreshing = false;
      _discoveryEdition = _nextEdition();
      _emptyPages = 0;
      _loadingMore = false;
      _discoveryFuture = _loadInitialDiscovery();
    });
    old.dispose();
  }

  @override
  void initState() {
    super.initState();
    _homeScroll.addListener(_onHomeScroll);
    _readPairs();
    _discoveryEdition = _nextEdition();
    var promoted = false;
    final taste = _listeningTaste();
    final cached = openHomeStartupSession(
      _category,
      taste,
      profile: _profile,
      onPromoted: () => promoted = true,
      onError: (error) =>
          logger.log('Unable to swap Home batches', error: error),
    );
    _startupPreview =
        cached ??
        readHomeStartupPreview(_category, taste, profile: _profile) ??
        readHomeStartupPreview(_category, taste);
    _catalog = _newCatalog();
    if (!promoted ||
        cached == null ||
        cached.releases.isEmpty ||
        cached.artists.isEmpty) {
      _discoveryFuture = _loadInitialDiscovery();
    } else {
      _resetCatalog(_catalog, _discoveryEdition, _category);
      _catalog.seedStartup(cached);
      _lastSuccessfulDiscovery = cached;
      _lastSuccessfulProfile = _profile;
      _discoveryFuture = Future.value(cached);
      unawaited(
        _catalog.publishShelves().catchError((Object error) {
          logger.log('Unable to persist Home discovery IDs', error: error);
        }),
      );
      _scheduleNextBatch();
    }
  }

  Future<void> _warmStartupMetadata(bool Function() stillWaiting) async {
    if (!stillWaiting() || offlineMode.value) return;
    // The gate owns the timeout. Reuse the real screen's first request (or
    // its staged metadata) and never wait for artwork or an audio source.
    await _discoveryFuture;
  }

  BottomTabScrolls? _tabScrolls;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    FridayStartupWarmupScope.maybeOf(context)?.prepare(_warmStartupMetadata);
    final scope = BottomTabScope.maybeOf(context);
    final scrolls = scope?.scrolls;
    if (!identical(_tabScrolls, scrolls)) {
      _tabScrolls?.unregister(0, _homeScroll);
      _tabScrolls = scrolls;
      scrolls?.register(0, _homeScroll);
    }
  }

  @override
  void dispose() {
    _tabScrolls?.unregister(0, _homeScroll);
    _nextBatchTimer?.cancel();
    _backgroundCatalog?.dispose();
    _backgroundCatalog = null;
    _refreshCatalog?.dispose();
    _refreshCatalog = null;
    _catalog.dispose();
    _homeScroll.removeListener(_onHomeScroll);
    _homeScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    if (FridayStartupWarmupScope.maybeOf(context)?.waitingForHome ?? false) {
      // Do not mount the shelves (and start artwork requests) behind Splash.
      return Scaffold(backgroundColor: surface);
    }
    return Scaffold(
      backgroundColor: surface,
      body: StreamBuilder<(String?, Uri?)>(
        stream: _activeTrack,
        initialData: _trackKey(audioHandler.mediaItem.valueOrNull),
        builder: (context, item) => StreamBuilder<bool>(
          stream: _playing,
          initialData: audioHandler.playbackState.value.playing,
          builder: (context, playing) => Stack(
            fit: StackFit.expand,
            children: [
              HomePlaybackTint(
                key: const ValueKey('home-glass-backdrop'),
                artwork: item.data?.$2,
                active: item.data?.$1 != null && (playing.data ?? false),
                ambient: true,
                fadeAt: .52,
              ),
              _buildFeed(item.data?.$1, playing.data ?? false),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeed(String? activeSong, bool playing) => RefreshIndicator(
    onRefresh: _refreshHome,
    child: CustomScrollView(
      controller: _homeScroll,
      cacheExtent: 0,
      key: const PageStorageKey<String>('lokify-home-feed'),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverAppBar(
          title: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(appDisplayName, maxLines: 1, softWrap: false),
          ),
          leading: const ExcludeSemantics(child: SizedBox(width: 56)),
          actions: const [
            SizedBox(
              width: 56,
              child: HomeUpdateButton(fallback: HomeDeveloperButton()),
            ),
          ],
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          scrolledUnderElevation: 0,
          flexibleSpace: const LiquidGlass(
            key: ValueKey('lokify-glass-header'),
            radius: 0,
            frosted: true,
            child: SizedBox.expand(),
          ),
          toolbarHeight: 64,
          centerTitle: true,
          floating: true,
          snap: true,
        ),
        SliverPadding(
          padding: commonSingleChildScrollViewPadding,
          sliver: SliverList.list(
            children: [
              ValueListenableBuilder<String?>(
                valueListenable: announcementURL,
                builder: (_, _url, __) {
                  if (_url == null) return const SizedBox.shrink();
                  final isSponsorshipAnnouncement =
                      isSponsorshipAnnouncementUrl(_url);
                  final _message = isSponsorshipAnnouncement
                      ? context.l10n!.sponsorProject
                      : context.l10n!.newAnnouncement;
                  final _icon = isSponsorshipAnnouncement
                      ? FluentIcons.heart_24_filled
                      : FluentIcons.megaphone_24_filled;

                  return AnnouncementBox(
                    message: _message,
                    url: _url,
                    icon: _icon,
                    onDismiss: () async {
                      announcementURL.value = null;
                    },
                  );
                },
              ),
              EchoDiscovery(
                key: ValueKey(_profile),
                feed: _discoveryFuture,
                startupPreview: _startupPreview,
                onRefresh: () => unawaited(_refreshHome()),
                edition: _discoveryEdition,
                activeSong: activeSong,
                playing: playing,
                catalog: _catalog,
                allowPagination: false,
                category: _category,
                onCategoryChanged: _selectCategory,
              ),
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SongCatalogSliver(
            catalog: _catalog,
            placeholderSongs: _startupPreview?.songs ?? const [],
            activeSong: activeSong,
            playing: playing,
            onLoadMore: () => unawaited(_loadMore(retry: true)),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        const SliverMiniPlayerBottomSpace(),
      ],
    ),
  );
}
