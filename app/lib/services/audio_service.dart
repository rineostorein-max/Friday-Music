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
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart'
    show JustAudioPlatform;
import 'package:musify/constants/clients.dart';
import 'package:musify/main.dart';
import 'package:musify/models/position_data.dart';
import 'package:musify/services/friday_local_taste.dart';
import 'package:musify/services/friday_valid_play.dart';
import 'package:musify/services/friday_audio_controls.dart';
import 'package:musify/services/android_equalizer_profile.dart';
import 'package:musify/services/audio_service_android_auto.dart';
import 'package:musify/services/common_services.dart';
import 'package:musify/services/data_manager.dart';
import 'package:musify/services/listening_stats_service.dart';
import 'package:musify/services/local_files_service.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/utilities/map_utils.dart';
import 'package:musify/utilities/media_duration.dart';
import 'package:musify/utilities/mediaitem.dart';
import 'package:musify/utilities/playback_history.dart';
import 'package:musify/utilities/platform_utils.dart';
import 'package:musify/utilities/queue_entry_utils.dart';
import 'package:rxdart/rxdart.dart';

Duration originalLyricsPosition(Duration position, {Duration? clipStart}) =>
    position + (clipStart ?? Duration.zero);

typedef _ActiveTrackStream = ({
  Map song,
  AudioSource source,
  String? mediaId,
  Uri url,
  int transition,
  bool canRetry,
});

typedef NextSongLoader = Future<Map<String, dynamic>?> Function(
  String ytid, {
  Map? seedSong,
  Set<String> excludedYtIds,
});

typedef PlaybackUrlLoader = Future<String?> Function(
  String songId,
  bool isLive, {
  Uri? failedUrl,
});

class MusifyAudioHandler extends BaseAudioHandler implements AndroidAutoHost {
  MusifyAudioHandler({
    NextSongLoader recommendNext = getSimilarSong,
    PlaybackUrlLoader loadPlaybackUrl = fetchSongStreamUrl,
    Future<bool> Function(Map) restoreLocalArtwork = ensureLocalFileArtwork,
    AudioPlayer? player,
    bool? useDesktopPlaybackIntents,
  }) : _recommendNext = recommendNext,
       _loadPlaybackUrl = loadPlaybackUrl,
       _restoreLocalArtwork = restoreLocalArtwork,
       _useDesktopPlaybackIntents =
           useDesktopPlaybackIntents ?? isDesktopPlatform {
    final androidEqualizer = isAndroidPlatform ? AndroidEqualizer() : null;
    _androidEqualizer = androidEqualizer;
    audioPlayer =
        player ??
        AudioPlayer(
          handleInterruptions: isMobilePlatform,
          handleAudioSessionActivation: isMobilePlatform,
          // Pass authorised source headers straight to Android's media engine.
          // A loopback web server is unnecessary when the engine supports headers.
          useProxyForRequestHeaders: !isAndroidPlatform,
          audioPipeline: androidEqualizer == null
              ? null
              : AudioPipeline(androidAudioEffects: [androidEqualizer]),
          audioLoadConfiguration: const AudioLoadConfiguration(
            androidLoadControl: AndroidLoadControl(
              maxBufferDuration: Duration(seconds: 60),
              bufferForPlaybackDuration: Duration(milliseconds: 500),
              bufferForPlaybackAfterRebufferDuration: Duration(seconds: 3),
            ),
          ),
        );

    _androidAutoBrowser = AndroidAutoBrowser(this);
    _setupEventSubscriptions();
    if (isAndroidPlatform) {
      _androidAutoBrowser.setupMediaBrowserSubscriptions();
    }
    _updatePlaybackState();

    if (isAndroidPlatform) {
      audioPlayer.setAndroidAudioAttributes(
        const AndroidAudioAttributes(
          contentType: AndroidAudioContentType.music,
          usage: AndroidAudioUsage.media,
        ),
      );
    }

    _initialize();
  }

  // Player and service collaborators.
  late final AndroidEqualizer? _androidEqualizer;
  late final AudioPlayer audioPlayer;
  late final AndroidAutoBrowser _androidAutoBrowser;
  final NextSongLoader _recommendNext;
  final PlaybackUrlLoader _loadPlaybackUrl;
  final Future<bool> Function(Map) _restoreLocalArtwork;
  final _pendingLocalArtwork = <String, Future<bool>>{};
  final bool _useDesktopPlaybackIntents;
  final _pendingNextSongs = <int, Future<Map<String, dynamic>?>>{};
  AndroidEqualizerProfile? _equalizerProfile;
  Future<AndroidEqualizerProfile>? _equalizerProbe;
  Future<void> _equalizerUpdates = Future<void>.value();
  int? _configuredEqualizerSession;
  final _volumeBoost = FridayVolumeBoost();
  Future<bool> _volumeBoostUpdates = Future<bool>.value(true);

  // Queue contents and active positions.
  final List<Map> _queueList = [];
  final List<Map> _originalQueueList = [];
  final Map<String, Map> _originalQueueEntriesById = {};
  final _history = PlaybackHistory();
  final BehaviorSubject<List<Map>> _queueMapStream =
      BehaviorSubject<List<Map>>.seeded([]);
  final QueueEntryIdManager _queueEntryIds = QueueEntryIdManager();
  int _currentQueueIndex = 0;
  int _currentLoadingIndex = -1;
  int _currentLoadingTransitionId = -1;

  // Playback transition and state-update coordination.
  bool _isUpdatingState = false;
  bool _pendingPlaybackStateUpdate = false;
  bool _pendingForcedPlaybackStateUpdate = false;
  int _songTransitionCounter = 0;
  bool _queuePlayWhenReady = true;
  Future<void>? _pendingTrackSwitchPause;
  bool _completionEventPending = false;
  bool _completionHandlerLoadStarted = false;
  String? _lastError;
  _ActiveTrackStream? _activeTrackStream;
  int? _recoveringStreamTransition;
  void Function()? onLocalFileUnavailable;
  int _consecutiveErrors = 0;

  // Timers and sleep-timer state.
  Timer? _sleepTimer;
  Timer? _debounceTimer;
  bool sleepTimerExpired = false;
  bool sleepTimerEndOfSong = false;

  // Background stream preload state.
  Timer? _upcomingPreloadTimer;
  bool _upcomingPreloadInFlight = false;
  ({FridayValidPlay play, AudioSource source, int transition})? _playedTaste;
  final Stopwatch _playedTasteClock = Stopwatch()..start();
  Timer? _playedTasteTimer;
  int _tasteSeeksInFlight = 0;

  // Playback, history, and timing limits.
  static const int _maxConsecutiveErrors = 3;
  static const int _queueLookahead = 2;
  static const Duration _errorRetryDelay = Duration(seconds: 2);
  static const Duration _songTransitionTimeout = Duration(seconds: 30);
  static const Duration _debounceInterval = Duration(milliseconds: 150);
  static const Duration _positionDataThreshold = Duration(milliseconds: 250);
  static const Duration _playbackStateHeartbeat = Duration(seconds: 1);

  // Derived player streams.
  late final Stream<PositionData> _positionDataStream =
      Rx.combineLatest3<Duration, Duration, Duration?, PositionData>(
        audioPlayer.positionStream,
        audioPlayer.bufferedPositionStream,
        audioPlayer.durationStream,
        (position, bufferedPosition, duration) =>
            PositionData(position, bufferedPosition, duration ?? Duration.zero),
      ).distinct((prev, curr) {
        return (prev.position - curr.position).abs() < _positionDataThreshold &&
            prev.duration == curr.duration &&
            (prev.bufferedPosition - curr.bufferedPosition).abs() <
                _positionDataThreshold;
      }).asBroadcastStream();

  Stream<PositionData> get positionDataStream => _positionDataStream;

  Stream<double> get volumeStream => audioPlayer.volumeStream;
  double get volume => audioPlayer.volume;

  /// Current snapshot, for listeners that subscribe while paused and would
  /// otherwise see nothing until the next position event.
  PositionData get currentPositionData => PositionData(
    audioPlayer.position,
    audioPlayer.bufferedPosition,
    audioPlayer.duration ?? Duration.zero,
  );

  late final Stream<PlaybackState> _playbackStateStream = playbackState
      .distinct((prev, curr) {
        final prevPositionBucket =
            prev.updatePosition.inMilliseconds ~/
            _positionDataThreshold.inMilliseconds;
        final currPositionBucket =
            curr.updatePosition.inMilliseconds ~/
            _positionDataThreshold.inMilliseconds;
        return prev.playing == curr.playing &&
            prev.processingState == curr.processingState &&
            prev.queueIndex == curr.queueIndex &&
            prev.speed == curr.speed &&
            prevPositionBucket == currPositionBucket;
      })
      .asBroadcastStream();

  Stream<PlaybackState> get playbackStateStream => _playbackStateStream;
  Stream<List<Map>> get queueAsMapStream => _queueMapStream.stream;
  int get currentQueueIndex => _currentQueueIndex;
  bool get _hasCurrentQueueIndex =>
      _currentQueueIndex >= 0 && _currentQueueIndex < _queueList.length;

  Map? get currentSong =>
      _hasCurrentQueueIndex ? _queueList[_currentQueueIndex] : null;

  bool get hasNext =>
      _hasCurrentQueueIndex && _currentQueueIndex < _queueList.length - 1;

  bool get shouldContinuePlayback =>
      _currentLoadingIndex >= 0 ? _queuePlayWhenReady : audioPlayer.playing;

  bool get hasPrevious =>
      _hasCurrentQueueIndex &&
      (_currentQueueIndex > 0 || _history.hasPrevious(currentSong));

  bool get _canRestartCurrentTrack =>
      _currentLoadingIndex == -1 &&
      audioPlayer.processingState != ProcessingState.idle &&
      _playerSourceMatchesCurrentSong();

  /// Previous restarts the loaded track when there is no earlier one.
  bool get canSkipToPrevious => hasPrevious || _canRestartCurrentTrack;

  bool get _canDiscoverNext {
    if (!_hasCurrentQueueIndex ||
        !playNextSongAutomatically.value ||
        offlineMode.value ||
        repeatNotifier.value != AudioServiceRepeatMode.none) {
      return false;
    }
    final current = _queueList[_currentQueueIndex];
    final id = current['ytid']?.toString() ?? '';
    return id.isNotEmpty && !isLocalSongId(id) && current['isLive'] != true;
  }

  bool get canSkipToNext =>
      _hasCurrentQueueIndex &&
      (hasNext ||
          repeatNotifier.value == AudioServiceRepeatMode.all ||
          (_canDiscoverNext && _currentLoadingIndex == -1));

  List<MediaControl> _controls(bool playing) {
    return [
      if (canSkipToPrevious)
        MediaControl.skipToPrevious
      else
        MediaControl.rewind,
      if (playing) MediaControl.pause else MediaControl.play,
      MediaControl.stop,
      if (canSkipToNext) MediaControl.skipToNext else MediaControl.fastForward,
    ];
  }

  final _processingStateMap = {
    ProcessingState.idle: AudioProcessingState.idle,
    ProcessingState.loading: AudioProcessingState.loading,
    ProcessingState.buffering: AudioProcessingState.buffering,
    ProcessingState.ready: AudioProcessingState.ready,
    ProcessingState.completed: AudioProcessingState.completed,
  };

  void _logStreamError(String message, Object error, StackTrace stackTrace) {
    logger.log(message, error: error, stackTrace: stackTrace);
  }

