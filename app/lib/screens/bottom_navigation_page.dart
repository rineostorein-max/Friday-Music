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
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/constants/app_constants.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/main.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/utilities/flutter_bottom_sheet.dart'
    show closeCurrentBottomSheet;
import 'package:musify/widgets/bottom_tab_scope.dart';
import 'package:musify/widgets/liquid_glass.dart';
import 'package:musify/widgets/mini_player.dart';

class BottomNavigationPage extends StatefulWidget {
  const BottomNavigationPage({
    required this.child,
    required this.branchNavigatorKeys,
    super.key,
  });

  final StatefulNavigationShell child;
  final List<GlobalKey<NavigatorState>> branchNavigatorKeys;

  @override
  State<BottomNavigationPage> createState() => _BottomNavigationPageState();
}

class _BottomNavigationPageState extends State<BottomNavigationPage> {
  late final _miniPlayerVisibilityStream = audioHandler.mediaItem
      .map((mediaItem) => mediaItem != null)
      .distinct();

  bool? _previousOfflineMode;

  final _tabScrolls = BottomTabScrolls();
  static const _doubleTapWindow = Duration(milliseconds: 300);
  static const _singleTapScrollBranches = {0, 1};
  static const _settingsBranch = 3;
  int? _armedBranch;
  Timer? _retapTimer;
  int? _visibleBranch;

  void _clearRetap() {
    _armedBranch = null;
    _retapTimer?.cancel();
    _retapTimer = null;
  }

