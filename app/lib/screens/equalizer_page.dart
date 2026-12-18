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

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/constants/app_constants.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/main.dart';
import 'package:musify/services/android_equalizer_profile.dart';
import 'package:musify/services/data_manager.dart';
import 'package:musify/services/friday_audio_controls.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/widgets/liquid_glass.dart';
import 'package:musify/widgets/mini_player_bottom_space.dart';

/// Band centers come from Android and can vary across audio hardware.
String equalizerBandLabel(double hz) {
  final frequency = switch (hz) {
    >= 10000 => '${(hz / 1000).toStringAsFixed(0)} kHz',
    >= 1000 => '${(hz / 1000).toStringAsFixed(1)} kHz',
    _ => '${hz.round()} Hz',
  };
  final description = switch (hz) {
    < 120 => 'Sub-Bass / Deep Bass',
    < 420 => 'Bass / Warmth',
    < 1800 => 'Midrange / Vocals',
    < 7000 => 'Presence / Clarity',
    _ => 'Treble / Brilliance',
  };
  return '$frequency ($description)';
}

class EqualizerPage extends StatefulWidget {
  const EqualizerPage({super.key});

  @override
  State<EqualizerPage> createState() => _EqualizerPageState();
}

class _EqualizerPageState extends State<EqualizerPage> {
  AndroidEqualizerProfile? _params;
  List<double> _gains = [];
  bool _enabled = equalizerEnabled.value;
  bool _isLoading = true;
  String? _activePreset = selectedEqualizerPreset.value;
  int _boostPercent = volumeBoostPercent.value;

  // Preset IDs
  static final List<String> _presetIds = [
    'balanced',
    'bassBoost',
    'trebleBoost',
    'vocal',
    'rock',
    'pop',
    'electronic',
    ...fridayTonalPresets.keys,
    'custom',
  ];

  // Get localized name for a preset
  String _getPresetLocalizedName(BuildContext context, String presetId) {
    switch (presetId) {
      case 'balanced':
        return context.l10n!.equalizerPresetBalanced;
      case 'bassBoost':
        return context.l10n!.equalizerPresetBassBoost;
      case 'trebleBoost':
        return context.l10n!.equalizerPresetTrebleBoost;
      case 'vocal':
        return context.l10n!.equalizerPresetVocal;
      case 'rock':
        return context.l10n!.equalizerPresetRock;
      case 'pop':
        return context.l10n!.equalizerPresetPop;
      case 'electronic':
        return context.l10n!.equalizerPresetElectronic;
      case 'custom':
        return 'Custom';
      default:
        return fridayTonalPresets[presetId] ?? presetId;
    }
  }

  // Get preset gains for the current number of bands
  List<double> _getPresetGains(String preset) {
    final bandCount = _params?.frequencies.length ?? 0;
    if (bandCount == 0) return [];
    if (preset == 'custom') return savedEqualizerCustomGains.value;
    if (fridayTonalPresets.containsKey(preset)) {
      return _params!.frequencies
          .map((hz) => fridayPresetGain(preset, hz))
          .toList();
    }

    // Normalize band index to 0-1 range for frequency distribution
    final normalizedGains = List<double>.generate(bandCount, (i) {
      final position = bandCount > 1 ? i / (bandCount - 1) : 0.0;

      switch (preset) {
        case 'balanced':
          // Neutral, flat response
          return 0.0;

        case 'bassBoost':
          // Strong bass, reduced highs
          if (position < 0.33) return 8.0;
          if (position < 0.66) return 3.0;
          return -2.0;

        case 'trebleBoost':
          // Strong treble, reduced lows
          if (position < 0.33) return -2.0;
          if (position < 0.66) return 2.0;
          return 8.0;

        case 'vocal':
          // Mid-range boost for clear vocals
          if (position < 0.2) return 2.0;
          if (position < 0.5) return 6.0;
          if (position < 0.8) return 4.0;
          return 1.0;

        case 'rock':
          // Powerful bass + presence peak
          if (position < 0.25) return 7.0;
          if (position < 0.5) return 2.0;
          if (position < 0.75) return 4.0;
          return 6.0;

        case 'pop':
          // Balanced with slight mid boost
          if (position < 0.3) return 3.0;
          if (position < 0.6) return 4.0;
          return 2.0;

        case 'electronic':
          // Punchy bass + presence peak
          if (position < 0.2) return 9.0;
          if (position < 0.5) return -1.0;
          if (position < 0.8) return 3.0;
          return 7.0;

        default:
          return 0.0;
      }
    });

    return normalizedGains;
  }

  Future<void> _applyPreset(String preset) async {
    final presetGains = _getPresetGains(preset);
    final params = _params;
    if (params == null) return;
    await audioHandler.setEqualizerBandGains(presetGains);
    if (!equalizerEnabled.value) {
      await audioHandler.setEqualizerEnabled(true);
    }
    await _rememberPreset(preset);
    if (!mounted) return;
    setState(() {
      _gains = params.restoreGains(equalizerBandGains.value);
      _enabled = equalizerEnabled.value;
      _activePreset = preset;
    });
  }

  Future<void> _rememberPreset(String? preset) async {
    selectedEqualizerPreset.value = preset;
    await addOrUpdateData<String?>(
      'settings',
      'selectedEqualizerPreset',
      preset,
    );
  }

  Future<void> _saveCustom() async {
    final saved = List<double>.of(_gains);
    savedEqualizerCustomGains.value = saved;
    await addOrUpdateData<List<double>>(
      'settings',
      'savedEqualizerCustomGains',
      saved,
    );
    await _applyPreset('custom');
  }