  void _setupEventSubscriptions() {
    audioPlayer.playbackEventStream
        .throttleTime(const Duration(milliseconds: 100))
        .listen(
          (event) {
            _updatePlaybackState();
          },
          onError: (error, stackTrace) {
            _logStreamError('Playback event stream error', error, stackTrace);
          },
        );

    // just_audio 0.10 reports errors during playback on errorStream, not
    // via playbackEventStream.onError. Source-load errors are handled separately.
    audioPlayer.errorStream.listen((error) {
      final track = _activeTrackStream;
      if (track != null) _scheduleTrackStreamRecovery(track, error);
    });

    audioPlayer.processingStateStream.distinct().listen(
      (state) {
        _handleProcessingStateChange(state);
        if (state == ProcessingState.ready)
          unawaited(_applyEqualizerSettings());
      },
      onError: (error, stackTrace) {
        _logStreamError('Processing state stream error', error, stackTrace);
      },
    );

    if (_androidEqualizer != null) {
      audioPlayer.androidAudioSessionIdStream.distinct().listen((id) {
        // A new native session needs the user's current settings even when
        // the app's AudioPlayer instance has not changed.
        _configuredEqualizerSession = null;
        if (id != null) unawaited(_applyEqualizerSettings());
        unawaited(_applyVolumeBoost());
      });
    }

    audioPlayer.durationStream.listen(
      (duration) {
        if (_currentQueueIndex >= 0 &&
            _currentQueueIndex < _queueList.length &&
            duration != null &&
            _playerSourceMatchesCurrentSong()) {
          _updateCurrentMediaItemWithDuration(
            duration,
            preserveLongerKnown: _currentPlayerSourceIsClipped(),
          );
        }
      },
      onError: (error, stackTrace) {
        _logStreamError('Duration stream error', error, stackTrace);
      },
    );

    audioPlayer.playerStateStream.distinct().listen(
      (state) {
        listeningStatsService.handlePlayerStateForListeningStats(
          state,
          currentSong: currentSong,
        );
        _recordTasteOnPlayback(state);
        _debouncedStateUpdate();
      },
      onError: (error, stackTrace) {
        _logStreamError('Player state stream error', error, stackTrace);
      },
    );

    Rx.combineLatest2(
          audioPlayer.currentIndexStream.distinct(),
          audioPlayer.sequenceStateStream.distinct(),
          (index, sequence) => {'index': index, 'sequence': sequence},
        )
        .throttleTime(const Duration(milliseconds: 100))
        .listen(
          (_) => _debouncedStateUpdate(),
          onError: (error, stackTrace) {
            _logStreamError('Current index stream error', error, stackTrace);
          },
        );
  }

  void _pausePlayedTaste() {
    _playedTasteTimer?.cancel();
    _playedTasteTimer = null;
    _playedTaste?.play.interrupt();
  }

