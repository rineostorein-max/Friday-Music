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
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/constants/app_constants.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/main.dart';
import 'package:musify/services/common_services.dart' show userRecentlyPlayed;
import 'package:musify/services/data_manager.dart';
import 'package:musify/services/friday_local_taste.dart';
import 'package:musify/services/friday_taste_pair.dart';
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/services/home_startup_preview.dart';
import 'package:musify/services/music_search_policy.dart';
import 'package:musify/services/music_search_results.dart';
import 'package:musify/services/personalized_song_ranking.dart';
import 'package:musify/services/recommendation_taste.dart';
import 'package:musify/services/settings_manager.dart' show offlineMode;
import 'package:musify/utilities/app_utils.dart';
import 'package:musify/widgets/bottom_tab_scope.dart';
import 'package:musify/widgets/confirmation_dialog.dart';
import 'package:musify/widgets/custom_bar.dart';
import 'package:musify/widgets/custom_search_bar.dart';
import 'package:musify/widgets/glass_modal.dart';
import 'package:musify/widgets/liquid_glass.dart';
import 'package:musify/widgets/mini_player_bottom_space.dart';
import 'package:musify/widgets/section_title.dart';
import 'package:musify/widgets/song_bar.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import 'package:youtube_music_explode_dart/youtube_music_explode_dart.dart'
    show YoutubeMusicExplode;

// Global notifier so the search history stays reactive across the app.
final ValueNotifier<List> searchHistoryNotifier = ValueNotifier<List>(
  Hive.box('user').get('searchHistory', defaultValue: []),
);

void reloadSearchHistoryFromStorage() {
  searchHistoryNotifier.value = Hive.box('user')
      .get('searchHistory', defaultValue: []);
}

const _maxHistoryItems = 30;
const _queryDebounce = Duration(milliseconds: 300);
const _searchPrefetchDepth = .68;
const _searchBatchSize = 30;
const _discoverHistoryKey = 'searchDiscoverySeenV1';

