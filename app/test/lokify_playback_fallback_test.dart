import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http_parser/http_parser.dart';
import 'package:musify/constants/clients.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

const _id = 'dQw4w9WgXcQ';

AudioOnlyStreamInfo _stream(String signature, {int tag = 140}) =>
    AudioOnlyStreamInfo(
      VideoId(_id),
      tag,
      Uri.parse(
        'https://r1.googlevideo.com/videoplayback?itag=$tag&sig=$signature',
      ),
      StreamContainer.mp4,
      const FileSize(48000),
      const Bitrate(128000),
      'mp4a.40.2',
      'medium',
      [],
      MediaType('audio', 'mp4'),
      null,
    );

void main() {
  test('a slow primary does not hold a playable alternate', () async {
    final slow = Completer<StreamManifest>();
    final alternate = _stream('quick-hedge');
    final first = _stream('late-hedge');
    final result = await resolvePlaybackManifest(
      _id,
      hedgeDelay: const Duration(milliseconds: 5),
      load: (client) => client == YoutubeApiClient.visionOs
          ? slow.future
          : Future.value(StreamManifest([alternate])),
    ).timeout(const Duration(seconds: 1));
    expect(result.audioOnly, [alternate]);
    expect(streamPlaybackHeaders(alternate.url), isNotNull);
    slow.complete(StreamManifest([first]));
    await Future<void>.delayed(Duration.zero);
    expect(streamPlaybackHeaders(first.url), isNull);
  });

  test('a fast primary does not send an alternate request', () async {
    final attempted = <YoutubeApiClient>[];
    final first = _stream('fast-primary-no-hedge');
    await resolvePlaybackManifest(
      _id,
      hedgeDelay: const Duration(milliseconds: 20),
      load: (client) async {
        attempted.add(client);
        return StreamManifest([first]);
      },
    );
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(attempted, [YoutubeApiClient.visionOs]);
  });

  test(
    'an immediate rejection starts the alternate without the delay',
    () async {
      final alternate = _stream('early-failure-hedge');
      final result = await resolvePlaybackManifest(
        _id,
        hedgeDelay: const Duration(minutes: 1),
        load: (client) async => client == YoutubeApiClient.visionOs
            ? StreamManifest([])
            : StreamManifest([alternate]),
      ).timeout(const Duration(seconds: 1));
      expect(result.audioOnly, [alternate]);
    },
  );

  test(
    'a failed stream retries the alternate client for the same track',
    () async {
      final first = _stream('initial');
      final recovered = _stream('recovered');
      await resolvePlaybackManifest(
        _id,
        load: (_) async => StreamManifest([first]),
      );
      final originalHeaders = streamPlaybackHeaders(first.url);
      final clients = <YoutubeApiClient>[];
      final result = await resolvePlaybackManifest(
        _id,
        failedUrl: first.url,
        load: (client) async {
          clients.add(client);
          return StreamManifest([first, recovered]);
        },
      );
      expect(clients, [YoutubeApiClient.android]);
      expect(result.audioOnly, [recovered]);
      expect(result.audioOnly.single.videoId, first.videoId);
      expect(streamPlaybackHeaders(first.url), originalHeaders);
      expect(streamPlaybackHeaders(recovered.url), isNot(originalHeaders));
    },
  );

  test(
    'empty or duplicate alternate uses another format, not the failed URL',
    () async {
      final failed = _stream('rejected');
      final refreshed = _stream('refreshed');
      final opusFormat = _stream('different', tag: 251);
      await resolvePlaybackManifest(
        _id,
        load: (_) async => StreamManifest([failed]),
      );
      final clients = <YoutubeApiClient>[];
      final result = await resolvePlaybackManifest(
        _id,
        failedUrl: failed.url,
        load: (client) async {
          clients.add(client);
          if (client == YoutubeApiClient.android)
            return StreamManifest([failed]);
          return StreamManifest([failed, refreshed, opusFormat]);
        },
      );
      expect(clients, [YoutubeApiClient.android, YoutubeApiClient.visionOs]);
      expect(result.audioOnly, [opusFormat]);
    },
  );

  test('all blocked or duplicate sources fail after a bounded retry', () async {
    final failed = _stream('unavailable');
    var attempts = 0;
    await expectLater(
      resolvePlaybackManifest(
        _id,
        failedUrl: failed.url,
        load: (_) async {
          attempts++;
          return StreamManifest([failed]);
        },
      ),
      throwsA(isA<VideoUnavailableException>()),
    );
    expect(attempts, fallbackClients.length);
  });

  test(
    'initial lookup moves from a missing manifest to the next client',
    () async {
      final audio = _stream('available');
      final result = await resolvePlaybackManifest(
        _id,
        load: (client) async {
          if (client == YoutubeApiClient.visionOs) return StreamManifest([]);
          return StreamManifest([audio]);
        },
      );
      expect(result.audioOnly, [audio]);
      expect(streamPlaybackHeaders(audio.url), isNotNull);
    },
  );
}
