import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

void main() {
  Map<String, Object> audio(int tag, String name) => {
    'itag': tag,
    'url': 'https://music.example.com/$name',
    'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
    'bitrate': 128000,
    'contentLength': '32000',
    'quality': 'tiny',
    'audioQuality': 'AUDIO_QUALITY_MEDIUM',
  };

  test(
    'valid audio survives rejected audio and irrelevant video/HLS',
    () async {
      final requested = <String>[];
      final yt = YoutubeExplode(
        httpClient: YoutubeHttpClient(
          MockClient((request) async {
            requested.add('${request.method} ${request.url.path}');
            if (request.method == 'POST') {
              return http.Response(
                jsonEncode({
                  'playabilityStatus': {'status': 'OK'},
                  'streamingData': {
                    'formats': [
                      {
                        ...audio(18, 'video'),
                        'mimeType':
                            'video/mp4; codecs="avc1.42001E, mp4a.40.2"',
                      },
                    ],
                    'adaptiveFormats': [
                      audio(140, 'dead-audio'),
                      audio(141, 'ok-audio'),
                    ],
                    'hlsManifestUrl': 'https://music.example.com/unused.m3u8',
                  },
                }),
                200,
                request: request,
              );
            }
            return http.Response(
              '',
              request.url.path == '/ok-audio' ? 200 : 403,
              request: request,
            );
          }),
        ),
      );
      addTearDown(yt.close);
      final manifest = await yt.videos.streams.getManifest(
        'dQw4w9WgXcQ',
        requireWatchPage: false,
        ytClients: [YoutubeApiClient.visionOs],
        audioOnly: true,
      );
      expect(manifest.audioOnly.map((stream) => stream.tag), [141]);
      expect(requested, contains('HEAD /dead-audio'));
      expect(requested, contains('HEAD /ok-audio'));
      expect(requested, isNot(contains('HEAD /video')));
      expect(requested, isNot(contains('GET /unused.m3u8')));
    },
  );

  test(
    'a stalled format length cannot erase the next playable audio',
    () async {
      final pending = Completer<http.Response>();
      final yt = YoutubeExplode(
        httpClient: YoutubeHttpClient(
          MockClient((r) async {
            if (r.method == 'POST') {
              return http.Response(
                jsonEncode({
                  'playabilityStatus': {'status': 'OK'},
                  'streamingData': {
                    'adaptiveFormats': [
                      audio(140, 'unknown-length')..remove('contentLength'),
                      audio(141, 'playable'),
                    ],
                  },
                }),
                200,
                request: r,
              );
            }
            if (r.url.path == '/unknown-length') return pending.future;
            return http.Response('', 200, request: r);
          }),
        ),
      );
      addTearDown(() {
        if (!pending.isCompleted) pending.complete(http.Response('', 200));
        yt.close();
      });
      final result = await yt.videos.streams
          .getManifest(
            'dQw4w9WgXcQ',
            requireWatchPage: false,
            ytClients: [YoutubeApiClient.visionOs],
            audioOnly: true,
          )
          .timeout(const Duration(seconds: 3));
      expect(result.audioOnly.single.tag, 141);
      expect(pending.isCompleted, isFalse);
    },
  );

  test(
    'preferred validated audio does not wait for unused format probes',
    () async {
      final unused = Completer<http.Response>();
      final yt = YoutubeExplode(
        httpClient: YoutubeHttpClient(
          MockClient((request) async {
            if (request.method == 'POST') {
              return http.Response(
                jsonEncode({
                  'playabilityStatus': {'status': 'OK'},
                  'streamingData': {
                    'adaptiveFormats': [
                      audio(140, 'preferred'),
                      audio(141, 'slow-alternate'),
                    ],
                  },
                }),
                200,
                request: request,
              );
            }
            if (request.url.path == '/slow-alternate') return unused.future;
            return http.Response('', 200, request: request);
          }),
        ),
      );
      addTearDown(() {
        if (!unused.isCompleted) unused.complete(http.Response('', 200));
        yt.close();
      });
      final result = await yt.videos.streams
          .getManifest(
            'dQw4w9WgXcQ',
            requireWatchPage: false,
            ytClients: [YoutubeApiClient.visionOs],
            audioOnly: true,
            preferAudio: (streams) =>
                streams.firstWhere((stream) => stream.tag == 140),
          )
          .timeout(const Duration(milliseconds: 500));
      expect(result.audioOnly.single.tag, 140);
      expect(unused.isCompleted, isFalse);
    },
  );

  test(
    'rejected preferred stream still falls back to validated audio',
    () async {
      final yt = YoutubeExplode(
        httpClient: YoutubeHttpClient(
          MockClient((request) async {
            if (request.method == 'POST') {
              return http.Response(
                jsonEncode({
                  'playabilityStatus': {'status': 'OK'},
                  'streamingData': {
                    'adaptiveFormats': [
                      audio(140, 'preferred'),
                      audio(141, 'valid-alternate'),
                    ],
                  },
                }),
                200,
                request: request,
              );
            }
            return http.Response(
              '',
              request.url.path == '/preferred' ? 403 : 200,
              request: request,
            );
          }),
        ),
      );
      addTearDown(yt.close);
      final result = await yt.videos.streams.getManifest(
        'dQw4w9WgXcQ',
        requireWatchPage: false,
        ytClients: [YoutubeApiClient.visionOs],
        audioOnly: true,
        preferAudio: (streams) =>
            streams.firstWhere((stream) => stream.tag == 140),
      );
      expect(result.audioOnly.single.tag, 141);
    },
  );

  test('audio-only mode never probes a video marked unavailable', () async {
    final requested = <String>[];
    final yt = YoutubeExplode(
      httpClient: YoutubeHttpClient(
        MockClient((request) async {
          requested.add(request.method);
          return http.Response(
            jsonEncode({
              'playabilityStatus': {
                'status': 'UNPLAYABLE',
                'reason': 'Unavailable',
              },
              'streamingData': {
                'adaptiveFormats': [audio(140, 'must-not-use')],
              },
            }),
            200,
            request: request,
          );
        }),
      ),
    );
    addTearDown(yt.close);
    await expectLater(
      yt.videos.streams.getManifest(
        'dQw4w9WgXcQ',
        requireWatchPage: false,
        ytClients: [YoutubeApiClient.visionOs],
        audioOnly: true,
      ),
      throwsA(isA<VideoUnplayableException>()),
    );
    expect(requested, ['POST']);
  });
}