class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    this.loadSongs,
    this.loadPage = fetchMusicSearchPage,
    this.loadDiscoverySongs,
    this.readTasteProfile,
  });

  final Future<List<dynamic>> Function(String query)? loadSongs;
  final MusicSearchPageLoader loadPage;
  final Future<List<Map>> Function(String query)? loadDiscoverySongs;
  final SearchTasteProfile Function()? readTasteProfile;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _searchBar = TextEditingController();
  final FocusNode _inputNode = FocusNode();

  final _scroll = ScrollController();
  Timer? _queryTimer;
  YoutubeExplode? _keywordClient;
  List<String> _keywords = const [];
  YoutubeMusicExplode? _searchClient;
  YoutubeMusicExplode? _discoveryClient;
  Object? _discoveryRequest;
  final List<Map> _songs = [];
  MusicSearchSession? _session;
  bool _loadingMore = false;
  bool _loadError = false;
  int _emptyAutoPages = 0;
  List<Map> _discovery = [];
  final _discoverySeen = <String>{};
  final _querySeen = <String>{};
  StreamSubscription<List<Map>>? _discoverySubscription;
  bool? _searchTabActive;
  bool _discovering = false;
  int _edition = 0;

  SearchTasteProfile _readProfile({bool forDiscovery = false}) {
    final custom = widget.readTasteProfile;
    if (custom != null) return custom();
    if (!Hive.isBoxOpen('user')) return const SearchTasteProfile();
    final taste = getPlaybackTaste();
    final signals = getRecommendationSignals();
    final pairs = forDiscovery
        ? getFridayTastePairs()
        : const <FridayTastePair>[];
    final language =
        pairs.firstOrNull?.primaryLanguage ??
        HomeCategory.values
            .where(
              (category) =>
                  category.isLanguage &&
                  category.languageCode == signals.languages.firstOrNull,
            )
            .firstOrNull;
    return SearchTasteProfile(
      taste: taste,
      pairs: pairs,
      language: language,
      artists: signals.artists,
      moods: signals.moods,
      recentIds: {
        for (final song in userRecentlyPlayed.value.whereType<Map>().take(24))
          if (song['ytid'] case final String id) id,
      },
      previousIds: forDiscovery
          ? {..._discoverySeen, ..._querySeen}
          : {..._querySeen, ..._discoverySeen},
    );
  }

  void _handleSearchTabVisibility(bool isActive) {
    if (isActive == _searchTabActive) return;
    _searchTabActive = isActive;
    if (isActive) {
      _queueDiscovery();
    } else {
      _inputNode.unfocus();
      _stopDiscovery();
      _stopKeywordRequest();
    }
  }

  void _rememberDiscoveryRows() {
    if (_searchTabActive == false ||
        _searchBar.text.trim().isNotEmpty ||
        !Hive.isBoxOpen('userNoBackup') ||
        _discovery.isEmpty) {
      return;
    }
    var changed = false;
    for (final row in _discovery.take(8)) {
      final id = row['ytid'];
      if (id is String && _discoverySeen.add(id)) changed = true;
    }
    while (_discoverySeen.length > 180) {
      _discoverySeen.remove(_discoverySeen.first);
    }
    if (changed) {
      unawaited(
        Hive.box('userNoBackup')
            .put(_discoverHistoryKey, _discoverySeen.toList())
            .catchError((Object error) {
              logger.log('Could not save seen recommendations', error: error);
            }),
      );
    }
  }

  void _queueDiscovery() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _searchTabActive == false ||
          _searchBar.text.trim().isNotEmpty)
        return;
      _loadDiscovery();
    });
  }

  void _loadDiscovery() {
    if (_discovering ||
        (widget.loadDiscoverySongs == null &&
            (widget.loadPage != fetchMusicSearchPage ||
                widget.loadSongs != null ||
                !Hive.isBoxOpen('settings') ||
                offlineMode.value))) {
      return;
    }
    _rememberDiscoveryRows();
    final profile = _readProfile(forDiscovery: true);
    final cache = readHomeStartupPreview(
      profile.discoveryLanguage,
      profile.taste,
    );
    final cached = profile.order(
      (cache?.songs ?? const <Map>[]).where(
        (song) =>
            profile.matchesDiscovery(song) &&
            !profile.alreadyKnown(song) &&
            !_discoverySeen.contains(song['ytid']) &&
            isCleanMusicMap(song),
      ),
    );
    final edition = _edition++;
    final request = _discoveryRequest = Object();
    final client = _discoveryClient = widget.loadDiscoverySongs == null
        ? YoutubeMusicExplode()
        : null;
    setState(() {
      _discovering = true;
      _discovery = cached.take(12).toList();
    });
    _rememberDiscoveryRows();
    var receivedFresh = false;
    _discoverySubscription =
        discoverFreshSongs(
          profile: profile,
          edition: edition,
          exclude: _discoverySeen,
          load:
              widget.loadDiscoverySongs ??
              (query) async => (await fetchMusicSearchPage(
                query,
                null,
                client: client!.music,
              )).songs,
        ).listen(
          (batch) {
            if (!mounted || _discoveryRequest != request) return;
            setState(() {
              if (!receivedFresh) _discovery.clear();
              receivedFresh = true;
              _discovery.addAll(batch);
            });
            _rememberDiscoveryRows();
          },
          onDone: () {
            if (!mounted || _discoveryRequest != request) return;
            setState(_stopDiscovery);
          },
        );
  }

  void _stopDiscovery() {
    _discoveryRequest = null;
    _discoveryClient?.close();
    _discoveryClient = null;
    unawaited(_discoverySubscription?.cancel());
    _discoverySubscription = null;
    _discovering = false;
  }

  void _stopKeywordRequest() {
    final client = _keywordClient;
    _keywordClient = null;
    client?.close();
  }

  void _stopSongRequest() {
    _session?.close();
    _session = null;
    _searchClient?.close();
    _searchClient = null;
  }

  /// The query the current results belong to. Empty means "no search active".
  String _activeQuery = '';

  @override
  void initState() {
    super.initState();
    if (Hive.isBoxOpen('userNoBackup')) {
      final saved = Hive.box('userNoBackup').get(_discoverHistoryKey);
      if (saved is List)
        _discoverySeen.addAll(saved.whereType<String>().take(180));
    }
    _scroll.addListener(_loadNearEnd);
    _queueDiscovery();
  }

  BottomTabScrolls? _tabScrolls;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = BottomTabScope.maybeOf(context);
    final scrolls = scope?.scrolls;
    if (!identical(_tabScrolls, scrolls)) {
      _tabScrolls?.unregister(1, _scroll);
      _tabScrolls = scrolls;
      scrolls?.register(1, _scroll, searchField: _inputNode);
    }
    if (scope != null) _handleSearchTabVisibility(scope.activeBranch == 1);
  }

  @override
  void dispose() {
    _tabScrolls?.unregister(1, _scroll);
    _queryTimer?.cancel();
    _stopKeywordRequest();
    _stopSongRequest();
    _stopDiscovery();
    _scroll.dispose();
    _searchBar.dispose();
    _inputNode.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _queryTimer?.cancel();
    final query = value.trim();
    if (_session != null && _activeQuery == query) return;
    if (query.isEmpty || isBlockedVocalSearch(query)) {
      unawaited(_search(query));
      return;
    }

    setState(() {
      _resetResults();
      _stopDiscovery();
      _keywords = const [];
      _activeQuery = '';
    });
    _queryTimer = Timer(_queryDebounce, () {
      if (mounted && _searchBar.text.trim() == query) {
        unawaited(_search(query));
      }
    });
  }

  Future<void> _submit([String? query]) async {
    _queryTimer?.cancel();
    if (query != null) {
      _searchBar.value = TextEditingValue(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      );
    }
    _inputNode.unfocus();
    if (_session != null && _activeQuery == _searchBar.text.trim()) {
      if (_loadError) await _loadNext(manual: true);
      return;
    }
    await _search(_searchBar.text);
  }

  void _resetResults() {
    _stopKeywordRequest();
    _stopSongRequest();
    for (final song in _songs.take(25)) {
      if (song['ytid'] case final String id) _querySeen.add(id);
    }
    while (_querySeen.length > 180) {
      _querySeen.remove(_querySeen.first);
    }
    _songs.clear();
    _loadingMore = false;
    _loadError = false;
    _emptyAutoPages = 0;
    if (_scroll.hasClients && _scroll.offset != 0) _scroll.jumpTo(0);
  }

  Future<void> _search(String rawQuery) async {
    final query = rawQuery.trim();
    setState(() {
      _resetResults();
      if (query.isNotEmpty) _stopDiscovery();
      _activeQuery = query;
      _keywords = const [];
    });
    if (query.isEmpty) {
      _queueDiscovery();
      return;
    }
    if (isBlockedVocalSearch(query)) return;

    if (widget.loadPage == fetchMusicSearchPage &&
        widget.loadSongs == null &&
        query.length >= 2 &&
        !offlineMode.value) {
      unawaited(_loadKeywords(query));
    }
    final legacy = widget.loadSongs;
    final client = _searchClient =
        legacy == null && widget.loadPage == fetchMusicSearchPage
        ? YoutubeMusicExplode()
        : null;
    final MusicSearchPageLoader load;
    if (client != null) {
      load = (query, cursor) =>
          fetchMusicSearchPage(query, cursor, client: client.music);
    } else if (legacy != null) {
      load = (query, _) async =>
          MusicSearchPage((await legacy(query)).whereType<Map>().toList());
    } else {
      load = widget.loadPage;
    }
    _session = MusicSearchSession(
      query,
      load,
      refinements: legacy == null,
      profile: _readProfile(),
    );
    _saveToHistory(query);
    recordFridaySearchQuery(query);
    await _loadNext();
  }

  Future<void> _loadKeywords(String query) async {
    final client = _keywordClient = YoutubeExplode();
    try {
      final keywords = await client.search
          .getQuerySuggestions(query)
          .timeout(const Duration(seconds: 2));
      if (!mounted ||
          _keywordClient != client ||
          _searchBar.text.trim() != query)
        return;
      setState(() => _keywords = keywords.take(12).toList(growable: false));
    } on Object {
      // Saved keyword history still works when autocomplete is unavailable.
    } finally {
      if (_keywordClient == client) _stopKeywordRequest();
    }
  }

  void _loadNearEnd() {
    if (_searchTabActive == false ||
        !_scroll.hasClients ||
        !_scroll.position.hasContentDimensions ||
        _emptyAutoPages >= 2 ||
        _loadError) {
      return;
    }
    final position = _scroll.position;
    // Fetch at 68% depth, well before the existing bottom control is visible.
    // The pixel guard also helps an especially short first provider page.
    if (position.pixels < position.maxScrollExtent * _searchPrefetchDepth &&
        position.extentAfter > 420) {
      return;
    }
    unawaited(_loadNext());
  }

  Future<void> _loadNext({bool manual = false}) async {
    final session = _session;
    if (session == null || !session.hasMore || _loadingMore) return;
    setState(() {
      _loadingMore = true;
      _loadError = false;
      if (manual) _emptyAutoPages = 0;
    });
    try {
      // Render the first nonempty provider page immediately. Subsequent
      // calls can combine small continuation pages in the background.
      final songs = await session.loadNext(
        targetSize: _songs.isEmpty ? 1 : _searchBatchSize,
        maxSize: _searchBatchSize,
      );
      if (!mounted || _session != session) return;
      setState(() {
        _songs.addAll(songs);
        _emptyAutoPages = songs.isEmpty ? _emptyAutoPages + 1 : 0;
      });
    } catch (e, stackTrace) {
      if (!mounted || _session != session) return;
      logger.log(
        'Error while searching songs',
        error: e,
        stackTrace: stackTrace,
      );
      setState(() => _loadError = true);
    } finally {
      if (mounted && _session == session) {
        setState(() => _loadingMore = false);
        // Recheck after layout: the user may already be past the threshold,
        // or a short / fully filtered batch may not fill the viewport.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _session == session) _loadNearEnd();
        });
      }
    }
  }

  void _saveToHistory(String query) {
    // Re-searching an old query moves it back to the top.
    final updated = List.from(searchHistoryNotifier.value)
      ..remove(query)
      ..insert(0, query);
    if (updated.length > _maxHistoryItems) {
      updated.removeRange(_maxHistoryItems, updated.length);
    }
    _writeHistory(updated);
  }

  Future<void> _removeFromHistory(String query) async {
    final confirm = await _showConfirmationDialog() ?? false;
    if (!mounted || !confirm) return;
    _writeHistory(List.from(searchHistoryNotifier.value)..remove(query));
  }

  void _writeHistory(List updated) {
    searchHistoryNotifier.value = updated;
    unawaited(addOrUpdateData<List>('user', 'searchHistory', updated));
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final input = _searchBar.text.trim();

    return Scaffold(
      appBar: GlassAppBar(title: Text(context.l10n!.search)),
      body: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth != 0) return false;
          if (notification is ScrollStartNotification &&
              notification.dragDetails != null) {
            _emptyAutoPages = 0;
          } else if (notification is OverscrollNotification &&
              notification.overscroll > 0) {
            _loadNearEnd();
          }
          return false;
        },
        child: CustomScrollView(
          key: const ValueKey('music-search-scroll'),
          controller: _scroll,
          cacheExtent: 0,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: commonSingleChildScrollViewPadding,
              sliver: SliverToBoxAdapter(
                child: CustomSearchBar(
                  controller: _searchBar,
                  focusNode: _inputNode,
                  labelText: '${context.l10n!.search}...',
                  onChanged: _onChanged,
                  onSubmitted: (_) => _submit(),
                ),
              ),
            ),
            if (input.isEmpty) ..._buildDiscoverySlivers(primaryColor),
            SliverPadding(
              padding: commonSingleChildScrollViewPadding,
              sliver: SliverToBoxAdapter(
                child: _buildQueries(input, primaryColor),
              ),
            ),
            if (_activeQuery.isNotEmpty)
              ..._buildResultSlivers(context, primaryColor),
            const SliverMiniPlayerBottomSpace(),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildDiscoverySlivers(Color color) => [
    if (_discovery.isNotEmpty || _discovering)
      SliverPadding(
        padding: commonSingleChildScrollViewPadding,
        sliver: SliverToBoxAdapter(
          child: SectionTitle(
            'Recommended for you',
            color,
            icon: FluentIcons.music_note_1_24_filled,
          ),
        ),
      ),
    SliverPadding(
      padding: commonSingleChildScrollViewPadding,
      sliver: SliverList.builder(
        itemCount: _discovery.length,
        itemBuilder: (context, i) => SongBar(
          _discovery[i],
          true,
          key: listItemKey('search_discovery', i, _discovery[i]),
          showMusicDuration: true,
          borderRadius: getItemBorderRadius(i, _discovery.length),
        ),
      ),
    ),
    if (_discovering && _discovery.isEmpty)
      const SliverToBoxAdapter(
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ),
  ];

  /// Keyword completions are text-only and stay above playable results.
  Widget _buildQueries(String input, Color primaryColor) {
    return ValueListenableBuilder<List>(
      key: const ValueKey('queries'),
      valueListenable: searchHistoryNotifier,
      builder: (context, history, _) {
        final isHistory = input.isEmpty;
        final needle = input.toLowerCase();
        final seen = <String>{};
        final items =
            [...history.whereType<String>(), if (!isHistory) ..._keywords]
                .map((query) => query.trim())
                .where((query) {
                  if (query.isEmpty || isBlockedVocalSearch(query))
                    return false;
                  final key = query.toLowerCase();
                  return (isHistory ||
                          (key != needle && key.contains(needle))) &&
                      seen.add(key);
                })
                .take(isHistory ? _maxHistoryItems : 8)
                .toList();
        if (items.isEmpty) return const SizedBox.shrink();
        return Column(
          children: [
            if (!isHistory)
              SectionTitle(
                'Suggestions',
                primaryColor,
                icon: FluentIcons.search_24_regular,
              ),
            for (var i = 0; i < items.length; i++)
              CustomBar(
                items[i],
                FluentIcons.search_24_regular,
                borderRadius: getItemBorderRadius(i, items.length),
                onTap: () => _submit(items[i]),
                onLongPress: isHistory
                    ? () => _removeFromHistory(items[i])
                    : null,
              ),
          ],
        );
      },
    );
  }

  List<Widget> _buildResultSlivers(BuildContext context, Color primaryColor) {
    final hasMore = _session?.hasMore ?? false;
    return [
      if (_songs.isNotEmpty) ...[
        SliverPadding(
          padding: commonSingleChildScrollViewPadding,
          sliver: SliverToBoxAdapter(
            child: SectionTitle(
              context.l10n!.songs,
              primaryColor,
              icon: FluentIcons.music_note_1_24_filled,
            ),
          ),
        ),
        SliverPadding(
          padding: commonSingleChildScrollViewPadding,
          sliver: SliverList.builder(
            itemCount: _songs.length,
            itemBuilder: (context, i) => SongBar(
              _songs[i],
              true,
              key: listItemKey('search_song', i, _songs[i]),
              showMusicDuration: true,
              borderRadius: getItemBorderRadius(i, _songs.length),
            ),
          ),
        ),
      ],
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Center(
            child: _loadingMore && _songs.isEmpty
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : _loadingMore
                ? const SizedBox(height: 20)
                : hasMore
                ? TextButton(
                    onPressed: () => unawaited(_loadNext(manual: true)),
                    child: Text(_loadError ? 'Try again' : 'Load more songs'),
                  )
                : _songs.isEmpty
                ? const Text('No results found')
                : const SizedBox.shrink(),
          ),
        ),
      ),
    ];
  }

  Future<bool?> _showConfirmationDialog() {
    return showGlassDialog<bool>(
      context: context,
      builder: (dialogContext) => ConfirmationDialog(
        confirmationMessage: dialogContext.l10n!.removeSearchQueryQuestion,
        submitMessage: dialogContext.l10n!.confirm,
        onCancel: () => Navigator.of(dialogContext).pop(false),
        onSubmit: () => Navigator.of(dialogContext).pop(true),
      ),
    );
  }
}