  @override
  void dispose() {
    _clearRetap();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visibleBranch = widget.child.currentIndex;
    if (_visibleBranch != visibleBranch) {
      _clearRetap();
      _visibleBranch = visibleBranch;
    }
    return PopScope(
      canPop: widget.child.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;

        final currentIndex = widget.child.currentIndex;
        if (currentIndex != 0) {
          widget.child.goBranch(0);
        } else {
          SystemNavigator.pop();
        }
      },
      child: ValueListenableBuilder<bool>(
        valueListenable: offlineMode,
        builder: (context, isOfflineMode, _) {
          if (_previousOfflineMode != null &&
              _previousOfflineMode != isOfflineMode) {
            SchedulerBinding.instance.addPostFrameCallback((_) {
              _handleOfflineModeChange(isOfflineMode);
            });
          }
          _previousOfflineMode = isOfflineMode;

          return LayoutBuilder(
            builder: (context, constraints) {
              final isLargeScreen = MediaQuery.of(context).size.width >= 600;
              final items = _getNavigationItems(isOfflineMode);

              return Scaffold(
                extendBody: !isLargeScreen,
                body: SafeArea(
                  bottom: isLargeScreen,
                  child: Row(
                    children: [
                      if (isLargeScreen)
                        NavigationRail(
                          labelType: NavigationRailLabelType.selected,
                          destinations: items
                              .map(
                                (item) => NavigationRailDestination(
                                  icon: Icon(item.icon),
                                  selectedIcon: Icon(item.selectedIcon),
                                  label: Text(item.label),
                                ),
                              )
                              .toList(),
                          selectedIndex: _getCurrentIndex(items, isOfflineMode),
                          onDestinationSelected: (index) =>
                              _onTabTapped(index, items),
                        ),
                      Expanded(
                        child: StreamBuilder<bool>(
                          initialData: audioHandler.mediaItem.value != null,
                          stream: _miniPlayerVisibilityStream,
                          builder: (context, snapshot) {
                            final mediaQuery = MediaQuery.of(context);
                            final isMiniPlayerVisible = snapshot.data ?? false;
                            final bottomPadding = !isMiniPlayerVisible
                                ? mediaQuery.padding.bottom
                                : mediaQuery.padding.bottom +
                                      miniPlayerTotalHeight;

                            return Stack(
                              alignment: Alignment.bottomCenter,
                              children: [
                                MediaQuery(
                                  data: mediaQuery.copyWith(
                                    padding: mediaQuery.padding.copyWith(
                                      bottom: bottomPadding,
                                    ),
                                  ),
                                  child: BottomTabScope(
                                    activeBranch: visibleBranch,
                                    scrolls: _tabScrolls,
                                    child: widget.child,
                                  ),
                                ),
                                Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    8,
                                    8,
                                    8,
                                    8 +
                                        (isLargeScreen
                                            ? 0
                                            : mediaQuery.padding.bottom),
                                  ),
                                  child: const MiniPlayer(),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                bottomNavigationBar: !isLargeScreen
                    ? SafeArea(
                        top: false,
                        minimum: const EdgeInsets.fromLTRB(14, 3, 14, 9),
                        child: LiquidGlass(
                          key: const ValueKey('lokify-glass-dock'),
                          radius: 34,
                          dense: true,
                          frosted: true,
                          child: NavigationBar(
                            backgroundColor: Colors.transparent,
                            surfaceTintColor: Colors.transparent,
                            height: 62,
                            indicatorColor: Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: .19),
                            indicatorShape: const StadiumBorder(),
                            selectedIndex: _getCurrentIndex(
                              items,
                              isOfflineMode,
                            ),
                            labelBehavior:
                                languageSetting == const Locale('en', '')
                                ? NavigationDestinationLabelBehavior.alwaysShow
                                : NavigationDestinationLabelBehavior.alwaysHide,
                            onDestinationSelected: (index) =>
                                _onTabTapped(index, items),
                            destinations: items
                                .map(
                                  (item) => NavigationDestination(
                                    icon: Icon(item.icon),
                                    selectedIcon: Icon(item.selectedIcon),
                                    label: item.label,
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                      )
                    : null,
              );
            },
          );
        },
      ),
    );
  }

  List<_NavigationItem> _getNavigationItems(bool isOfflineMode) {
    final items = <_NavigationItem>[
      _NavigationItem(
        icon: FluentIcons.home_24_regular,
        selectedIcon: FluentIcons.home_24_filled,
        label: context.l10n?.home ?? 'Home',
        shellIndex: 0,
      ),
    ];

    // Only add search tab in online mode
    if (!isOfflineMode) {
      items.add(
        _NavigationItem(
          icon: FluentIcons.search_24_regular,
          selectedIcon: FluentIcons.search_24_filled,
          label: context.l10n?.search ?? 'Search',
          shellIndex: 1,
        ),
      );
    }

    items.addAll([
      _NavigationItem(
        icon: FluentIcons.book_24_regular,
        selectedIcon: FluentIcons.book_24_filled,
        label: context.l10n?.library ?? 'Library',
        shellIndex: 2,
      ),
      _NavigationItem(
        icon: FluentIcons.settings_24_regular,
        selectedIcon: FluentIcons.settings_24_filled,
        label: context.l10n?.settings ?? 'Settings',
        shellIndex: 3,
      ),
    ]);

    return items;
  }

  void _handleOfflineModeChange(bool isOfflineMode) {
    if (!mounted || offlineMode.value != isOfflineMode) return;

    // GoRouter handles declarative redirects; the shell index also catches a
    // Search detail opened with push(), whose URL may not reflect its branch.
    if (isOfflineMode && widget.child.currentIndex == 1) {
      closeCurrentBottomSheet();
      widget.child.goBranch(0, initialLocation: true);
      _clearRetap();
    }
  }

  void _onTabTapped(int index, List<_NavigationItem> items) {
    if (index >= items.length) return;
    final branch = items[index].shellIndex;
    final currentBranch = widget.child.currentIndex;

    // A normal destination switch never waits for a potential second tap.
    if (branch != currentBranch) {
      _clearRetap();
      closeCurrentBottomSheet();
      widget.child.goBranch(branch);
      return;
    }

    // Keep the Library's existing branch reset behavior.
    if (!_singleTapScrollBranches.contains(branch) &&
        branch != _settingsBranch) {
      _clearRetap();
      closeCurrentBottomSheet();
      widget.child.goBranch(branch, initialLocation: true);
      return;
    }

    // Only Settings keeps the existing two-tap gesture.
    if (branch == _settingsBranch && _armedBranch != branch) {
      _clearRetap();
      _armedBranch = branch;
      _retapTimer = Timer(_doubleTapWindow, _clearRetap);
      return;
    }

    _clearRetap();
    final isNested =
        widget.branchNavigatorKeys[branch].currentState?.canPop() ?? false;
    if (isNested) {
      // Reset a nested Settings screen immediately, without scrolling the
      // hidden root underneath it. Leave Home/Search details unchanged.
      if (branch == _settingsBranch) {
        closeCurrentBottomSheet();
        widget.child.goBranch(branch, initialLocation: true);
      }
      return;
    }

    unawaited(
      _tabScrolls.scrollToTop(
        branch,
        disableAnimations: MediaQuery.disableAnimationsOf(context),
      ),
    );
  }

  int _getCurrentIndex(List<_NavigationItem> items, bool isOfflineMode) {
    final currentShellIndex = widget.child.currentIndex;

    if (items.isEmpty) return 0;

    // Try to find the current shell index in the available items
    final matchedIndex = items.indexWhere(
      (item) => item.shellIndex == currentShellIndex,
    );
    if (matchedIndex != -1) return matchedIndex;

    // If the Search branch (1) is active but Search is hidden in offline mode,
    // fall back to the Home tab.
    if (isOfflineMode && currentShellIndex == 1) return 0;

    // Final fallback: return the first tab to keep UI in a valid state.
    return 0;
  }
}

class _NavigationItem {
  const _NavigationItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.shellIndex,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final int shellIndex;
}
