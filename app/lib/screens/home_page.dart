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
  HomeCategory _category = HomeCategory.malayalam;
  bool _explicitCategory = false;
  late final HomeSongCatalog _catalog;
  final _homeScroll = ScrollController();
  int _autoPagesRemaining = 2;
  bool _autoPageScheduled = false;

  void _queueNextVisiblePage() {
    if (_autoPageScheduled || _autoPagesRemaining == 0) return;
    _autoPageScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoPageScheduled = false;
      if (!mounted ||
          _refreshing ||
          !_homeScroll.hasClients ||
          !_homeScroll.position.hasContentDimensions ||
          _catalog.loading ||
          !_catalog.hasMore ||
          _catalog.retryRequired) {
        return;
      }
      final nearEnd = _atPrefetchThreshold(_homeScroll.position);
      if (!nearEnd && _catalog.length >= 12) return;
      if (_autoPagesRemaining <= 0) return;
      _autoPagesRemaining--;
      unawaited(_catalog.loadNext());
    });
  }

  bool _atPrefetchThreshold(ScrollMetrics metrics) =>
      metrics.maxScrollExtent > 0 &&
      metrics.pixels >= metrics.maxScrollExtent * .67;

  late final _playing = audioHandler.playbackState
      .map((state) => state.playing)
      .distinct();
  late final _activeTrack = audioHandler.mediaItem.map(_trackKey).distinct();

  static (String?, Uri?) _trackKey(MediaItem? item) =>
      (item?.extras?['ytid']?.toString() ?? item?.id, item?.artUri);

  List<HomeCategory> _listenedCategories() {
    final languages = getFridayTasteLanguages();
    final moods = getFridayTasteMoods();
    return [
      for (final language in languages)
        ...HomeCategory.values.where(
          (c) => c.isLanguage && c.languageCode == language,
        ),
      for (final mood in moods)
        ...HomeCategory.values.where((c) => !c.isLanguage && c.name == mood),
    ];
  }

  HomeCategory _preferredCategory() =>
      _listenedCategories().firstOrNull ?? HomeCategory.malayalam;

  HomeTaste _listeningTaste() {
    Map<String, double> weights(List<String> values) => {
      for (final (i, key) in values.indexed) key: 1 / (i + 1),
    };
    return HomeTaste(
      languages: weights(getFridayTasteLanguages()),
      moods: weights(getFridayTasteMoods()),
      artists: weights(getFridayTasteArtists().map(homeArtistKey).toList()),
    );
  }

  List<String> _preferredQueries(HomeCategory category) {
    if (category == HomeCategory.trending) return const [];
    final categoryQuery = category.label.replaceAll(' / ', ' ');
    return [
      for (final artist in getFridayTasteArtists().take(3))
        '$categoryQuery $artist official songs',
    ];
  }

  Map<String, HomeCategory> _mixQueries(
    HomeCategory primary,
    List<HomeCategory> listened,
  ) {
    if (_explicitCategory || listened.isEmpty) return const {};
    final secondary = listened
        .where((category) => category != primary)
        .take(3)
        .toList();
    final discoveries = HomeCategory.values
        .where(
          (category) => category.isLanguage && !listened.contains(category),
        )
        .toList();
    final fresh = (discoveries.isEmpty
        ? HomeCategory.values
              .where((c) => c.isLanguage && c != primary)
              .toList()
        : discoveries);
    final discovery =
        fresh[(_discoveryEdition + DateTime.now().day) % fresh.length];
    final sources = secondary.isEmpty ? [discovery] : secondary;
    final result = <String, HomeCategory>{};
    final primarySeeds = [
      ..._preferredQueries(primary).take(1),
      ...primary.queries,
    ];
    for (var index = 0; index < primarySeeds.length; index++) {
      result[primarySeeds[index]] = primary;
      if (index == 0) {
        for (final source in sources.take(2)) {
          result[source.queries.first] = source;
        }
        result['latest ${discovery.label} original songs'] = discovery;
      }
    }
    return result;
  }

  void _resetCatalog(
    HomeSongCatalog catalog,
    int edition,
    HomeCategory category,
  ) {
    final listened = _explicitCategory
        ? const <HomeCategory>[]
        : _listenedCategories();
    catalog.reset(
      edition,
      category: category,
      preferredQueries: _preferredQueries(category),
      mixQueries: _mixQueries(category, listened),
      mixCategories: listened,
    );
  }

  Future<EchoDiscoveryFeed> _loadDiscovery() async {
    final edition = _discoveryEdition;
    final category = _category;
    _autoPagesRemaining = 2;
    _resetCatalog(_catalog, edition, category);
    await _catalog.loadNext(initial: true);
    if (!mounted || edition != _discoveryEdition) {
      return EchoDiscoveryFeed(const [], const [], category: category);
    }
    final taste = _listeningTaste();
    if (!_homeScroll.hasClients || _homeScroll.offset <= 0) {
      _catalog.rankInitialSongs(taste);
    }
    final result = EchoDiscoveryFeed(
      _catalog.albums,
      _catalog.songs.toList(growable: false),
      artists: _catalog.artists,
      category: category,
      taste: taste,
    );
    if (result.songs.isEmpty &&
        _lastSuccessfulDiscovery?.category == category) {
      // A temporary outage does not erase working playback shortcuts while
      // the catalog can retry. Never republish those IDs as fresh results.
      return _lastSuccessfulDiscovery!;
    }
    if (result.songs.isNotEmpty) {
      _lastSuccessfulDiscovery = result;
      _startupPreview = null;
      unawaited(
        saveHomeStartupPreview(result).catchError((Object error) {
          logger.log('Unable to cache Home preview', error: error);
        }),
      );
    }
    // Disk persistence must not delay the first visible live batch.
    unawaited(
      _catalog.publishShelves().catchError((Object error) {
        logger.log('Unable to persist Home discovery IDs', error: error);
      }),
    );
    return result;
  }

  void _scheduleNextBatch() {
    _nextBatchTimer?.cancel();
    _backgroundCatalog?.dispose();
    _backgroundCatalog = null;
    final category = _category;
    final edition = _discoveryEdition;
    _nextBatchTimer = Timer(const Duration(seconds: 4), () {
      unawaited(_prepareNextBatch(category, edition));
    });
  }

  Future<void> _prepareNextBatch(HomeCategory category, int edition) async {
    if (!mounted ||
        offlineMode.value ||
        _category != category ||
        _discoveryEdition != edition ||
        hasStagedHomeStartupBatch(category)) {
      return;
    }
    final shown = HomeSeenLedger.open();
    final current = _lastSuccessfulDiscovery?.category == category
        ? _lastSuccessfulDiscovery
        : _startupPreview;
    final excluded = {
      ...shown.songs,
      ...homeStartupTrackIds(_catalog.songs),
      ...homeStartupTrackIds(current?.songs ?? const []),
    };
    final background = HomeSongCatalog(
      ledger: HomeSeenLedger(songs: excluded),
      songLimit: homeStartupBatchSize,
    );
    _backgroundCatalog = background;
    try {
      _resetCatalog(
        background,
        DateTime.now().millisecondsSinceEpoch ~/ 60000,
        category,
      );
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
          final liveExcluded = {
            ...excluded,
            ...homeStartupTrackIds(_catalog.songs),
          };
          if (await stageHomeStartupBatch(
            category,
            background.songs,
            current: _lastSuccessfulDiscovery?.category == category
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
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _startupPreview = null;
      if (!_explicitCategory) _category = _preferredCategory();
      _discoveryEdition++;
      _discoveryFuture = _loadDiscovery();
    });
    _scheduleNextBatch();
    final edition = _discoveryEdition;
    try {
      await _discoveryFuture;
    } finally {
      if (mounted && edition == _discoveryEdition) {
        setState(() => _refreshing = false);
        _queueNextVisiblePage();
      }
    }
  }

  void _selectCategory(HomeCategory category) {
    _explicitCategory = true;
    if (_category == category) return;
    setState(() {
      _category = category;
      _startupPreview = readHomeStartupPreview(category, _listeningTaste());
      _refreshing = false;
      _discoveryEdition++;
      _discoveryFuture = _loadDiscovery();
    });
    _scheduleNextBatch();
  }

  @override
  void initState() {
    super.initState();
    _category = _preferredCategory();
    final taste = _listeningTaste();
    final cached = openHomeStartupSession(
      _category,
      taste,
      onError: (error) =>
          logger.log('Unable to swap Home batches', error: error),
    );
    _startupPreview = cached ?? readHomeStartupPreview(_category, taste);
    _catalog = HomeSongCatalog(
      ledger: HomeSeenLedger.open(),
      initialBatchSize: homeStartupBatchSize,
      pageBatchSize: 28,
    )..addListener(_queueNextVisiblePage);
    if (cached == null || cached.songs.length < homeStartupBatchSize) {
      _discoveryFuture = _loadDiscovery();
    } else {
      _resetCatalog(_catalog, _discoveryEdition, _category);
      _catalog.seedStartup(cached);
      _lastSuccessfulDiscovery = cached;
      _discoveryFuture = Future.value(cached);
      unawaited(
        _catalog.publishShelves().catchError((Object error) {
          logger.log('Unable to persist Home discovery IDs', error: error);
        }),
      );
    }
    _scheduleNextBatch();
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
    _catalog.removeListener(_queueNextVisiblePage);
    _catalog.dispose();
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
    child: NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.depth == 0 &&
            notification.metrics.axis == Axis.vertical &&
            _atPrefetchThreshold(notification.metrics) &&
            ((notification is ScrollUpdateNotification &&
                    (notification.scrollDelta ?? 0) > 0) ||
                (notification is OverscrollNotification &&
                    notification.overscroll > 0))) {
          // A user scroll renews the bounded prefetch allowance. A completed
          // request can keep filling a short viewport without another swipe.
          _autoPagesRemaining = 2;
          _queueNextVisiblePage();
        }
        return false;
      },
      child: CustomScrollView(
        controller: _homeScroll,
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
                  feed: _discoveryFuture,
                  startupPreview: _startupPreview,
                  onRefresh: () => unawaited(_refreshHome()),
                  edition: _discoveryEdition,
                  activeSong: activeSong,
                  playing: playing,
                  catalog: _catalog,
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
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
          const SliverMiniPlayerBottomSpace(),
        ],
      ),
    ),
  );
}
