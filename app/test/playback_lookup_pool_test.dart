import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:musify/services/playback_lookup_pool.dart';

void main() {
  test('a foreground request joins a pending warmup for the same track and quality', () async {
    final pool = PlaybackLookupPool<String, String>();
    final warmup = Completer<String>();
    final cached = <String>[];
    final speculative = pool.resolve(
      'track:high',
      load: () => warmup.future,
      onCurrentResult: cached.add,
    );
    final tap = pool.resolve(
      'track:high',
      load: () => throw StateError('duplicate manifest fetch'),
      onCurrentResult: cached.add,
    );
    expect(tap, same(speculative));
    warmup.complete('verified stream');
    expect(await tap, 'verified stream');
    expect(cached, ['verified stream']);
  });

  test('a retry replaces the old lookup and cannot be overwritten', () async {
    final pool = PlaybackLookupPool<String, String>();
    final older = Completer<String>();
    final cached = <String>[];
    final stale = pool.resolve(
      'track:medium',
      load: () => older.future,
      onCurrentResult: cached.add,
    );
    final retry = await pool.resolve(
      'track:medium',
      retryFor: Uri.parse('https://example.test/broken'),
      load: () async => 'new stream',
      onCurrentResult: cached.add,
    );
    older.complete('old stream');
    expect(await stale, 'old stream');
    expect(retry, 'new stream');
    expect(cached, ['new stream']);
  });

  test('clearing on a network switch prevents a late cache write', () async {
    final pool = PlaybackLookupPool<String, String>();
    final offlineRequest = Completer<String>();
    final cached = <String>[];
    final stale = pool.resolve(
      'track:low',
      load: () => offlineRequest.future,
      onCurrentResult: cached.add,
    );
    pool.clear();
    expect(
      await pool.resolve(
        'track:low',
        load: () async => 'new connection',
        onCurrentResult: cached.add,
      ),
      'new connection',
    );
    offlineRequest.complete('old connection');
    await stale;
    expect(cached, ['new connection']);
  });

  test('short-lived lookup failure can be retried', () async {
    final pool = PlaybackLookupPool<String, String>();
    final cached = <String>[];
    await expectLater(
      pool.resolve(
        'track:low',
        load: () async => throw StateError('no network'),
        onCurrentResult: cached.add,
      ),
      throwsStateError,
    );
    expect(
      await pool.resolve(
        'track:low',
        load: () async => 'works',
        onCurrentResult: cached.add,
      ),
      'works',
    );
    expect(cached, ['works']);
  });
}