  void _recordTasteOnPlayback(PlayerState state) {
    final occurrence = _playedTaste;
    if (occurrence == null ||
        occurrence.play.qualified ||
        _tasteSeeksInFlight > 0 ||
        !state.playing ||
        state.processingState != ProcessingState.ready ||
        occurrence.transition != _songTransitionCounter ||
        !identical(audioPlayer.audioSource, occurrence.source)) {
      _pausePlayedTaste();
      return;
    }
    if (_playedTasteTimer != null) return;
    occurrence.play.sample(audioPlayer.position, _playedTasteClock.elapsed);
    _playedTasteTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!identical(_playedTaste, occurrence) ||
          !audioPlayer.playing ||
          audioPlayer.processingState != ProcessingState.ready ||
          occurrence.transition != _songTransitionCounter ||
          !identical(audioPlayer.audioSource, occurrence.source)) {
        _pausePlayedTaste();
        return;
      }
      if (occurrence.play.sample(
        audioPlayer.position,
        _playedTasteClock.elapsed,
        speed: audioPlayer.speed,
      )) {
        _pausePlayedTaste();
        recordFridayPlayedTaste(occurrence.play.song);
      }
    });
  }

  Future<void> _seekWithoutTasteProgress(
    Duration position, {
    int? index,
  }) async {
    _tasteSeeksInFlight++;
    _pausePlayedTaste();
    try {
      await audioPlayer.seek(position, index: index);
    } finally {
      _tasteSeeksInFlight--;
      _recordTasteOnPlayback(audioPlayer.playerState);
    }
  }

  void _debouncedStateUpdate() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounceInterval, () {
      if (!_isUpdatingState) {
        _updatePlaybackState();
      }
    });
  }

  void _hydrateQueueEntryIds() {
    _queueEntryIds
      ..ensureIds(_queueList)
      ..ensureIds(_originalQueueList);
  }

  void _rebuildOriginalQueueEntryIndex() {
    _originalQueueEntriesById
      ..clear()
      ..addEntries(
        _originalQueueList.map(
          (song) => MapEntry(_queueEntryIds.ensureId(song), song),
        ),
      );
  }

  MediaItem _getMediaItemForQueue(Map song) {
    return mapToMediaItem(song).copyWith(id: _queueEntryIds.ensureId(song));
  }

  List<MediaItem> _buildQueueMediaItems() =>
      _queueList.map(_getMediaItemForQueue).toList(growable: false);

  bool _playerSourceMatchesCurrentSong() {
    if (!_hasCurrentQueueIndex) return false;

    final sourceTag = audioPlayer.sequenceState.currentSource?.tag;
    if (sourceTag is! MediaItem) return false;

    final sourceYtid = sourceTag.extras?['ytid']?.toString();
    final currentYtid = _queueList[_currentQueueIndex]['ytid']?.toString();
    if (sourceYtid != null &&
        sourceYtid.isNotEmpty &&
        currentYtid != null &&
        currentYtid.isNotEmpty) {
      return sourceYtid == currentYtid;
    }

    final currentId = _queueList[_currentQueueIndex]['id']?.toString();
    return currentId != null &&
        currentId.isNotEmpty &&
        sourceTag.id == currentId;
  }

  bool _currentPlayerSourceIsClipped() {
    // A clipped SponsorBlock child can report only its own duration. Keeping
    // the longer track metadata deliberately favors a stable full-track total
    // over briefly publishing a segment length in the system notification.
    return audioPlayer.sequenceState.currentSource is ClippingAudioSource;
  }

  bool _isCurrentMediaItemMatchingSong(
    MediaItem? currentItem,
    MediaItem currentQueueMediaItem,
    String? currentSongYtid,
  ) {
    if (currentItem == null) return false;

    if (currentItem.id == currentQueueMediaItem.id) {
      return true;
    }

    return currentSongYtid != null &&
        currentSongYtid.isNotEmpty &&
        currentItem.extras?['ytid']?.toString() == currentSongYtid;
  }

  void _updateCurrentMediaItemWithDuration(
    Duration duration, {
    bool preserveLongerKnown = false,
  }) {
    try {
      final queueIndex = _currentQueueIndex;
      if (queueIndex < 0 || queueIndex >= _queueList.length) return;

      final currentSong = _queueList[queueIndex];
      final currentMediaItem = _getMediaItemForQueue(currentSong);
      final currentSongYtid = currentSong['ytid']?.toString();
      final currentItem = mediaItem.valueOrNull;
      final isMatchingCurrentItem = _isCurrentMediaItemMatchingSong(
        currentItem,
        currentMediaItem,
        currentSongYtid,
      );

      final existingQueue = queue.valueOrNull;
      final queueItem =
          existingQueue != null && queueIndex < existingQueue.length
          ? existingQueue[queueIndex]
          : null;
      final storedDuration = readMediaDuration(currentSong['duration']);
      var stableDuration = storedDuration;
      if (isMatchingCurrentItem) {
        stableDuration = preferStableMediaDuration(
          stableDuration,
          currentItem?.duration,
          preserveLongerKnown: true,
        );
      }
      stableDuration = preferStableMediaDuration(
        stableDuration,
        queueItem?.duration,
        preserveLongerKnown: true,
      );
      stableDuration = preferStableMediaDuration(
        stableDuration,
        duration,
        preserveLongerKnown: preserveLongerKnown,
      );
      if (stableDuration == null) return;

      final durationSeconds = stableDuration.inSeconds;
      var queueMapChanged = false;
      if (!durationEquals(storedDuration, stableDuration)) {
        currentSong['duration'] = durationSeconds;
        queueMapChanged = true;
      }
      final queueEntryId = _queueEntryIds.ensureId(currentSong);
      final originalSong = _originalQueueEntriesById[queueEntryId];
      if (originalSong != null &&
          !durationEquals(
            readMediaDuration(originalSong['duration']),
            stableDuration,
          )) {
        originalSong['duration'] = durationSeconds;
      }

      var mediaItemChanged = false;
      if (currentItem != null &&
          isMatchingCurrentItem &&
          !durationEquals(currentItem.duration, stableDuration)) {
        mediaItem.add(currentItem.copyWith(duration: stableDuration));
        mediaItemChanged = true;
      } else if (!isMatchingCurrentItem) {
        mediaItem.add(currentMediaItem.copyWith(duration: stableDuration));
        mediaItemChanged = true;
      }

      listeningStatsService.updateListeningSessionDuration(
        currentSongYtid,
        stableDuration,
      );

      var publishedQueueChanged = false;
      if (existingQueue != null && queueItem != null) {
        if (!durationEquals(queueItem.duration, stableDuration)) {
          final updatedQueue = List<MediaItem>.from(existingQueue);
          updatedQueue[queueIndex] = queueItem.copyWith(
            duration: stableDuration,
          );
          queue.add(updatedQueue);
          publishedQueueChanged = true;
        }
      } else {
        final rebuiltQueue = _buildQueueMediaItems();
        if (queueIndex < rebuiltQueue.length) {
          rebuiltQueue[queueIndex] = rebuiltQueue[queueIndex].copyWith(
            duration: stableDuration,
          );
        }
        queue.add(rebuiltQueue);
        publishedQueueChanged = true;
      }

      if (queueMapChanged) {
        _queueMapStream.add(List.unmodifiable(_queueList));
      }
      if (mediaItemChanged || publishedQueueChanged) {
        _updatePlaybackState(force: true);
      }
    } catch (e, stackTrace) {
      logger.log(
        'Error updating media item with duration',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  void resetListeningStatsSession({
    bool countCurrentTick = false,
    bool flushStats = true,
  }) {
    listeningStatsService.finishListeningSession(
      countCurrentTick: countCurrentTick,
      flushStats: flushStats,
    );
  }

  void startListeningStatsSessionIfNeeded() {
    listeningStatsService.startListeningSessionIfNeeded(
      currentSong: currentSong,
      isPlaying:
          audioPlayer.playing &&
          audioPlayer.processingState == ProcessingState.ready,
    );
  }

  Future<void> _initialize() async {
    try {
      if (isMobilePlatform) {
        final session = await AudioSession.instance;
        await session.configure(const AudioSessionConfiguration.music());
      }

      // Always set loop mode to off - we handle all repeating through _handleSongCompletion
      // This ensures ProcessingState.completed is always fired for song transitions
      await audioPlayer.setLoopMode(LoopMode.off);

      // Apply stored shuffle mode to audio player
      await audioPlayer.setShuffleModeEnabled(shuffleNotifier.value);
    } catch (e, stackTrace) {
      logger.log(
        'Error initializing audio session',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  Future<AndroidEqualizerProfile?> getEqualizerParameters() async {
    if (_androidEqualizer == null) return null;
    final cached = _equalizerProfile;
    if (cached != null) return cached;
    final probe = _equalizerProbe ??= AndroidEqualizerProfile.probe(
      JustAudioPlatform.instance,
    );
    try {
      return _equalizerProfile ??= await probe.timeout(
        const Duration(seconds: 4),
      );
    } catch (e, stackTrace) {
      logger.log(
        'Failed to read Android equalizer bands',
        error: e,
        stackTrace: stackTrace,
      );
      return null;
    } finally {
      if (identical(_equalizerProbe, probe)) _equalizerProbe = null;
    }
  }

  // Serialise native mutations. When idle, edits stay in the user's settings
  // and will be applied when the music player creates its next audio session.
  Future<void> _applyEqualizerSettings({bool changed = false}) {
    final equalizer = _androidEqualizer;
    if (equalizer == null || audioPlayer.androidAudioSessionId == null) {
      return Future<void>.value();
    }
    return _equalizerUpdates = _equalizerUpdates.then((_) async {
      final session = audioPlayer.androidAudioSessionId;
      if (session == null ||
          (!changed && _configuredEqualizerSession == session))
        return;
      try {
        final params = await equalizer.parameters.timeout(
          const Duration(seconds: 2),
        );
        if (audioPlayer.androidAudioSessionId != session ||
            params.bands.isEmpty)
          return;
        final profile = AndroidEqualizerProfile(
          minDecibels: params.minDecibels,
          maxDecibels: params.maxDecibels,
          frequencies: params.bands.map((band) => band.centerFrequency),
        );
        _equalizerProfile = profile;
        final gains = profile.restoreGains(equalizerBandGains.value);
        for (var i = 0; i < gains.length; i++) {
          if (audioPlayer.androidAudioSessionId != session) return;
          await params.bands[i]
              .setGain(gains[i])
              .timeout(const Duration(seconds: 2));
        }
        if (audioPlayer.androidAudioSessionId != session) return;
        await equalizer
            .setEnabled(equalizerEnabled.value)
            .timeout(const Duration(seconds: 2));
        if (audioPlayer.androidAudioSessionId == session) {
          _configuredEqualizerSession = session;
        }
      } catch (e, stackTrace) {
        logger.log(
          'Failed to apply equalizer settings to the audio session',
          error: e,
          stackTrace: stackTrace,
        );
      }
    });
  }

  Future<void> setEqualizerEnabled(bool enabled) async {
    if (_androidEqualizer == null) return;
    equalizerEnabled.value = enabled;
    unawaited(addOrUpdateData<bool>('settings', 'equalizerEnabled', enabled));
    await _applyEqualizerSettings(changed: true);
  }

  Future<void> _saveEqualizerGains(List<double> gains) async {
    equalizerBandGains.value = gains;
    unawaited(
      addOrUpdateData<List<double>>('settings', 'equalizerBandGains', gains),
    );
    await _applyEqualizerSettings(changed: true);
  }

  Future<void> setEqualizerBandGains(List<double> gains) async {
    final profile = await getEqualizerParameters();
    if (profile == null) return;
    await _saveEqualizerGains(profile.restoreGains(gains));
  }

  Future<void> setEqualizerBandGain(int index, double gain) async {
    final profile = await getEqualizerParameters();
    if (profile == null || index < 0 || index >= profile.frequencies.length) {
      return;
    }
    final gains = profile.restoreGains(equalizerBandGains.value);
    gains[index] = gain.clamp(profile.minDecibels, profile.maxDecibels);
    await _saveEqualizerGains(gains);
  }

  Future<bool> _applyVolumeBoost() {
    if (!isAndroidPlatform) return Future<bool>.value(false);
    return _volumeBoostUpdates = _volumeBoostUpdates.then(
      (_) => _volumeBoost.apply(
        audioPlayer.androidAudioSessionId,
        volumeBoostPercent.value,
      ),
    );
  }

  Future<bool> setVolumeBoost(int percent) async {
    final value = readVolumePercent(percent);
    volumeBoostPercent.value = value;
    await addOrUpdateData<int>('settings', 'volumeBoostPercent', value);
    return _applyVolumeBoost();
  }

  Future<void> resetEqualizerBands() async {
    equalizerEnabled.value = false;
    equalizerBandGains.value = const [];
    volumeBoostPercent.value = originalVolumePercent;
    selectedEqualizerPreset.value = null;
    savedEqualizerCustomGains.value = const [];
    await Future.wait([
      addOrUpdateData<bool>('settings', 'equalizerEnabled', false),
      addOrUpdateData<List<double>>('settings', 'equalizerBandGains', const []),
      addOrUpdateData<int>(
        'settings',
        'volumeBoostPercent',
        originalVolumePercent,
      ),
      addOrUpdateData<String?>('settings', 'selectedEqualizerPreset', null),
      addOrUpdateData<List<double>>(
        'settings',
        'savedEqualizerCustomGains',
        const [],
      ),
      _applyEqualizerSettings(changed: true),
      _applyVolumeBoost(),
    ]);
  }

  bool _hasSignificantPositionChange(
    Duration currentPosition,
    Duration lastUpdatePosition,
    DateTime lastUpdateTime,
    DateTime now,
    double speed,
  ) {
    final expectedPosition =
        lastUpdatePosition + (now.difference(lastUpdateTime)) * speed;
    return (currentPosition - expectedPosition).abs() >
        const Duration(milliseconds: 500);
  }

  void _updatePlaybackState({bool force = false}) {
    if (_isUpdatingState) {
      _pendingPlaybackStateUpdate = true;
      _pendingForcedPlaybackStateUpdate |= force;
      return;
    }

    _isUpdatingState = true;

    try {
      final now = DateTime.now();
      final currentPosition = audioPlayer.position;
      final playerProcessingState = audioPlayer.processingState;
      final isPlaying =
          audioPlayer.playing &&
          playerProcessingState != ProcessingState.completed;
      final currentState = playbackState.valueOrNull;
      final newProcessingState =
          _processingStateMap[playerProcessingState] ??
          AudioProcessingState.idle;
      final bufferedPosition = audioPlayer.bufferedPosition;

      final shouldEmitProgressTick =
          currentState != null &&
          isPlaying &&
          now.difference(currentState.updateTime) >= _playbackStateHeartbeat;
      final hasBufferedPositionChange =
          currentState == null ||
          (bufferedPosition - currentState.bufferedPosition).abs() >=
              const Duration(seconds: 1);

      final shouldUpdate =
          currentState == null ||
          currentState.playing != isPlaying ||
          currentState.processingState != newProcessingState ||
          currentState.queueIndex != _currentQueueIndex ||
          currentState.speed != audioPlayer.speed ||
          shouldEmitProgressTick ||
          hasBufferedPositionChange ||
          (_hasSignificantPositionChange(
            currentPosition,
            currentState.updatePosition,
            currentState.updateTime,
            now,
            currentState.speed,
          ));

      if (force || shouldUpdate) {
        playbackState.add(
          PlaybackState(
            controls: _controls(isPlaying),
            systemActions: {
              if (canSkipToPrevious) MediaAction.skipToPrevious,
              if (canSkipToNext) MediaAction.skipToNext,
              MediaAction.seek,
              MediaAction.seekForward,
              MediaAction.seekBackward,
            },
            androidCompactActionIndices: const [0, 1, 3],
            processingState: newProcessingState,
            playing: isPlaying,
            updatePosition: currentPosition,
            bufferedPosition: bufferedPosition,
            speed: audioPlayer.speed,
            queueIndex:
                _currentQueueIndex >= 0 &&
                    _currentQueueIndex < _queueList.length
                ? _currentQueueIndex
                : null,
            updateTime: now,
          ),
        );
      }
    } catch (e, stackTrace) {
      logger.log(
        'Error updating playback state',
        error: e,
        stackTrace: stackTrace,
      );
    } finally {
      _isUpdatingState = false;
      if (_pendingPlaybackStateUpdate) {
        final forcePendingUpdate = _pendingForcedPlaybackStateUpdate;
        _pendingPlaybackStateUpdate = false;
        _pendingForcedPlaybackStateUpdate = false;
        _updatePlaybackState(force: forcePendingUpdate);
      }
    }
  }

  void _handleProcessingStateChange(ProcessingState state) {
    try {
      if (state == ProcessingState.completed) {
        // A native completion from the previous source must not repeat it or
        // advance the newly selected queue while its stream is resolving.
        if (_currentLoadingIndex >= 0 || !_playerSourceMatchesCurrentSong()) {
          return;
        }
        if (sleepTimerEndOfSong) {
          sleepTimerExpired = true;
          sleepTimerEndOfSong = false;
          stop();
          sleepTimerNotifier.value = null;
          return;
        }

        listeningStatsService.finishListeningSession(
          countCurrentTick: true,
          wasPlaying: true,
        );

        if (!sleepTimerExpired && !_completionEventPending) {
          _completionEventPending = true;
          final transition = _songTransitionCounter;

          Future.microtask(() async {
            try {
              if (!sleepTimerExpired &&
                  _completionEventPending &&
                  transition == _songTransitionCounter) {
                await _handleSongCompletion();
              }
            } finally {
              // Do not clear a newer source's pending completion event.
              if (_completionEventPending &&
                  transition == _songTransitionCounter) {
                _completionEventPending = false;
                _completionHandlerLoadStarted = false;
              }
            }
          });
        }
      } else if (state == ProcessingState.ready) {
        _completionEventPending = false;
        _completionHandlerLoadStarted = false;

        // Clear the expired flag so future song completions are not
        // blocked after a sleep timer fired in a previous session.
        // Do NOT touch sleepTimerEndOfSong here — 'ready' fires not
        // only for new songs but also on buffering recovery within the
        // same song, which would cancel an active "end of song" timer.
        sleepTimerExpired = false;
      }
    } catch (e, stackTrace) {
      logger.log(
        'Error handling processing state change',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  bool _canRetryPlayback(int index) =>
      (index >= 0 && index + 1 < _queueList.length) ||
      (repeatNotifier.value == AudioServiceRepeatMode.all &&
          _queueList.isNotEmpty) ||
      playNextSongAutomatically.value;

  void _handlePlaybackError({int? failedIndex}) {
    _consecutiveErrors++;
    logger.log(
      'Playback error occurred. Consecutive errors: $_consecutiveErrors',
      error: _lastError,
    );

    if (_consecutiveErrors >= _maxConsecutiveErrors) {
      logger.log('Max consecutive errors reached. Stopping playback.');
      unawaited(stop());
      return;
    }

    final retryIndex = failedIndex ?? _currentQueueIndex;
    if (_canRetryPlayback(retryIndex)) {
      final previousIndex = _currentQueueIndex;
      final transition = _songTransitionCounter;
      Future.delayed(_errorRetryDelay, () {
        if (_currentQueueIndex == previousIndex &&
            _songTransitionCounter == transition) {
          _skipToNextFrom(retryIndex);
        }
      });
    } else {
      _lastError = null;
    }
  }

  Future<void> _handleSongCompletion() async {
    try {
      if (_hasCurrentQueueIndex) {
        _addToHistory(_queueList[_currentQueueIndex]);
      }

      // Determine what to play next based on queue position and repeat mode
      if (repeatNotifier.value == AudioServiceRepeatMode.one) {
        // Repeat single song - play current song again
        await playAgain();
      } else {
        // For all other cases (next song, repeat all, auto-play), skipToNext handles it
        await _skipToNextFrom(_currentQueueIndex);
      }
    } catch (e, stackTrace) {
      logger.log(
        'Error handling song completion',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  /// Prefetches an unheard song, or advances to it for an explicit Next tap.
  Future<void> _backgroundAddSongsToQueue({
    bool advance = false,
    bool playWhenReady = true,
  }) async {
    if (!_canDiscoverNext || hasNext || (!advance && !audioPlayer.playing)) {
      return;
    }

    final seedSong = _getCurrentSongForRecommendations();
    final baseYtid = seedSong?['ytid']?.toString();
    if (baseYtid == null || baseYtid.isEmpty || isLocalSongId(baseYtid)) return;
    final sourceId = mediaItem.valueOrNull?.id;
    final transition = _songTransitionCounter;
    final knownYtids = <String>{
      for (final song in [..._queueList, ..._history.items])
        if (song['ytid'] != null) song['ytid'].toString(),
    };

    try {
      // Button taps and the automatic prefetch share the same request.
      final request = _pendingNextSongs.putIfAbsent(transition, () {
        return Future.sync(
          () => _recommendNext(
            baseYtid,
            seedSong: seedSong,
            excludedYtIds: knownYtids,
          ),
        ).timeout(const Duration(seconds: 10), onTimeout: () => null);
      });
      try {
        final recommended = await request;
        bool stillOnSource() =>
            _songTransitionCounter == transition &&
            _canDiscoverNext &&
            mediaItem.valueOrNull?.id == sourceId;
        if (!stillOnSource() || (!advance && !audioPlayer.playing)) return;
        if (!hasNext && recommended != null) {
          await _insertRecommendedSong(recommended);
        }
        if (advance && stillOnSource() && hasNext) {
          await _playFromQueue(
            _currentQueueIndex + 1,
            playWhenReady: playWhenReady,
          );
        }
      } finally {
        if (identical(_pendingNextSongs[transition], request)) {
          _pendingNextSongs.remove(transition);
        }
      }
    } catch (e, stackTrace) {
      logger.log(
        'Error in background song addition',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  Map? _getCurrentSongForRecommendations() {
    final currentMediaItem = mediaItem.valueOrNull;

    if (currentMediaItem == null || currentMediaItem.id.isEmpty) {
      logger.log('No current media item available');
      return null;
    }

    return mediaItemToMap(currentMediaItem);
  }

  void _addToHistory(Map song) {
    try {
      _history.archive(song);

      // Clear manually added/auto-picked flags since song has been played
      song['isManuallyAdded'] = false;
      song['isAutoPicked'] = false;
    } catch (e, stackTrace) {
      logger.log('Error adding to history', error: e, stackTrace: stackTrace);
    }
  }

  Future<void> addToQueue(Map song, {bool playNext = false}) async {
    try {
      if (song['ytid'] == null || song['ytid'].toString().isEmpty) {
        logger.log('Invalid song data for queue');
        return;
      }

      final insertIndex = playNext
          ? (_currentQueueIndex + 1).clamp(0, _queueList.length)
          : _queueList.length;

      final isFirstSong = _insertSongToQueueInternal(
        song,
        insertIndex,
        flagName: 'isManuallyAdded',
      );

      if (isFirstSong) {
        await _playFromQueue(0);
      }
    } catch (e, stackTrace) {
      logger.log('Error adding to queue', error: e, stackTrace: stackTrace);
    }
  }

  Future<void> _insertRecommendedSong(Map song) async {
    try {
      if (song['ytid'] == null || song['ytid'].toString().isEmpty) {
        logger.log('Invalid recommended song data for queue');
        return;
      }

      final insertIndex = _queueList.length;

      // Check BEFORE insertion: is the current song the last in queue?
      final isCurrentSongAtEnd =
          _queueList.isNotEmpty && _currentQueueIndex == _queueList.length - 1;

      final isFirstSong = _insertSongToQueueInternal(
        song,
        insertIndex,
        flagName: 'isAutoPicked',
      );

      final shouldPlayInsertedSong =
          playNextSongAutomatically.value &&
          !sleepTimerExpired &&
          _currentLoadingIndex == -1 &&
          audioPlayer.processingState == ProcessingState.completed &&
          isCurrentSongAtEnd;

      if (shouldPlayInsertedSong) {
        await _playFromQueue(insertIndex);
      } else if (isFirstSong) {
        await _playFromQueue(0);
      }
    } catch (e, stackTrace) {
      logger.log(
        'Error inserting recommended song',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  bool _insertSongToQueueInternal(
    Map song,
    int insertIndex, {
    required String flagName,
  }) {
    final queueSong = _queueEntryIds.createSong(song)
      ..remove('playbackOriginTitle');
    queueSong[flagName] = true;
    _queueList.insert(insertIndex, queueSong);

    final isFirstSong = _currentQueueIndex < 0;
    if (isFirstSong) {
      _currentQueueIndex = 0;
    }

    _updateQueueMediaItems();

    return !audioPlayer.playing && _queueList.length == 1;
  }

  Future<void> addPlaylistToQueue(
    List<Map> songs, {
    bool replace = false,
    int? startIndex,
    bool? shuffle,
    String? originTitle,
    bool userSelected = false,
  }) async {
    try {
      if (userSelected) {
        _completionEventPending = false;
        _completionHandlerLoadStarted = false;
      }
      final title = originTitle?.trim();
      final manuallyAddedSongs = replace ? _getUnplayedManualSongs() : <Map>[];
      final shuffleAfterReplace = shuffle ?? shuffleNotifier.value;
      if (replace) {
        // The track may not have completed before the listener chose another.
        _history.archiveLastLoaded();
        // Cancel previously scheduled recovery or autoplay immediately, even
        // if the native shuffle update needs an async round trip.
        final replacement = ++_songTransitionCounter;
        _queueList.clear();
        _originalQueueList.clear();
        _originalQueueEntriesById.clear();
        _currentQueueIndex = 0;
        _currentLoadingIndex = -1;
        _currentLoadingTransitionId = -1;
        _resetPreloadingState();
        if (shuffleNotifier.value != shuffleAfterReplace) {
          shuffleNotifier.value = shuffleAfterReplace;
          unawaited(
            Hive.box('settings').put('shuffleEnabled', shuffleAfterReplace),
          );
          await audioPlayer.setShuffleModeEnabled(shuffleAfterReplace);
          if (replacement != _songTransitionCounter) return;
        }
      }

      int? targetQueueIndex;
      Map? startSong;
      final newSongs = <Map>[];
      final appendedStartQueueIndex = !replace && startIndex != null
          ? appendedQueueIndexForSourceIndex(
              songs,
              startIndex,
              _queueList.length,
            )
          : null;

      for (var i = 0; i < songs.length; i++) {
        final song = songs[i];
        if (song['ytid'] != null && song['ytid'].toString().isNotEmpty) {
          final queueSong = _queueEntryIds.createSong(song);
          // Context belongs to the queue entry, not to the underlying song.
          queueSong.remove('playbackOriginTitle');
          if (title != null && title.isNotEmpty) {
            queueSong['playbackOriginTitle'] = title;
          }
          if (replace) {
            newSongs.add(queueSong);
            if (startIndex == i) startSong = queueSong;
          } else {
            _queueList.add(queueSong);
          }
        }
      }

      if (replace) {
        if (shuffleAfterReplace && newSongs.isNotEmpty) {
          _originalQueueList.addAll(cloneMaps(newSongs));
          _rebuildOriginalQueueEntryIndex();
          newSongs
            ..remove(startSong)
            ..shuffle();
          _queueList
            ..addAll(startSong != null ? [startSong] : <Map>[])
            ..addAll(newSongs);
          targetQueueIndex = 0;
        } else {
          _queueList.addAll(newSongs);
          if (startSong != null) {
            targetQueueIndex = _queueList.indexOf(startSong);
          }
        }
      }

      if (replace && manuallyAddedSongs.isNotEmpty) {
        // Always insert after the starting song index
        final insertIndex = (targetQueueIndex ?? 0) + 1;
        final safeInsertIndex = insertIndex > _queueList.length
            ? _queueList.length
            : insertIndex;
        _queueList.insertAll(safeInsertIndex, manuallyAddedSongs);
      }

      _hydrateQueueEntryIds();
      _updateQueueMediaItems();

      if (targetQueueIndex != null) {
        await _playFromQueue(targetQueueIndex, userSelected: userSelected);
      } else if (appendedStartQueueIndex != null) {
        await _playFromQueue(
          appendedStartQueueIndex,
          userSelected: userSelected,
        );
      } else if (replace && _queueList.isNotEmpty) {
        await _playFromQueue(0, userSelected: userSelected);
      }
    } catch (e, stackTrace) {
      logger.log(
        'Error adding playlist to queue',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> removeFromQueue(int index) async {
    try {
      if (index < 0 || index >= _queueList.length) return;

      final removedSong = _queueList[index];
      final removedQueueEntryId = _queueEntryIds.ensureId(removedSong);
      _queueList.removeAt(index);

      if (shuffleNotifier.value && _originalQueueList.isNotEmpty) {
        _originalQueueList.removeWhere(
          (s) => _queueEntryIds.ensureId(s) == removedQueueEntryId,
        );
        _rebuildOriginalQueueEntryIndex();
      }

      if (index == _currentLoadingIndex) {
        _currentLoadingIndex = -1;
        _currentLoadingTransitionId = -1;
      } else if (index < _currentLoadingIndex) {
        _currentLoadingIndex--;
      }

      if (index < _currentQueueIndex) {
        _currentQueueIndex--;
      } else if (index == _currentQueueIndex) {
        if (_queueList.isEmpty) {
          await stop();
        } else {
          if (_currentQueueIndex >= _queueList.length) {
            _currentQueueIndex = _queueList.length - 1;
          }
          await _playFromQueue(_currentQueueIndex);
        }
      }

      _hydrateQueueEntryIds();
      _updateQueueMediaItems();
    } catch (e, stackTrace) {
      logger.log('Error removing from queue', error: e, stackTrace: stackTrace);
    }
  }

  void _moveQueueEntry(int oldIndex, int newIndex) {
    final song = _queueList.removeAt(oldIndex);
    _queueList.insert(newIndex, song);
    _currentQueueIndex = indexAfterQueueReorder(
      _currentQueueIndex,
      oldIndex,
      newIndex,
    );
    _currentLoadingIndex = indexAfterQueueReorder(
      _currentLoadingIndex,
      oldIndex,
      newIndex,
    );
    _updateQueueMediaItems();
  }

  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    try {
      _queueEntryIds.ensureIds(_queueList);

      if (oldIndex < 0 ||
          oldIndex >= _queueList.length ||
          newIndex < 0 ||
          newIndex > _queueList.length - 1) {
        return;
      }

      _moveQueueEntry(oldIndex, newIndex);
    } catch (e, stackTrace) {
      logger.log('Error reordering queue', error: e, stackTrace: stackTrace);
    }
  }

  Future<void> reorderQueueById(String queueEntryId, int targetIndex) async {
    try {
      _queueEntryIds.ensureIds(_queueList);

      final oldIndex = _queueList.indexWhere(
        (s) => _queueEntryIds.ensureId(s) == queueEntryId,
      );
      if (oldIndex == -1) return;

      final newIndex = targetIndex.clamp(0, _queueList.length - 1);
      _moveQueueEntry(oldIndex, newIndex);
    } catch (e, stackTrace) {
      logger.log(
        'Error reordering queue by id',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  void clearQueue() {
    try {
      final currentSong = _hasCurrentQueueIndex
          ? cloneMap(_queueList[_currentQueueIndex])
          : null;

      _queueList.clear();
      _originalQueueList.clear();
      _originalQueueEntriesById.clear();

      if (currentSong != null) {
        _queueList.add(currentSong);
        _originalQueueList.add(cloneMap(currentSong));
        _rebuildOriginalQueueEntryIndex();
      }

      _currentQueueIndex = currentSong != null ? 0 : -1;
      _currentLoadingIndex = -1;
      _currentLoadingTransitionId = -1;
      _resetPreloadingState();
      _hydrateQueueEntryIds();
      _updateQueueMediaItems();
      _updatePlaybackState();
    } catch (e, stackTrace) {
      logger.log('Error clearing queue', error: e, stackTrace: stackTrace);
    }
  }

  void _updateQueueMediaItems() {
    try {
      _queueEntryIds.ensureIds(_queueList);

      final mediaItems = _buildQueueMediaItems();
      queue.add(mediaItems);

      _queueMapStream.add(List.unmodifiable(_queueList));

      if (_currentQueueIndex >= 0 && _currentQueueIndex < mediaItems.length) {
        final currentMediaItem = mediaItems[_currentQueueIndex];
        mediaItem.add(currentMediaItem);
      }
    } catch (e, stackTrace) {
      logger.log(
        'Error updating queue media items',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  void _emitOptimisticLoadingState({
    Map? song,
    int? queueIndex,
    bool includeMediaItem = false,
    String? mediaId,
    int? transitionId,
  }) {
    try {
      if (includeMediaItem && song != null) {
        var immediateMediaItem = mapToMediaItem(song);
        if (mediaId != null) {
          immediateMediaItem = immediateMediaItem.copyWith(id: mediaId);
        }
        if (!_isStaleTransition(transitionId) &&
            mediaItem.valueOrNull?.id != immediateMediaItem.id) {
          clearLyricsSelection();
          mediaItem.add(immediateMediaItem);
        }
      }

      playbackState.add(
        PlaybackState(
          controls: [
            MediaControl.skipToPrevious,
            MediaControl.pause,
            MediaControl.stop,
            MediaControl.skipToNext,
          ],
          systemActions: const {
            MediaAction.seek,
            MediaAction.seekForward,
            MediaAction.seekBackward,
          },
          androidCompactActionIndices: const [0, 1, 3],
          processingState: AudioProcessingState.loading,
          speed: audioPlayer.speed,
          queueIndex:
              queueIndex ?? (_hasCurrentQueueIndex ? _currentQueueIndex : null),
          updateTime: DateTime.now(),
        ),
      );
    } catch (e, stackTrace) {
      logger.log(
        'Error emitting optimistic loading state',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _playFromQueue(
    int index, {
    bool playWhenReady = true,
    bool userSelected = false,
  }) async {
    if (index < 0 || index >= _queueList.length) {
      logger.log('Invalid queue index: $index');
      return;
    }

    if (userSelected) {
      _completionEventPending = false;
      _completionHandlerLoadStarted = false;
    }

    // Coalesce requests for the same queue entry while it is loading.
    if (_currentLoadingIndex == index && !_completionEventPending) {
      return;
    }

    if (_currentLoadingIndex >= 0 &&
        _completionEventPending &&
        !_completionHandlerLoadStarted) {
      _completionHandlerLoadStarted = true;
    } else if (_currentLoadingIndex >= 0 &&
        _completionEventPending &&
        _completionHandlerLoadStarted) {
      return;
    }

    // Start new transition
    _songTransitionCounter++;
    final currentTransitionId = _songTransitionCounter;
    _currentLoadingIndex = index;
    _currentLoadingTransitionId = currentTransitionId;
    _queuePlayWhenReady = playWhenReady;

    try {
      final previousQueueIndex = _currentQueueIndex;
      final previousMediaItem = mediaItem.valueOrNull;
      _currentQueueIndex = index;

      final currentSong = _queueList[_currentQueueIndex];
      final currentMediaItem = _getMediaItemForQueue(currentSong);
      final uniqueId = currentMediaItem.id;

      clearLyricsSelection();
      // Publish the intended selection synchronously. Rapid Next taps now see
      // the updated index and no earlier microtask can replace this metadata.
      mediaItem.add(currentMediaItem);

      _emitOptimisticLoadingState(
        queueIndex: _currentQueueIndex,
        mediaId: uniqueId,
      );

      final success = await playSong(
        currentSong,
        mediaId: uniqueId,
        transitionId: currentTransitionId,
        playWhenReady: playWhenReady,
      );

      // Only process result if this is still the current transition
      if (currentTransitionId == _currentLoadingTransitionId) {
        if (success) {
          _consecutiveErrors = 0;
          // Trigger background song addition if auto-play is enabled
          if (playNextSongAutomatically.value) {
            unawaited(_backgroundAddSongsToQueue());
          }
        } else if (userSelected) {
          // Keep the requested track selected but paused on failure. A later
          // Play can retry that same track without restarting the old source.
          if (audioPlayer.playing) await audioPlayer.pause();
        } else {
          _currentQueueIndex = previousQueueIndex;
          clearLyricsSelection();
          mediaItem.add(previousMediaItem);
          _updatePlaybackState();
          _handlePlaybackError(failedIndex: index);
        }
      }
    } catch (e, stackTrace) {
      logger.log('Error playing from queue', error: e, stackTrace: stackTrace);
      if (!userSelected && !_isStaleTransition(currentTransitionId)) {
        _handlePlaybackError(failedIndex: index);
      }
    } finally {
      // Only reset if this is still the transition that started it
      if (currentTransitionId == _currentLoadingTransitionId) {
        _currentLoadingIndex = -1;
        _currentLoadingTransitionId = -1;
        _completionEventPending = false;
        _completionHandlerLoadStarted = false;
        // An automatic next recommendation now becomes available to controls.
        _updatePlaybackState(force: true);
      }
    }
  }

  void _preloadUpcomingSongs({int retries = 8}) {
    if (offlineMode.value ||
        !_hasCurrentQueueIndex ||
        _upcomingPreloadInFlight ||
        _upcomingPreloadTimer?.isActive == true) {
      return;
    }
    final transition = _songTransitionCounter;
    _upcomingPreloadTimer = Timer(const Duration(milliseconds: 650), () {
      _upcomingPreloadTimer = null;
      if (offlineMode.value || !_hasCurrentQueueIndex) return;
      if (transition != _songTransitionCounter) {
        _preloadUpcomingSongs();
        return;
      }
      if (audioPlayer.processingState != ProcessingState.ready ||
          !audioPlayer.playing ||
          audioPlayer.bufferedPosition - audioPlayer.position <
              const Duration(seconds: 3)) {
        // Don't spend bandwidth on speculative work while playback is
        // starting, paused or low on buffered audio.
        if (retries > 0) _preloadUpcomingSongs(retries: retries - 1);
        return;
      }

      for (var i = 1; i <= _queueLookahead; i++) {
        final index = _currentQueueIndex + i;
        if (index >= _queueList.length) break;
        final next = _queueList[index];
        final id = songYtid(next);
        if (id == null ||
            next['isLive'] == true ||
            isLocalSongId(id) ||
            isSongAlreadyOffline(id) ||
            hasFreshSelectedAudioStream(id)) {
          continue;
        }

        // Warm at most the nearest uncached track. The normal playback path
        // shares this lookup if Next is tapped before it has completed.
        _upcomingPreloadInFlight = true;
        unawaited(
          fetchBestAudioStream(id, forPlayback: true).whenComplete(() {
            _upcomingPreloadInFlight = false;
            if (transition != _songTransitionCounter) _preloadUpcomingSongs();
          }),
        );
        break;
      }
    });
  }

  Map? _firstPlayableSong(Iterable songs) {
    for (final song in songs.whereType<Map>()) {
      if (songYtid(song) != null) return song;
    }
    return null;
  }

  Map? _findResumableSongByYtid(String? ytid) {
    if (ytid == null || ytid.isEmpty) return null;

    final activeSong = currentSong;
    if (activeSong?['ytid']?.toString() == ytid) return activeSong;

    for (final source in [
      _queueList,
      userRecentlyPlayed.value,
      userOfflineSongs.value,
      userLikedSongsList.value,
    ]) {
      final song = findSongByYtid(source, ytid);
      if (song != null) return song;
    }

    return null;
  }

  @override
  Map? latestResumableSong() {
    final activeSong = currentSong;
    if (activeSong != null && songYtid(activeSong) != null) return activeSong;

    final activeMediaItem = mediaItem.valueOrNull;
    final activeYtid = activeMediaItem?.extras?['ytid']?.toString();
    final activeMediaSong = _findResumableSongByYtid(activeYtid);
    if (activeMediaSong != null) return activeMediaSong;
    if (activeYtid != null &&
        activeYtid.isNotEmpty &&
        activeMediaItem != null) {
      return mediaItemToMap(activeMediaItem);
    }

    return _firstPlayableSong(userRecentlyPlayed.value) ??
        _firstPlayableSong(userOfflineSongs.value) ??
        _firstPlayableSong(userLikedSongsList.value);
  }

  @override
  Map<String, dynamic>? normaliseResumableSong(Map song) {
    final ytid = songYtid(song);
    if (ytid == null) return null;

    final normalised = cloneMap(song);
    normalised['id'] = ytid;
    normalised['ytid'] = ytid;
    normalised['highResImage'] ??=
        normalised['image'] ?? normalised['lowResImage'] ?? '';
    normalised['lowResImage'] ??= normalised['highResImage'];
    normalised['isLive'] ??= false;
    return normalised;
  }

  @override
  Future<void> playResumableSong(Map song) async {
    final normalisedSong = normaliseResumableSong(song);
    if (normalisedSong == null) return;

    await playPlaylistSong(
      playlist: {
        'source': 'system-recent',
        'list': [normalisedSong],
      },
      songIndex: 0,
    );
  }

  // Android Auto / MediaBrowserService callbacks

  @override
  List<Map> get browserQueue => _queueList;

  @override
  Stream<List<MediaItem>> get browserQueueStream => queue;

  @override
  String ensureBrowserQueueEntryId(Map song) => _queueEntryIds.ensureId(song);

  @override
  void logBrowserError(
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    logger.log(message, error: error, stackTrace: stackTrace);
  }

  @override
  Future<void> resumeAudio() => play();

  @override
  Future<void> playBrowserPlaylist(List<Map> songs, {required int songIndex}) =>
      addPlaylistToQueue(songs, replace: true, startIndex: songIndex);

  @override
  void publishPreparedBrowserItem(MediaItem item) {
    mediaItem.add(item);
    queue.add([item]);
    playbackState.add(
      PlaybackState(
        controls: _controls(false),
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 3],
        processingState: AudioProcessingState.ready,
        queueIndex: 0,
        updateTime: DateTime.now(),
      ),
    );
  }

  @override
  Future<List<MediaItem>> getChildren(
    String parentMediaId, [
    Map<String, dynamic>? options,
  ]) => _androidAutoBrowser.children(parentMediaId);

  @override
  ValueStream<Map<String, dynamic>> subscribeToChildren(String parentMediaId) =>
      _androidAutoBrowser.subscribeToChildren(parentMediaId);

  @override
  Future<List<MediaItem>> search(
    String query, [
    Map<String, dynamic>? extras,
  ]) => _androidAutoBrowser.search(query);

  @override
  Future<void> playFromSearch(String query, [Map<String, dynamic>? extras]) =>
      _androidAutoBrowser.playFromSearch(query);

  @override
  Future<MediaItem?> getMediaItem(String mediaId) =>
      _androidAutoBrowser.mediaItemForId(mediaId);

  @override
  Future<void> prepareFromMediaId(
    String mediaId, [
    Map<String, dynamic>? extras,
  ]) => _androidAutoBrowser.prepareFromId(mediaId);

  @override
  Future<void> playFromMediaId(
    String mediaId, [
    Map<String, dynamic>? extras,
  ]) async {
    await _androidAutoBrowser.playFromMediaId(mediaId);
  }

  // Audio service lifecycle

  @override
  Future<void> onTaskRemoved() async {
    try {
      await stop();
      if (isMobilePlatform) {
        final session = await AudioSession.instance;
        await session.setActive(false);
      }
    } catch (e, stackTrace) {
      logger.log('Error in onTaskRemoved', error: e, stackTrace: stackTrace);
    }
    await super.onTaskRemoved();
  }

  @override
  Future<void> play() async {
    if (_currentLoadingIndex >= 0) {
      _queuePlayWhenReady = true;
      return;
    }
    _queuePlayWhenReady = true;
    try {
      // A failed tap can leave the old native source loaded, even though the
      // selected queue entry is different. Never resume the wrong song.
      if (_hasCurrentQueueIndex &&
          (_lastError != null || !_playerSourceMatchesCurrentSong())) {
        await _playFromQueue(_currentQueueIndex, userSelected: true);
        return;
      }
      if (audioPlayer.audioSource == null) {
        final recentSong = latestResumableSong();
        if (recentSong != null) {
          await playResumableSong(recentSong);
          return;
        }
      }
      // Restore metadata when resuming from an explicit mini-player dismiss.
      if (mediaItem.valueOrNull == null && _hasCurrentQueueIndex) {
        mediaItem.add(_getMediaItemForQueue(_queueList[_currentQueueIndex]));
      }
      // Do NOT await play(): its future only completes when playback pauses/
      // stops/finishes (just_audio semantics), which would defer the resume
      // below until the song ended - losing the whole session.
      _startNativePlayback(_activeTrackStream);
      if (audioPlayer.processingState == ProcessingState.ready) {
        listeningStatsService.resumeListeningSession(currentSong: currentSong);
      }
    } catch (e, stackTrace) {
      logger.log('Error in play()', error: e, stackTrace: stackTrace);
      _lastError = e.toString();
    }
  }

  @override
  Future<void> pause() async {
    // A pause for the outgoing Android source only pauses that source. A
    // pause aimed at the new, ready source can still cancel its start.
    if (_currentLoadingIndex < 0 ||
        _recoveringStreamTransition == _currentLoadingTransitionId ||
        _useDesktopPlaybackIntents ||
        (_playerSourceMatchesCurrentSong() &&
            audioPlayer.processingState == ProcessingState.ready)) {
      _queuePlayWhenReady = false;
    }
    try {
      listeningStatsService.recordListeningSessionProgress(
        wasPlaying: audioPlayer.playing,
      );
      unawaited(listeningStatsService.flush());
      await audioPlayer.pause();
    } catch (e, stackTrace) {
      logger.log('Error in pause()', error: e, stackTrace: stackTrace);
    }
  }

  Future<void> setVolume(double value) async {
    try {
      await audioPlayer.setVolume(value.clamp(0.0, 1.0));
    } catch (e, stackTrace) {
      logger.log('Error in setVolume()', error: e, stackTrace: stackTrace);
    }
  }

  @override
  Future<void> stop() async {
    _songTransitionCounter++;
    _activeTrackStream = null;
    _queuePlayWhenReady = false;
    _pausePlayedTaste();
    _playedTaste = null;
    _debounceTimer?.cancel();
    _completionEventPending = false;
    _currentLoadingIndex = -1;
    _currentLoadingTransitionId = -1;
    _lastError = null;
    _consecutiveErrors = 0;
    try {
      listeningStatsService.finishListeningSession(
        countCurrentTick: true,
        wasPlaying: audioPlayer.playing,
      );
      await audioPlayer.stop();
      _resetPreloadingState();
    } catch (e, stackTrace) {
      logger.log('Error in stop()', error: e, stackTrace: stackTrace);
    }
    await super.stop();
  }

  /// Stops transport and dismisses the item without deleting queue or history.
  Future<void> dismissMiniPlayer(String itemId) async {
    if (mediaItem.valueOrNull?.id != itemId) return;
    final stopFuture = stop();
    final transition = _songTransitionCounter;
    await stopFuture;
    if (transition != _songTransitionCounter ||
        mediaItem.valueOrNull?.id != itemId ||
        audioPlayer.playing)
      return;
    clearLyricsSelection();
    mediaItem.add(null);
  }

  /// Ignore a previous track's clock while the selected source is pending.
  bool lyricsClockMatches(String itemId) {
    final selected = mediaItem.valueOrNull;
    final tag = audioPlayer.sequenceState.currentSource?.tag;
    if (selected?.id != itemId ||
        tag is! MediaItem ||
        audioPlayer.processingState == ProcessingState.loading ||
        audioPlayer.processingState == ProcessingState.idle) {
      return false;
    }
    return tag.id == itemId;
  }

  /// Select the original song clock, not the position relative to a
  /// SponsorBlock clip. Null explicitly means a different track is loading.
  Duration? lyricsClockPosition(String itemId, {Duration? position}) {
    if (!lyricsClockMatches(itemId)) return null;
    final source = audioPlayer.sequenceState.currentSource;
    return originalLyricsPosition(
      position ?? audioPlayer.position,
      clipStart: source is ClippingAudioSource ? source.start : null,
    );
  }

  Future<void> seekLyrics(String itemId, Duration originalPosition) async {
    if (!lyricsClockMatches(itemId)) return;
    final sequence = audioPlayer.sequenceState.sequence;
    if (!sequence.any((source) => source is ClippingAudioSource)) {
      await seek(originalPosition);
      return;
    }
    for (final (index, source) in sequence.indexed) {
      if (source is! ClippingAudioSource) continue;
      final end = source.end;
      if (end != null && originalPosition >= end) continue;
      final start = source.start ?? Duration.zero;
      final relative = originalPosition < start
          ? Duration.zero
          : originalPosition - start;
      await _seekWithoutTasteProgress(relative, index: index);
      return;
    }
  }

  /// Returns unplayed manually added songs after the current queue index.
  List<Map> _getUnplayedManualSongs() {
    return _queueList
        .skip(_currentQueueIndex >= 0 ? _currentQueueIndex + 1 : 0)
        .where(
          (song) =>
              song['isManuallyAdded'] == true && song['isAutoPicked'] != true,
        )
        .toList();
  }

  void _resetPreloadingState() {
    _upcomingPreloadTimer?.cancel();
    _upcomingPreloadTimer = null;
  }

  @override
  Future<void> setSpeed(double speed) async {
    _pausePlayedTaste();
    try {
      await audioPlayer.setSpeed(speed);
    } finally {
      _recordTasteOnPlayback(audioPlayer.playerState);
    }
    _updatePlaybackState();
  }

  @override
  Future<void> seek(Duration position) async {
    try {
      listeningStatsService.recordListeningSessionProgress(
        wasPlaying: audioPlayer.playing,
      );
      await _seekWithoutTasteProgress(position);
      unawaited(listeningStatsService.flush());
    } catch (e, stackTrace) {
      logger.log('Error in seek()', error: e, stackTrace: stackTrace);
    }
  }

  @override
  Future<void> fastForward() {
    final target = audioPlayer.position + const Duration(seconds: 15);
    final trackDuration = audioPlayer.duration;
    final clamped = (trackDuration != null && target > trackDuration)
        ? trackDuration
        : target;
    return seek(clamped);
  }

  @override
  Future<void> rewind() {
    final target = audioPlayer.position - const Duration(seconds: 15);
    final clamped = target < Duration.zero ? Duration.zero : target;
    return seek(clamped);
  }

  Future<bool> _resolveOfflineAndSetPaths(Map songData) async {
    try {
      final ytid = songData['ytid']?.toString();
      if (ytid != null && ytid.isNotEmpty) {
        final offlineSong = getOfflineSongByYtid(ytid);
        if (offlineSong.isNotEmpty) {
          final audioPath = offlineSong['audioPath']?.toString();
          if (audioPath != null && audioPath.isNotEmpty) {
            final f = File(audioPath);
            if (await f.exists()) {
              songData['audioPath'] = audioPath;
              if (offlineSong['artworkPath'] != null) {
                songData['artworkPath'] = offlineSong['artworkPath'];
              }
              return true;
            }
          }
        }
      }
    } catch (e, st) {
      logger.log(
        'Error while checking offline songs',
        error: e,
        stackTrace: st,
      );
    }

    // Fallback: prefer an existing local `audioPath` on the passed song
    // object if the file exists.
    try {
      final path = songData['audioPath']?.toString();
      if (path != null && path.isNotEmpty) {
        final f = File(path);
        if (await f.exists()) return true;
      }
    } catch (_) {}

    return false;
  }

  /// Check if the given transitionId is stale (outdated by a newer request).
  bool _isStaleTransition(int? transitionId) {
    return transitionId != null && transitionId != _currentLoadingTransitionId;
  }

  Future<void>? _pauseOutgoingTrackForSwitch() {
    final pending = _pendingTrackSwitchPause;
    if (pending != null) return pending;
    if (!audioPlayer.playing) return null;

    listeningStatsService.recordListeningSessionProgress(wasPlaying: true);
    return _pendingTrackSwitchPause = audioPlayer.pause().whenComplete(() {
      _pendingTrackSwitchPause = null;
    });
  }

  Future<bool> playSong(
    Map song, {
    String? mediaId,
    int? transitionId,
    bool playWhenReady = true,
  }) async {
    final direct = transitionId == null;
    final requestId = transitionId ?? ++_songTransitionCounter;
    if (direct) {
      _currentLoadingTransitionId = requestId;
      _queuePlayWhenReady = playWhenReady;
    }
    try {
      final songData = cloneMap(song);

      if (songData['ytid'] == null || songData['ytid'].toString().isEmpty) {
        logger.log('Invalid song data: missing ytid');
        return false;
      }

      _lastError = null;
      if (_isStaleTransition(requestId)) return false;
      final pause = _pauseOutgoingTrackForSwitch();
      final local = isLocalSongId(songData['ytid']);
      final source = _resolvePlaybackSource(songData);
      // Resolve the selected stream while the native player pauses the old
      // track. A second tap also waits for any outstanding pause: Just Audio
      // can report playing=false before the native pause has completed.
      final playback = pause == null
          ? await source
          : (await Future.wait<_PlaybackSource?>([
              source,
              pause.then((_) => null),
            ])).first;

      // Abort if a newer song was requested while we were fetching the stream URL.
      // This is the primary guard against the race condition where a slow streaming
      // load overrides a song the user already switched to.
      if (_isStaleTransition(requestId)) {
        logger.log(
          'Song load superseded by newer request, aborting: ${songData['ytid']}',
        );
        return false;
      }

      if (playback == null) {
        if (local) {
          _lastError = 'Local audio file is unavailable';
          onLocalFileUnavailable?.call();
          return false;
        }
        if (!offlineMode.value) {
          // A transient source miss used to end a direct tap immediately.
          // Retry the same track only; do not resume or substitute a song.
          return await _retryPlayWithFreshUrl(
            songData,
            mediaId: mediaId,
            transitionId: requestId,
            playWhenReady: playWhenReady,
          );
        }
        _lastError = 'Failed to get song URL';
        return false;
      }

      _emitOptimisticLoadingState(
        song: songData,
        includeMediaItem: true,
        mediaId: mediaId,
        transitionId: requestId,
      );

      final audioSource = await buildAudioSource(
        songData,
        playback.songUrl,
        playback.isOffline,
        mediaId: mediaId,
      );

      // Check again after building the audio source (SponsorBlock fetch can also be slow).
      if (_isStaleTransition(requestId)) {
        logger.log(
          'Song load superseded after building audio source, aborting: ${songData['ytid']}',
        );
        return false;
      }

      if (audioSource == null) {
        logger.log('Failed to build audio source for ${songData['ytid']}');
        _lastError = 'Failed to build audio source';
        return false;
      }

      return await _setAudioSourceAndPlay(
        songData,
        audioSource,
        playback.songUrl,
        playback.isOffline,
        mediaId: mediaId,
        transitionId: requestId,
        playWhenReady: playWhenReady,
      );
    } catch (e, stackTrace) {
      if (_isStaleTransition(requestId)) return false;
      logger.log('Error playing song', error: e, stackTrace: stackTrace);
      _lastError = e.toString();
      return false;
    } finally {
      if (direct && requestId == _currentLoadingTransitionId) {
        _currentLoadingIndex = -1;
        _currentLoadingTransitionId = -1;
      }
    }
  }

  Future<void> _restoreCurrentLocalArtwork(
    String id,
    AudioSource source,
  ) async {
    final file = localFileById(id);
    if (file == null || localFileArtworkPath(file) == null) return;
    try {
      final restored = await _pendingLocalArtwork.putIfAbsent(
        id,
        () => Future<bool>.sync(() => _restoreLocalArtwork(file))
            .whenComplete(() {
              _pendingLocalArtwork.remove(id);
            }),
      );
      final current = mediaItem.valueOrNull;
      if (restored &&
          identical(source, audioPlayer.audioSource) &&
          current?.extras?['ytid'] == id) {
        mediaItem.add(
          current!.copyWith(
            extras: {...?current.extras, 'localArtworkRestored': true},
          ),
        );
      }
    } on Object {
      // Cover recovery is optional and must never fail an audible track.
    }
  }

  Future<_PlaybackSource?> _resolvePlaybackSource(Map songData) async {
    final id = songData['ytid'];
    if (id is String && isLocalSongId(id)) {
      final file = localFileById(id);
      if (file == null) return null;
      final source = localFileSourcePath(file);
      if (source == null || !await isLocalFileAvailable(source)) return null;
      songData['audioPath'] = source;
      songData['hasLocalArtwork'] = file['hasLocalArtwork'];
      return _PlaybackSource(songUrl: source, isOffline: true);
    }

    final isOffline = await _resolveOfflineAndSetPaths(songData);
    if (!isOffline && offlineMode.value) {
      logger.log(
        'Offline mode enabled and no local file found for ${songData['ytid']}',
      );
      return null;
    }

    final songUrl = await _getPlaybackUrl(songData, isOffline);

    if (songUrl == null || songUrl.isEmpty) {
      if (!isOffline) {
        logger.log('Failed to get song URL for ${songData['ytid']}');
        return null;
      }

      // If offline mode is enabled, do NOT fall back to online streams.
      // This prevents network requests while the user explicitly requested
      // offline-only operation.
      try {
        if (offlineMode.value) {
          logger.log(
            'Offline mode enabled and offline file missing for ${songData['ytid']}. Not falling back to online.',
          );
          return null;
        }
      } catch (_) {
        // If offlineMode isn't accessible, fail rather than fallback to online
        logger.log('Could not check offline mode, failing playback');
        return null;
      }

      logger.log(
        'Offline file missing for ${songData['ytid']}, switching to online',
      );

      final onlineUrl = await _loadPlaybackUrl(
        songData['ytid'],
        songData['isLive'] ?? false,
      );

      if (onlineUrl == null || onlineUrl.isEmpty) {
        logger.log('Failed to get song URL for ${songData['ytid']}');
        return null;
      }

      return _PlaybackSource(songUrl: onlineUrl, isOffline: false);
    }

    return _PlaybackSource(songUrl: songUrl, isOffline: isOffline);
  }

  Future<String?> _getPlaybackUrl(Map song, bool isOffline) async {
    if (isOffline) {
      return _getOfflineSongUrl(song);
    }

    return _loadPlaybackUrl(song['ytid'], song['isLive'] ?? false);
  }

  Future<String?> _getOfflineSongUrl(Map song) async {
    final audioPath = song['audioPath']?.toString();
    if (audioPath == null || audioPath.isEmpty) {
      logger.log('Missing audioPath for offline song: ${song['ytid']}');
      return null;
    }

    final file = File(audioPath);
    if (await file.exists()) {
      return audioPath;
    }

    logger.log('Offline audio file not found: $audioPath');

    final offlineSong = userOfflineSongs.value.firstWhere(
      (s) => s['ytid'] == song['ytid'],
      orElse: () => <String, dynamic>{},
    );

    if (offlineSong.isNotEmpty && offlineSong['audioPath'] != null) {
      final fallbackPath = offlineSong['audioPath']?.toString();
      if (fallbackPath == null || fallbackPath.isEmpty) return null;
      final fallbackFile = File(fallbackPath);
      if (await fallbackFile.exists()) {
        song['audioPath'] = fallbackPath;
        return fallbackPath;
      }
    }

    return null;
  }

  void _startNativePlayback(_ActiveTrackStream? track) {
    final transition = _songTransitionCounter;
    // Do not await play(): just_audio completes it when this playback ends.
    unawaited(
      audioPlayer.play().catchError((Object error, StackTrace stackTrace) {
        if (transition != _songTransitionCounter) return;
        _logStreamError('Error starting playback', error, stackTrace);
        if (track != null) {
          _scheduleTrackStreamRecovery(track, error);
        } else {
          _lastError = error.toString();
        }
      }),
    );
  }

  void _scheduleTrackStreamRecovery(_ActiveTrackStream track, Object error) {
    if (error is PlayerInterruptedException ||
        !_queuePlayWhenReady ||
        !identical(_activeTrackStream, track) ||
        track.transition != _songTransitionCounter ||
        !identical(audioPlayer.audioSource, track.source)) {
      return;
    }
    final position = audioPlayer.position;
    // Both play() and the native error stream may report the same failure.
    _activeTrackStream = null;
    unawaited(Future<void>(() => _recoverTrackStream(track, position, error)));
  }

  Future<void> _recoverTrackStream(
    _ActiveTrackStream track,
    Duration position,
    Object error,
  ) async {
    // Run after the original source-load transition has finished. A tap,
    // pause or Stop in the meantime wins over this automatic retry.
    if (track.transition != _songTransitionCounter ||
        !identical(audioPlayer.audioSource, track.source)) {
      return;
    }
    _lastError = error.toString();
    if (!_queuePlayWhenReady) return;

    final recovery = ++_songTransitionCounter;
    _currentLoadingTransitionId = recovery;
    _currentLoadingIndex = _hasCurrentQueueIndex ? _currentQueueIndex : 0;
    _recoveringStreamTransition = recovery;
    _completionEventPending = false;
    _completionHandlerLoadStarted = false;
    try {
      if (track.canRetry && !offlineMode.value) {
        _emitOptimisticLoadingState();
        await audioPlayer.pause();
        if (_isStaleTransition(recovery) || !_queuePlayWhenReady) return;
        final recovered = await _retryPlayWithFreshUrl(
          track.song,
          mediaId: track.mediaId,
          transitionId: recovery,
          failedUrl: track.url,
          initialPosition: track.song['isLive'] == true ? null : position,
        );
        if (_isStaleTransition(recovery)) return;
        if (recovered) {
          _lastError = null;
          return;
        }
      }
      // Reset the failed native source; another selection can use the player
      // normally and Play can retry the selected track on demand.
      await audioPlayer.stop();
    } catch (error, stackTrace) {
      if (_isStaleTransition(recovery)) return;
      _lastError = error.toString();
      _logStreamError('Error recovering the current track', error, stackTrace);
    } finally {
      if (_recoveringStreamTransition == recovery) {
        _recoveringStreamTransition = null;
      }
      if (!_isStaleTransition(recovery)) {
        _currentLoadingIndex = -1;
        _currentLoadingTransitionId = -1;
        _updatePlaybackState(force: true);
      }
    }
  }

  Future<bool> _setAudioSourceAndPlay(
    Map song,
    AudioSource audioSource,
    String songUrl,
    bool isOffline, {
    String? mediaId,
    bool allowOnlineRetry = true,
    int? transitionId,
    bool playWhenReady = true,
    Duration? initialPosition,
  }) async {
    try {
      // Final staleness check before we touch the audio player.
      // If another song was requested between the URL fetch and here, abort.
      if (_isStaleTransition(transitionId)) {
        return false;
      }

      // Snapshot the pre-swap playing state now: by the time we're committed
      // to this transition (below), audioPlayer.playing reflects the new
      // source, not whatever session we're about to finish.
      final wasPlayingBeforeSwap = audioPlayer.playing;

      _activeTrackStream = null;
      _pausePlayedTaste();
      final loadedDuration = await audioPlayer
          .setAudioSource(audioSource, initialPosition: initialPosition)
          .timeout(_songTransitionTimeout);

      // Just Audio interrupts a pending source load when a new one starts.
      // An older completion must not stop or update that newer playback.
      if (_isStaleTransition(transitionId)) return false;

      final resolvedDuration = loadedDuration ?? audioPlayer.duration;
      if (resolvedDuration != null && _playerSourceMatchesCurrentSong()) {
        _updateCurrentMediaItemWithDuration(
          resolvedDuration,
          preserveLongerKnown: _currentPlayerSourceIsClipped(),
        );
      }

      // Finish the old session and start the new one as one atomic pair, only
      // after every abort path above is cleared. Finishing before the staleness
      // re-check let a stale transition kill a newer transition's session.
      // Do this before awaiting play() so Wrapped starts counting from the
      // first moments of the new track, not after the async handoff.
      listeningStatsService
        ..finishListeningSession(
          countCurrentTick: true,
          wasPlaying: wasPlayingBeforeSwap,
        )
        ..startListeningSession(
          song,
          duration: audioPlayer.duration,
          isPlaying:
              audioPlayer.playing &&
              audioPlayer.processingState == ProcessingState.ready,
        );
      final streamUri = isOffline ? null : Uri.tryParse(songUrl);
      final track = streamUri == null
          ? null
          : (
              song: song,
              source: audioSource,
              mediaId: mediaId,
              url: streamUri,
              transition: _songTransitionCounter,
              canRetry: allowOnlineRetry,
            );
      _activeTrackStream = track;
      final previousPlay = _playedTaste?.play;
      final recoveringSameOccurrence =
          transitionId != null &&
          _recoveringStreamTransition == transitionId &&
          previousPlay != null &&
          previousPlay.song['ytid'] == song['ytid'];
      _playedTaste = (
        play: recoveringSameOccurrence ? previousPlay : FridayValidPlay(song),
        source: audioSource,
        transition: _songTransitionCounter,
      );
      final startPlayback = transitionId == null
          ? playWhenReady
          : _queuePlayWhenReady;
      if (startPlayback) _startNativePlayback(track);
      final localId = song['ytid'];
      if (localId is String && isLocalSongId(localId)) {
        unawaited(_restoreCurrentLocalArtwork(localId, audioSource));
      }
      _recordTasteOnPlayback(audioPlayer.playerState);
      _history.noteLoaded(song);
      unawaited(updateRecentlyPlayed(song['ytid'], songFallback: song));

      _updatePlaybackState();

      _preloadUpcomingSongs();

      return true;
    } catch (e, stackTrace) {
      if (_isStaleTransition(transitionId)) return false;
      logger.log(
        'Error setting audio source',
        error: e,
        stackTrace: stackTrace,
      );

      if (isLocalSongId(song['ytid'])) {
        _lastError = e.toString();
        if (!await isLocalFileAvailable(songUrl) &&
            !_isStaleTransition(transitionId)) {
          onLocalFileUnavailable?.call();
        }
        return false;
      }

      if (isOffline) {
        // If offline mode is explicitly enabled, do not attempt any online
        // fallback — respect the user's offline-only preference.
        try {
          if (offlineMode.value) {
            return false;
          }
        } catch (_) {
          // If offlineMode isn't accessible, fallthrough to attempt fallback.
        }

        return _attemptOfflineFallback(
          song,
          mediaId: mediaId,
          transitionId: transitionId,
          playWhenReady: playWhenReady,
        );
      }

      if (allowOnlineRetry) {
        if (offlineMode.value) {
          _lastError = e.toString();
          return false;
        }
        return _retryPlayWithFreshUrl(
          song,
          mediaId: mediaId,
          transitionId: transitionId,
          playWhenReady: playWhenReady,
          failedUrl: Uri.tryParse(songUrl),
        );
      }

      _lastError = e.toString();
      return false;
    }
  }

  Future<bool> _retryPlayWithFreshUrl(
    Map song, {
    String? mediaId,
    int? transitionId,
    bool playWhenReady = true,
    Uri? failedUrl,
    Duration? initialPosition,
  }) async {
    final songId = song['ytid']?.toString();
    if (songId == null || songId.isEmpty) return false;

    if (_isStaleTransition(transitionId)) return false;
    final freshUrl = await _loadPlaybackUrl(
      songId,
      song['isLive'] ?? false,
      failedUrl: failedUrl,
    );
    if (_isStaleTransition(transitionId)) return false;
    if (freshUrl == null || freshUrl.isEmpty) {
      _lastError = 'Could not load an audio stream for this track';
      return false;
    }

    _emitOptimisticLoadingState(
      song: song,
      includeMediaItem: true,
      mediaId: mediaId,
      transitionId: transitionId,
    );
    final freshSource = await buildAudioSource(
      song,
      freshUrl,
      false,
      mediaId: mediaId,
    );
    if (freshSource == null) return false;

    return _setAudioSourceAndPlay(
      song,
      freshSource,
      freshUrl,
      false,
      mediaId: mediaId,
      allowOnlineRetry: false,
      transitionId: transitionId,
      playWhenReady: playWhenReady,
      initialPosition: initialPosition,
    );
  }

  Future<bool> _attemptOfflineFallback(
    Map song, {
    String? mediaId,
    int? transitionId,
    bool playWhenReady = true,
  }) async {
    if (offlineMode.value) return false;
    return _retryPlayWithFreshUrl(
      song,
      mediaId: mediaId,
      transitionId: transitionId,
      playWhenReady: playWhenReady,
    );
  }

  /// Selects a user-tapped track while keeping an existing queue where asked.
  Future<void> playSelectedTrack(Map song, {required bool replaceQueue}) async {
    final id = song['ytid']?.toString();
    if (id == null || id.isEmpty) return;
    if (currentSong?['ytid']?.toString() == id) {
      if (_currentLoadingIndex >= 0) return;
      if (_canRestartCurrentTrack) {
        if (audioPlayer.processingState == ProcessingState.completed) {
          await playAgain();
          await play();
        } else if (!audioPlayer.playing) {
          await play();
        }
        return;
      }
    }
    if (replaceQueue || !_hasCurrentQueueIndex) {
      await addPlaylistToQueue([song], replace: true, userSelected: true);
      return;
    }

    final existingIndex = _queueList.indexWhere(
      (entry) => entry['ytid']?.toString() == id,
    );
    if (existingIndex >= 0) {
      await _playFromQueue(existingIndex, userSelected: true);
    } else {
      final nextIndex = _currentQueueIndex + 1;
      // Insert and select in one synchronous step so an older tap cannot
      // take over after a newer tap or queue change.
      _insertSongToQueueInternal(song, nextIndex, flagName: 'isManuallyAdded');
      await _playFromQueue(nextIndex, userSelected: true);
    }
  }

  Future<void> playNext(Map song) async {
    await addToQueue(song, playNext: true);
  }

  Future<void> playPlaylistSong({
    Map<dynamic, dynamic>? playlist,
    required int songIndex,
    bool? shuffle,
  }) async {
    try {
      if (playlist != null && playlist['list'] != null) {
        await addPlaylistToQueue(
          List<Map>.from(playlist['list']),
          replace: true,
          startIndex: songIndex,
          shuffle: shuffle,
          originTitle: playlist['title']?.toString(),
          userSelected: true,
        );
      }
    } catch (e, stackTrace) {
      logger.log('Error playing playlist', error: e, stackTrace: stackTrace);
    }
  }

  /// Play a radio stream directly without queue management
  Future<bool> playRadioStream({
    required String id,
    required String name,
    required String streamUrl,
    required String image,
    String? genre,
  }) async {
    try {
      // Create a song-like map for the radio stream
      final radioSong = {
        'id': id,
        'ytid': id, // Use radio ID as ytid for compatibility
        'title': name,
        'artist': genre ?? 'Radio Station',
        'album': 'Live Stream',
        'highResImage': image,
        'lowResImage': image,
        'duration': null, // Radio streams are live
        'isLive': true,
      };

      _lastError = null;
      final wasPlayingBeforeSwap = audioPlayer.playing;
      if (audioPlayer.playing) {
        listeningStatsService.recordListeningSessionProgress(
          wasPlaying: audioPlayer.playing,
        );
        await audioPlayer.pause();
      }

      // Update media item and queue for mini player visibility
      final mediaItem = mapToMediaItem(radioSong);
      this.mediaItem.add(mediaItem);
      queue.add([mediaItem]);

      // Build audio source from stream URL
      final audioSource = await buildAudioSource(
        radioSong,
        streamUrl,
        false, // Radio streams are always online
      );

      if (audioSource == null) {
        logger.log('Failed to build audio source for radio stream: $id');
        _lastError = 'Failed to load radio stream';
        return false;
      }

      // Radio has its own URL and must not use song stream recovery.
      _activeTrackStream = null;
      _pausePlayedTaste();
      _playedTaste = null;
      // Play the radio stream
      await audioPlayer
          .setAudioSource(audioSource)
          .timeout(_songTransitionTimeout);

      listeningStatsService.finishListeningSession(
        countCurrentTick: true,
        wasPlaying: wasPlayingBeforeSwap,
      );

      await audioPlayer.play().catchError((Object e, StackTrace stackTrace) {
        logger.log(
          'Error starting radio playback',
          error: e,
          stackTrace: stackTrace,
        );
        _lastError = e.toString();
      });

      _updatePlaybackState();
      return true;
    } catch (e, stackTrace) {
      logger.log(
        'Error playing radio stream',
        error: e,
        stackTrace: stackTrace,
      );
      _lastError = e.toString();
      return false;
    }
  }

  Future<AudioSource?> buildAudioSource(
    Map song,
    String songUrl,
    bool isOffline, {
    String? mediaId,
  }) async {
    try {
      final item = mapToMediaItem(song);
      final tag = mediaId == null ? item : item.copyWith(id: mediaId);

      if (isOffline) {
        return isLocalContentUri(songUrl)
            ? AudioSource.uri(Uri.parse(songUrl), tag: tag)
            : AudioSource.file(songUrl, tag: tag);
      }

      final uri = Uri.parse(songUrl);
      final needsClientHeaders =
          song['isLive'] != true &&
          (uri.host == 'googlevideo.com' ||
              uri.host.endsWith('.googlevideo.com'));
      return AudioSource.uri(
        uri,
        headers: needsClientHeaders ? streamPlaybackHeaders(uri) : null,
        tag: tag,
      );
    } catch (e, stackTrace) {
      logger.log(
        'Error building audio source',
        error: e,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<void> skipToSong(int newIndex) async {
    try {
      if (newIndex < 0 || newIndex >= _queueList.length) {
        logger.log('Invalid song index: $newIndex');
        return;
      }
      await _playFromQueue(newIndex);
    } catch (e, stackTrace) {
      logger.log('Error skipping to song', error: e, stackTrace: stackTrace);
    }
  }

  @override
  Future<void> skipToQueueItem(int index) => skipToSong(index);

  @override
  Future<void> skipToNext({bool playWhenReady = true}) async {
    // A deliberate Next tap supersedes pending automatic advancement.
    _completionEventPending = false;
    _completionHandlerLoadStarted = false;
    await _skipToNextFrom(
      _currentQueueIndex,
      playWhenReady: playWhenReady,
      advanceAfterFetch: true,
    );
  }

  Future<void> _skipToNextFrom(
    int index, {
    bool playWhenReady = true,
    bool advanceAfterFetch = false,
  }) async {
    try {
      if (index < _queueList.length - 1) {
        await _playFromQueue(index + 1, playWhenReady: playWhenReady);
      } else if (repeatNotifier.value == AudioServiceRepeatMode.all &&
          _queueList.isNotEmpty) {
        await _playFromQueue(0, playWhenReady: playWhenReady);
      } else if (_canDiscoverNext && _currentLoadingIndex == -1) {
        await _backgroundAddSongsToQueue(
          advance: advanceAfterFetch,
          playWhenReady: playWhenReady,
        );
      } else {
        // Ignore an extra Next beyond the queue while the final track loads.
        if (_currentLoadingIndex == -1 &&
            audioPlayer.processingState != ProcessingState.completed) {
          await stop();
        }
      }
    } catch (e, stackTrace) {
      logger.log(
        'Error skipping to next song',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  Future<void> skipToPrevious({bool playWhenReady = true}) async {
    _completionEventPending = false;
    _completionHandlerLoadStarted = false;
    try {
      if (_currentQueueIndex > 0) {
        await _playFromQueue(
          _currentQueueIndex - 1,
          playWhenReady: playWhenReady,
        );
      } else if (_hasCurrentQueueIndex) {
        final lastSong = _history.takePrevious(currentSong);
        if (lastSong == null) {
          if (_canRestartCurrentTrack) {
            await playAgain();
            if (playWhenReady && !audioPlayer.playing) await play();
          }
          return;
        }
        _queueList.insert(0, _queueEntryIds.createSong(lastSong));
        // The song playing before this tap moved to position 1; preserve it
        // for Next (and as rollback if loading the older track fails).
        _currentQueueIndex = 1;
        _currentLoadingIndex = -1;
        _currentLoadingTransitionId = -1;
        _updateQueueMediaItems();
        await _playFromQueue(0, playWhenReady: playWhenReady);
      }
    } catch (e, stackTrace) {
      logger.log(
        'Error skipping to previous song',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> playAgain() async {
    try {
      listeningStatsService.finishListeningSession(
        countCurrentTick: true,
        wasPlaying: audioPlayer.playing,
      );
      _pausePlayedTaste();
      final oldOccurrence = _playedTaste;
      _playedTaste = null;
      await _seekWithoutTasteProgress(Duration.zero);
      final song = currentSong;
      if (song != null) {
        if (oldOccurrence != null &&
            oldOccurrence.transition == _songTransitionCounter &&
            identical(oldOccurrence.source, audioPlayer.audioSource)) {
          _playedTaste = (
            play: FridayValidPlay(song),
            source: oldOccurrence.source,
            transition: _songTransitionCounter,
          );
          _recordTasteOnPlayback(audioPlayer.playerState);
        }
        listeningStatsService.startListeningSession(
          song,
          duration: audioPlayer.duration,
          isPlaying:
              audioPlayer.playing &&
              audioPlayer.processingState == ProcessingState.ready,
        );
        unawaited(updateRecentlyPlayed(song['ytid'], songFallback: song));
      }
    } catch (e, stackTrace) {
      logger.log('Error playing again', error: e, stackTrace: stackTrace);
    }
  }

  void _enableShuffle(
    List<Map> unplayedManualSongs,
    Set<String> manualSongIds,
  ) {
    _originalQueueList
      ..clear()
      ..addAll(cloneMaps(_queueList));
    _rebuildOriginalQueueEntryIndex();

    _shuffleQueueList(unplayedManualSongs, manualSongIds);
  }

  /// Shuffles the whole queue, keeping the current song first and any
  /// unplayed manually added songs right after it.
  void _shuffleQueueList(
    List<Map> unplayedManualSongs,
    Set<String> manualSongIds,
  ) {
    final currentSong = _queueList[_currentQueueIndex];
    final shuffledQueue = shuffleQueueOrder(
      songs: _queueList,
      currentSong: currentSong,
      unplayedManualSongs: unplayedManualSongs,
      manualSongIds: manualSongIds,
      queueEntryIds: _queueEntryIds,
    );
    _queueList
      ..clear()
      ..addAll(shuffledQueue.songs);
    _currentQueueIndex = shuffledQueue.currentIndex;
    _updateQueueMediaItems();
  }

  void _disableShuffle(
    List<Map> unplayedManualSongs,
    Set<String> manualSongIds,
  ) {
    if (_originalQueueList.isEmpty ||
        _currentQueueIndex < 0 ||
        _currentQueueIndex >= _queueList.length)
      return;

    final currentSong = _queueList[_currentQueueIndex];
    final restoredQueue = restoreQueueOrder(
      originalSongs: _originalQueueList,
      currentSong: currentSong,
      unplayedManualSongs: unplayedManualSongs,
      manualSongIds: manualSongIds,
      queueEntryIds: _queueEntryIds,
    );
    _queueList
      ..clear()
      ..addAll(restoredQueue.songs);
    _currentQueueIndex = restoredQueue.currentIndex;

    _originalQueueList.clear();
    _originalQueueEntriesById.clear();
    _updateQueueMediaItems();
  }

  /// Reshuffles the queue on every call. Leaves the saved original order
  /// untouched so turning shuffle mode off still restores it.
  Future<void> shuffleQueue() async {
    try {
      if (_queueList.length < 2 ||
          _currentQueueIndex < 0 ||
          _currentQueueIndex >= _queueList.length) {
        return;
      }

      _hydrateQueueEntryIds();
      final unplayedManualSongs = _getUnplayedManualSongs();
      final manualSongIds = unplayedManualSongs
          .map(_queueEntryIds.ensureId)
          .toSet();
      _shuffleQueueList(unplayedManualSongs, manualSongIds);

      _preloadUpcomingSongs();
      _updatePlaybackState(force: true);
    } catch (e, stackTrace) {
      logger.log('Error shuffling queue', error: e, stackTrace: stackTrace);
    }
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    try {
      final shuffleEnabled = shuffleMode != AudioServiceShuffleMode.none;
      final wasShuffled = shuffleNotifier.value;

      shuffleNotifier.value = shuffleEnabled;
      unawaited(Hive.box('settings').put('shuffleEnabled', shuffleEnabled));
      await audioPlayer.setShuffleModeEnabled(shuffleEnabled);

      if (_queueList.isEmpty) return;

      // Can't shuffle if current queue index is invalid
      if (!_hasCurrentQueueIndex) return;

      if (shuffleEnabled != wasShuffled) {
        _hydrateQueueEntryIds();
        final (unplayedManualSongs, manualSongIds) = _getManualSongData();

        if (shuffleEnabled) {
          _enableShuffle(unplayedManualSongs, manualSongIds);
        } else {
          _disableShuffle(unplayedManualSongs, manualSongIds);
        }
      }
    } catch (e, stackTrace) {
      logger.log(
        'Error setting shuffle mode',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  (List<Map>, Set<String>) _getManualSongData() {
    final unplayedManualSongs = _getUnplayedManualSongs();
    final manualSongIds = unplayedManualSongs
        .map(_queueEntryIds.ensureId)
        .toSet();
    return (unplayedManualSongs, manualSongIds);
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    try {
      repeatNotifier.value = repeatMode;
      unawaited(Hive.box('settings').put('repeatMode', repeatMode.index));

      // Always set loop mode to off - we handle all repeating through _handleSongCompletion
      // This ensures ProcessingState.completed is always fired for proper song transitions
      await audioPlayer.setLoopMode(LoopMode.off);
    } catch (e, stackTrace) {
      logger.log('Error setting repeat mode', error: e, stackTrace: stackTrace);
    }
  }

  Future<void> setSleepTimer(Duration duration) async {
    try {
      _sleepTimer?.cancel();
      sleepTimerExpired = false;
      sleepTimerNotifier.value = duration;

      _sleepTimer = Timer(duration, () async {
        sleepTimerExpired = true;
        await stop();
        sleepTimerNotifier.value = null;
      });
    } catch (e, stackTrace) {
      logger.log('Error setting sleep timer', error: e, stackTrace: stackTrace);
    }
  }

  void cancelSleepTimer() {
    try {
      _sleepTimer?.cancel();
      _sleepTimer = null;
      sleepTimerExpired = false;
      sleepTimerEndOfSong = false;
      sleepTimerNotifier.value = Duration.zero;
    } catch (e, stackTrace) {
      logger.log(
        'Error canceling sleep timer',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> setSleepTimerEndOfSong() async {
    try {
      _sleepTimer?.cancel();
      sleepTimerExpired = false;
      sleepTimerEndOfSong = true;
      sleepTimerNotifier.value = const Duration(milliseconds: -1);
    } catch (e, stackTrace) {
      logger.log(
        'Error setting sleep timer end of song',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  Future<void> customAction(String name, [Map<String, dynamic>? extras]) async {
    try {
      switch (name) {
        case 'clearQueue':
          clearQueue();
          break;
        case 'addToQueue':
          if (extras?['song'] != null) {
            await addToQueue(
              extras!['song'] as Map,
              playNext: extras['playNext'] ?? false,
            );
          }
          break;
        case 'removeFromQueue':
          if (extras?['index'] != null) {
            await removeFromQueue(extras!['index'] as int);
          }
          break;
        case 'reorderQueue':
          if (extras?['oldIndex'] != null && extras?['newIndex'] != null) {
            await reorderQueue(
              extras!['oldIndex'] as int,
              extras['newIndex'] as int,
            );
          }
          break;
        default:
          await super.customAction(name, extras);
      }
    } catch (e, stackTrace) {
      logger.log(
        'Error in customAction: $name',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }
}

class _PlaybackSource {
  const _PlaybackSource({required this.songUrl, required this.isOffline});

  final String songUrl;
  final bool isOffline;
}
