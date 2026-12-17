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
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/constants/app_constants.dart';
import 'package:musify/constants/version.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/main.dart';
import 'package:musify/screens/search_page.dart';
import 'package:musify/services/common_services.dart';
import 'package:musify/services/data_manager.dart';
import 'package:musify/services/friday_local_taste.dart';
import 'package:musify/services/listening_completion_profile.dart';
import 'package:musify/services/listening_stats_service.dart';
import 'package:musify/services/playlist_download_service.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/theme/app_colors.dart';
import 'package:musify/theme/app_themes.dart';
import 'package:musify/utilities/flutter_toast.dart';
import 'package:musify/utilities/language_utils.dart';
import 'package:musify/utilities/platform_utils.dart';
import 'package:musify/widgets/accent_picker.dart';
import 'package:musify/widgets/bottom_sheet_bar.dart';
import 'package:musify/widgets/bottom_tab_scope.dart';
import 'package:musify/widgets/confirmation_dialog.dart';
import 'package:musify/widgets/custom_bar.dart';
import 'package:musify/widgets/developer_credit_badge.dart';
import 'package:musify/widgets/glass_modal.dart';
import 'package:musify/widgets/liquid_glass.dart';
import 'package:musify/widgets/mini_player_bottom_space.dart';
import 'package:musify/widgets/section_header.dart';
import 'package:musify/widgets/settings_picker.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _scroll = ScrollController();
  BottomTabScrolls? _tabScrolls;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scrolls = BottomTabScope.maybeOf(context)?.scrolls;
    if (!identical(_tabScrolls, scrolls)) {
      _tabScrolls?.unregister(3, _scroll);
      _tabScrolls = scrolls;
      scrolls?.register(3, _scroll);
    }
  }

  @override
  void dispose() {
    _tabScrolls?.unregister(3, _scroll);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: <Widget>[
        _buildPreferencesSection(context),
        _buildToolsSection(context),
        _buildAppDetails(context),
        const MiniPlayerBottomSpace(),
      ],
    );

    return Scaffold(
      appBar: GlassAppBar(title: Text(context.l10n!.settings)),
      body: SingleChildScrollView(
        controller: _scroll,
        physics: const ClampingScrollPhysics(),
        padding: commonSingleChildScrollViewPadding,
        child: isDesktopPlatform
            ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 880),
                  child: content,
                ),
              )
            : content,
      ),
    );
  }

  Widget _buildPreferencesSection(BuildContext context) {
    return _SettingsSection(
      key: const ValueKey('settings-preferences-glass'),
      title: context.l10n!.preferences,
      icon: FluentIcons.options_24_filled,
      rows: [
        _SettingsBar(
          context.l10n!.accentColor,
          FluentIcons.color_24_regular,
          trailing: isDesktopPlatform
              ? Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                )
              : null,
          onTap: () => _showAccentColorPicker(context),
        ),
        _SettingsBar(
          context.l10n!.themeMode,
          FluentIcons.weather_sunny_28_regular,
          onTap: () => _showThemeModePicker(context),
        ),
        _SettingsBar(
          context.l10n!.language,
          FluentIcons.translate_24_regular,
          onTap: () => _showLanguagePicker(context),
        ),
        _SettingsBar(
          context.l10n!.audioQuality,
          FluentIcons.music_note_1_24_regular,
          onTap: () => _showAudioQualityPicker(context),
        ),
        if (isAndroidPlatform)
          _SettingsBar(
            context.l10n!.equalizer,
            FluentIcons.data_histogram_24_regular,
            onTap: () => context.push('/settings/equalizer'),
          ),
        if (themeMode == ThemeMode.dark)
          _SettingsBar(
            context.l10n!.pureBlackTheme,
            FluentIcons.color_background_24_regular,
            description: context.l10n!.pureBlackThemeDescription,
            trailing: Switch(
              value: usePureBlackColor.value,
              onChanged: (value) => _togglePureBlack(context, value),
            ),
          ),
        ValueListenableBuilder<LokifyAccent>(
          valueListenable: lokifyAccent,
          builder: (context, accent, _) => _SettingsBar(
            context.l10n!.dynamicColor,
            FluentIcons.toggle_left_24_regular,
            description: context.l10n!.dynamicColorDescription,
            trailing: Switch(
              key: const ValueKey('lokify-dynamic-accent'),
              value: accent.followSystem,
              onChanged: (value) => _changeAccent(context, followSystem: value),
            ),
          ),
        ),

        ValueListenableBuilder<bool>(
          valueListenable: showAudioQualityBadge,
          builder: (_, value, __) {
            return _SettingsBar(
              context.l10n!.audioQualityBadge,
              FluentIcons.badge_24_regular,
              description: context.l10n!.audioQualityBadgeDescription,
              trailing: Switch(
                value: value,
                onChanged: (value) => _toggleAudioQualityBadge(context, value),
              ),
            );
          },
        ),
        ValueListenableBuilder<bool>(
          valueListenable: syncedLyricsEnabled,
          builder: (_, value, __) {
            return _SettingsBar(
              context.l10n!.syncedLyrics,
              FluentIcons.text_quote_24_regular,
              description: context.l10n!.syncedLyricsDescription,
              trailing: Switch(
                value: value,
                onChanged: (value) => _toggleSyncedLyrics(context, value),
              ),
            );
          },
        ),
        ValueListenableBuilder<bool>(
          valueListenable: wrappedEnabled,
          builder: (_, value, __) {
            return _SettingsBar(
              context.l10n!.listeningStats,
              FluentIcons.clock_24_regular,
              description: context.l10n!.listeningStatsDescription,
              trailing: Switch(
                value: value,
                onChanged: (value) => _toggleWrapped(context, value),
              ),
            );
          },
        ),
        ValueListenableBuilder<bool>(
          valueListenable: playNextSongAutomatically,
          builder: (_, value, __) {
            return _SettingsBar(
              context.l10n!.automaticSongPicker,
              FluentIcons.music_note_2_play_20_regular,
              description: context.l10n!.automaticSongPickerDescription,
              trailing: Switch(
                value: value,
                onChanged: (value) {
                  _toggleAutoPlayNext(context, value);
                },
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildToolsSection(BuildContext context) {
    return _SettingsSection(
      key: const ValueKey('settings-tools-glass'),
      title: context.l10n!.tools,
      icon: FluentIcons.toolbox_24_filled,
      rows: [
        _SettingsBar(
          context.l10n!.clearCache,
          FluentIcons.broom_24_regular,
          onTap: () async {
            final cleared = await clearCache();
            showToast(
              context,
              cleared ? '${context.l10n!.cacheMsg}!' : context.l10n!.error,
            );
          },
        ),
        _SettingsBar(
          context.l10n!.clearSearchHistory,
          FluentIcons.history_24_regular,
          onTap: () => _showConfirmationDialog(
            context: context,
            confirmationMessage: context.l10n!.clearSearchHistoryQuestion,
            onSubmit: () {
              searchHistoryNotifier.value = [];
              unawaited(clearFridaySearchTaste());
              addOrUpdateData('user', 'searchHistory', <dynamic>[]);
              showToast(context, '${context.l10n!.searchHistoryMsg}!');
            },
          ),
        ),
        _SettingsBar(
          context.l10n!.clearRecentlyPlayed,
          FluentIcons.receipt_play_24_regular,
          onTap: () => _showConfirmationDialog(
            context: context,
            confirmationMessage: context.l10n!.clearRecentlyPlayedQuestion,
            onSubmit: () {
              userRecentlyPlayed.value = [];
              unawaited(clearFridayPlayedTaste());
              unawaited(clearListeningCompletion());
              addOrUpdateData('user', 'recentlyPlayedSongs', <dynamic>[]);
              showToast(context, '${context.l10n!.recentlyPlayedMsg}!');
            },
          ),
        ),
        _SettingsBar(
          context.l10n!.deleteDownloads,
          FluentIcons.delete_24_regular,
          onTap: () => _showConfirmationDialog(
            context: context,
            confirmationMessage: context.l10n!.deleteDownloadsQuestion,
            submitMessage: context.l10n!.delete,
            isDangerous: true,
            onSubmit: () async {
              try {
                await offlinePlaylistService.deleteAllDownloads();
                if (context.mounted) {
                  showToast(context, context.l10n!.downloadsDeleted);
                }
              } catch (e) {
                if (context.mounted) {
                  showToast(context, context.l10n!.error);
                }
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _buildAppDetails(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: Column(
          key: const ValueKey('settings-app-details'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Friday Music',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            const Text('v$appVersion', textAlign: TextAlign.center),
            const SizedBox(height: 4),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(width: 26),
                Flexible(
                  child: Text('Abdul Samad', textAlign: TextAlign.center),
                ),
                SizedBox(width: 6),
                DeveloperCreditBadge(gold: false),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAccentColorPicker(BuildContext context) async {
    final color = await showLokifyAccentPicker(
      context,
      choices: availableColors.toList(growable: false),
      selected: lokifyAccent.value.color,
      title: context.l10n!.accentColor,
      desktop: isDesktopPlatform,
    );
    if (!context.mounted || color == null) return;
    await _changeAccent(context, color: color, followSystem: false);
  }

  Future<void> _changeAccent(
    BuildContext context, {
    Color? color,
    required bool followSystem,
  }) async {
    try {
      await setLokifyAccent(color: color, followSystem: followSystem);
      if (context.mounted) {
        showToast(
          context,
          color == null
              ? context.l10n!.settingChangedMsg
              : context.l10n!.accentChangeMsg,
        );
      }
    } catch (error) {
      logger.log('Could not save appearance', error: error);
    }
  }

  Future<void> _showThemeModePicker(BuildContext context) async {
    final availableModes = [ThemeMode.system, ThemeMode.light, ThemeMode.dark];
    final modeIcons = [
      if (isDesktopPlatform)
        FluentIcons.desktop_24_regular
      else
        FluentIcons.phone_24_regular,
      FluentIcons.weather_sunny_24_regular,
      FluentIcons.weather_moon_24_regular,
    ];
    final modeNames = [
      context.l10n!.themeModeSystem,
      context.l10n!.themeModeLight,
      context.l10n!.themeModeDark,
    ];

    final mode = await showLokifySettingsPicker<ThemeMode>(
      context,
      desktop: isDesktopPlatform,
      title: context.l10n!.themeMode,
      itemCount: availableModes.length,
      itemBuilder: (pickerContext, index) {
        final option = availableModes[index];
        return BottomSheetBar(
          modeNames[index],
          () => Navigator.of(pickerContext).pop(option),
          themeMode == option,
          icon: modeIcons[index],
        );
      },
    );
    if (!context.mounted || mode == null) return;
    await addOrUpdateData<int>('settings', 'themeIndex', mode.index);
    if (context.mounted)
      await Musify.updateAppState(context, newThemeMode: mode);
  }

  Future<void> _showLanguagePicker(BuildContext context) async {
    final availableLanguages = appLanguages.toList();
    final activeLocale = Localizations.localeOf(context);

    String localeCode(Locale locale) => locale.scriptCode == null
        ? locale.languageCode
        : '${locale.languageCode}-${locale.scriptCode}';

    final locale = await showLokifySettingsPicker<Locale>(
      context,
      desktop: isDesktopPlatform,
      title: context.l10n!.language,
      itemCount: availableLanguages.length,
      itemBuilder: (pickerContext, index) {
        final language = availableLanguages[index];
        final option = getLocaleFromLanguageCode(language);
        return BottomSheetBar(
          getLanguageDisplayName(context, language),
          () => Navigator.of(pickerContext).pop(option),
          localeCode(activeLocale) == localeCode(option),
        );
      },
    );
    if (!context.mounted || locale == null) return;
    await addOrUpdateData<String>(
      'settings',
      'languageCode',
      localeCode(locale),
    );
    if (!context.mounted) return;
    await Musify.updateAppState(context, newLocale: locale);
    if (context.mounted) {
      showToast(context, context.l10n!.languageMsg);
    }
  }

  Future<void> _showAudioQualityPicker(BuildContext context) async {
    const availableQualities = ['low', 'medium', 'high'];
    final qualityNames = [
      context.l10n!.audioQualityLow,
      context.l10n!.audioQualityMedium,
      context.l10n!.audioQualityHigh,
    ];
    const qualityIcons = [
      FluentIcons.speaker_1_24_regular,
      FluentIcons.speaker_2_24_regular,
      FluentIcons.speaker_2_24_filled,
    ];

    final quality = await showLokifySettingsPicker<String>(
      context,
      desktop: isDesktopPlatform,
      title: context.l10n!.audioQuality,
      itemCount: availableQualities.length,
      itemBuilder: (pickerContext, index) {
        final option = availableQualities[index];
        return BottomSheetBar(
          qualityNames[index],
          () => Navigator.of(pickerContext).pop(option),
          audioQualitySetting.value == option,
          icon: qualityIcons[index],
        );
      },
    );
    if (!context.mounted || quality == null) return;
    await addOrUpdateData<String>('settings', 'audioQuality', quality);
    audioQualitySetting.value = quality;
    if (context.mounted) showToast(context, context.l10n!.audioQualityMsg);
  }

  void _togglePureBlack(BuildContext context, bool value) {
    addOrUpdateData<bool>('settings', 'usePureBlackColor', value);
    usePureBlackColor.value = value;
    Musify.updateAppState(context);
    showToast(context, context.l10n!.settingChangedMsg);
  }

  void _toggleAudioQualityBadge(BuildContext context, bool value) {
    addOrUpdateData<bool>('settings', 'showAudioQualityBadge', value);
    showAudioQualityBadge.value = value;
    showToast(context, context.l10n!.settingChangedMsg);
  }

  void _toggleSyncedLyrics(BuildContext context, bool value) {
    addOrUpdateData<bool>('settings', 'syncedLyricsEnabled', value);
    syncedLyricsEnabled.value = value;
    showToast(context, context.l10n!.settingChangedMsg);
  }

  Future<void> _toggleWrapped(BuildContext context, bool value) async {
    if (!value) {
      audioHandler.resetListeningStatsSession(
        countCurrentTick: true,
        flushStats: false,
      );
      await listeningStatsService.flush();
    }

    await addOrUpdateData<bool>('settings', 'wrappedEnabled', value);
    wrappedEnabled.value = value;
    listeningStatsService.reload();
    if (value) {
      audioHandler.startListeningStatsSessionIfNeeded();
    }
    if (context.mounted) {
      showToast(context, context.l10n!.settingChangedMsg);
    }
  }

  void _toggleAutoPlayNext(BuildContext context, bool value) {
    addOrUpdateData<bool>('settings', 'playNextSongAutomatically', value);
    playNextSongAutomatically.value = value;
    showToast(context, context.l10n!.settingChangedMsg);
  }

  void _showConfirmationDialog({
    required BuildContext context,
    required String confirmationMessage,
    required VoidCallback onSubmit,
    String? submitMessage,
    bool isDangerous = false,
  }) {
    showGlassDialog(
      context: context,
      builder: (BuildContext context) {
        return ConfirmationDialog(
          submitMessage: submitMessage ?? context.l10n!.clear,
          confirmationMessage: confirmationMessage,
          isDangerous: isDangerous,
          onCancel: () => Navigator.of(context).pop(),
          onSubmit: () {
            Navigator.of(context).pop();
            onSubmit();
          },
        );
      },
    );
  }
}

/// One painted glass layer per group keeps long settings lists inexpensive.
class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    super.key,
    required this.title,
    required this.icon,
    required this.rows,
  });

  final String title;
  final IconData icon;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: title, icon: icon),
        LiquidGlass(
          radius: 22,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < rows.length; index++) ...[
                if (index > 0)
                  Divider(
                    height: 1,
                    indent: 78,
                    endIndent: 14,
                    color: scheme.outlineVariant.withValues(alpha: .42),
                  ),
                rows[index],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Preserve the original ink, controls and text while letting glass show through.
class _SettingsBar extends CustomBar {
  _SettingsBar(
    super.tileName,
    super.tileIcon, {
    super.description,
    super.onTap,
    super.trailing,
  }) : super(backgroundColor: Colors.transparent);
}