  Future<void> _setVolumeBoost(double percent) async {
    final supported = await audioHandler.setVolumeBoost(percent.round());
    if (!mounted || supported) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Volume Boost is unavailable for this audio output.'),
      ),
    );
  }

  Widget _volumeBoostCard() => LiquidGlass(
    radius: 22,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Volume Boost', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            '$_boostPercent% • 100% is original volume. Turn up gradually.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Slider.adaptive(
            value: _boostPercent.toDouble(),
            min: originalVolumePercent.toDouble(),
            max: maxVolumeBoostPercent.toDouble(),
            divisions: 10,
            label: '$_boostPercent%',
            onChanged: (value) => setState(() => _boostPercent = value.round()),
            onChangeEnd: _setVolumeBoost,
          ),
        ],
      ),
    ),
  );

  @override
  void initState() {
    super.initState();
    _loadEqualizer();
  }

  Future<void> _loadEqualizer() async {
    try {
      final params = await audioHandler.getEqualizerParameters();
      if (!mounted) return;

      if (params != null) {
        setState(() {
          _params = params;
          _gains = params.restoreGains(equalizerBandGains.value);
          _enabled = equalizerEnabled.value;
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e, stackTrace) {
      logger.log(
        'Failed to load equalizer page',
        error: e,
        stackTrace: stackTrace,
      );
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: GlassAppBar(
        title: Text(context.l10n!.equalizer),
        actions: [
          IconButton(
            icon: const Icon(FluentIcons.arrow_clockwise_24_filled),
            tooltip: 'Reset audio settings',
            onPressed: _isLoading
                ? null
                : () async {
                    await audioHandler.resetEqualizerBands();
                    if (!mounted) return;
                    setState(() {
                      _gains =
                          _params?.restoreGains(equalizerBandGains.value) ?? [];
                      _activePreset = null;
                      _enabled = false;
                      _boostPercent = originalVolumePercent;
                    });
                  },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _params == null
          ? ListView(
              padding: commonSingleChildScrollViewPadding,
              children: [
                _volumeBoostCard(),
                const SizedBox(height: 24),
                Text(
                  context.l10n!.equalizerInitFailed,
                  style: Theme.of(context).textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
                const MiniPlayerBottomSpace(),
              ],
            )
          : ListView(
              padding: commonSingleChildScrollViewPadding,
              children: [
                _volumeBoostCard(),
                const SizedBox(height: 16),
                // Enable/Disable Section
                LiquidGlass(
                  radius: 22,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.l10n!.equalizerEnable,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(color: colorScheme.onSurface),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _enabled
                                    ? context.l10n!.equalizerEnabledHint
                                    : context.l10n!.equalizerDisabledHint,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: _enabled,
                          onChanged: (value) async {
                            await audioHandler.setEqualizerEnabled(value);
                            if (!mounted) return;
                            setState(() => _enabled = value);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Presets Section
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n!.equalizerPresets,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _presetIds.map((presetId) {
                          final isActive = _activePreset == presetId;
                          return FilledButton(
                            onPressed:
                                presetId == 'custom' &&
                                    savedEqualizerCustomGains.value.isEmpty
                                ? null
                                : () => _applyPreset(presetId),
                            style: FilledButton.styleFrom(
                              backgroundColor: isActive
                                  ? colorScheme.primary
                                  : colorScheme.surfaceContainerHighest,
                              foregroundColor: isActive
                                  ? colorScheme.onPrimary
                                  : colorScheme.onSurface,
                              elevation: isActive ? 2 : 0,
                            ),
                            child: Text(
                              _getPresetLocalizedName(context, presetId),
                            ),
                          );
                        }).toList(),
                      ),
                      if (_activePreset == 'nightListening')
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'Softens bass and treble for quieter listening.',
                          ),
                        ),
                      TextButton(
                        onPressed: _saveCustom,
                        child: const Text('Save Custom Preset'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),

                // Bands Section
                LiquidGlass(
                  radius: 22,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            context.l10n!.equalizerBands,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Column(
                          children: List.generate(_params!.frequencies.length, (
                            index,
                          ) {
                            final frequency = _params!.frequencies[index];
                            final gain = _gains[index];
                            final min = _params!.minDecibels;
                            final max = _params!.maxDecibels;
                            final isLast =
                                index == _params!.frequencies.length - 1;

                            return Padding(
                              padding: EdgeInsets.only(
                                bottom: isLast ? 16 : 12,
                              ),
                              child: Card.filled(
                                color: colorScheme.surface.withValues(
                                  alpha: .54,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              equalizerBandLabel(frequency),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color:
                                                  colorScheme.primaryContainer,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              '${gain.toStringAsFixed(1)} dB',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    color: colorScheme
                                                        .onPrimaryContainer,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Slider.adaptive(
                                        value: gain.clamp(min, max),
                                        min: min,
                                        max: max,
                                        divisions: ((max - min) * 2)
                                            .round()
                                            .clamp(1, 400),
                                        label: '${gain.toStringAsFixed(1)} dB',
                                        onChanged: (value) {
                                          setState(() {
                                            _gains[index] = value;
                                            _activePreset = null;
                                          });
                                        },
                                        onChangeEnd: (value) async {
                                          await audioHandler
                                              .setEqualizerBandGain(
                                                index,
                                                value,
                                              );
                                          await _rememberPreset(null);
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const MiniPlayerBottomSpace(),
              ],
            ),
    );
  }
}
