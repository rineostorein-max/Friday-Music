import 'dart:async';

import 'package:youtube_explode_dart/youtube_explode_dart.dart';

/// Existing clients tried in order unless a playback failure favors the
/// alternate. No retry changes the video ID or uses a different recording.
const fallbackClients = [YoutubeApiClient.visionOs, YoutubeApiClient.android];

// URLs, not song IDs, have client-specific headers. An artwork load,
// prefetch, or fresh request for the same song must not overwrite them.
const _maxRememberedUrls = 512;
final _streamClients = <Uri, YoutubeApiClient>{};

List<YoutubeApiClient> playbackClientOrder(Uri? failedUrl) {
  final failedClient = _streamClients[failedUrl];
  return [
    ...fallbackClients.where((client) => client != failedClient),
    if (failedClient != null) failedClient,
  ];
}

List<AudioOnlyStreamInfo> playbackAudioCandidates(
  StreamManifest manifest,
  Uri? failedUrl,
  YoutubeApiClient client,
) {
  final eligible = manifest.audioOnly
      .where((stream) => stream.url != failedUrl)
      .toList();
  if (failedUrl == null) return eligible;
  final failedFormat = failedUrl.queryParameters['itag'];
  if (failedFormat == null || _streamClients[failedUrl] != client) {
    return eligible;
  }
  // Prefer another format on this client, but allow a fresh URL for the
  // original format if there is no alternative.
  final alternates = eligible
      .where((stream) => stream.tag.toString() != failedFormat)
      .toList();
  return alternates.isEmpty ? eligible : alternates;
}

Future<StreamManifest> getManifestWithFallback(
  YoutubeExplode yt,
  String songId, {
  required Duration timeout,
  Uri? failedUrl,
  Duration? hedgeDelay,
  AudioOnlyStreamInfo? Function(List<AudioOnlyStreamInfo>)? preferAudio,
}) => resolvePlaybackManifest(
  songId,
  failedUrl: failedUrl,
  hedgeDelay: hedgeDelay,
  load: (client) => yt.videos.streams
      .getManifest(
        songId,
        ytClients: [client],
        audioOnly: true,
        preferAudio: preferAudio == null
            ? null
            : (streams) => preferAudio(
                playbackAudioCandidates(
                  StreamManifest(streams),
                  failedUrl,
                  client,
                ),
              ),
      )
      .timeout(timeout),
);

/// Resolve only audio candidates, rejecting a URL that just failed to load.
Future<StreamManifest> resolvePlaybackManifest(
  String songId, {
  required Future<StreamManifest> Function(YoutubeApiClient) load,
  Uri? failedUrl,
  Duration? hedgeDelay,
}) async {
  final clients = playbackClientOrder(failedUrl);

  Future<(YoutubeApiClient, StreamManifest, List<AudioOnlyStreamInfo>)> attempt(
    YoutubeApiClient client,
  ) async {
    final manifest = await load(client);
    final audio = playbackAudioCandidates(manifest, failedUrl, client);
    if (audio.isEmpty) {
      throw VideoUnavailableException('No usable audio streams for "$songId"');
    }
    return (client, manifest, audio);
  }

  // Most taps use one request. If the normal resolver stalls, let the
  // existing fallback run in parallel instead of waiting its full timeout.
  final (client, manifest, audio) = await _firstPlaybackResult([
    for (final client in clients) () => attempt(client),
  ], hedgeDelay);
  for (final stream in audio) {
    _streamClients
      ..remove(stream.url)
      ..[stream.url] = client;
  }
  while (_streamClients.length > _maxRememberedUrls) {
    _streamClients.remove(_streamClients.keys.first);
  }
  return failedUrl == null ? manifest : StreamManifest(audio);
}

Future<T> _firstPlaybackResult<T>(
  List<Future<T> Function()> attempts,
  Duration? delay,
) async {
  // All callers that do not opt in retain the old sequential resolver.
  if (delay == null || attempts.length != 2) {
    Object? lastError;
    StackTrace? lastStack;
    for (final attempt in attempts) {
      try {
        return await attempt();
      } catch (error, stack) {
        lastError = error;
        lastStack = stack;
      }
    }
    Error.throwWithStackTrace(lastError!, lastStack!);
  }
  final result = Completer<T>();
  var fallbackStarted = false;
  var failures = 0;
  late final Timer timer;
  late Future<void> Function(int) run;

  void startFallback() {
    if (fallbackStarted || result.isCompleted) return;
    fallbackStarted = true;
    unawaited(run(1));
  }

  run = (int index) async {
    try {
      final value = await attempts[index]();
      if (!result.isCompleted) result.complete(value);
    } catch (error, stack) {
      if (result.isCompleted) return;
      if (++failures == 2) {
        result.completeError(error, stack);
      } else if (index == 0) {
        startFallback();
      }
    }
  };

  timer = Timer(delay, startFallback);
  unawaited(run(0));
  try {
    return await result.future;
  } finally {
    timer.cancel();
  }
}

Map<String, String>? streamPlaybackHeaders(Uri url) {
  final client =
      _streamClients[url] ??
      fallbackClients.where((client) {
        final name = client.payload['context']?['client']?['clientName'];
        return name == url.queryParameters['c'];
      }).firstOrNull;
  if (client == null) return null;
  final userAgent = client.payload['context']?['client']?['userAgent'];
  return {
    if (userAgent is String) 'user-agent': userAgent,
    for (final entry in client.headers.entries) entry.key: '${entry.value}',
  };
}
