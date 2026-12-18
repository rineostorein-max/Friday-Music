import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:musify/services/music_search_results.dart';

Map<String, Object> song(String id, String title, {String evidence = ''}) => {
  'ytid': id,
  'title': title,
  'artist': 'Artist',
  'searchEvidence': evidence,
};

void main() {
  test('interactive search takes the exact query and provider order', () async {
    final calls = <(String, String?)>[];
    for (final query in [
      'Malayalam melody',
      'Islamic Arabic songs',
      'Trending songs',
      'instrumental',
    ]) {
      final session = MusicSearchSession(query, (q, cursor) async {
        calls.add((q, cursor));
        return cursor == null
            ? MusicSearchPage([
                song('z', 'Track without any tags'),
                {...song('a', 'Official Audio'), 'genre': 'melody'},
              ], cursor: 'next')
            : MusicSearchPage([
                song('z', 'Duplicate'),
                song('b', 'Another recording'),
              ]);
      }, preserveProviderOrder: true);
      expect((await session.loadNext()).map((row) => row['ytid']), ['z', 'a']);
      expect((await session.loadNext()).map((row) => row['ytid']), ['b']);
      expect(session.hasMore, isFalse);
      expect(calls, [(query, null), (query, 'next')]);
      calls.clear();
    }
  });

  test('a transport aborted after session close is ignored', () async {
    final pending = Completer<MusicSearchPage>();
    final session = MusicSearchSession('Song A', (_, _) => pending.future);
    final page = session.loadNext();
    session.close();
    pending.completeError(StateError('transport closed'));
    expect(await page, isEmpty);
    expect(session.hasMore, isFalse);
  });

  test('strict 30-row batches preserve all provider overflow', () async {
    final calls = <String?>[];
    final session = MusicSearchSession('Song A', (_, cursor) async {
      calls.add(cursor);
      final offset = cursor == null ? 0 : 45;
      return MusicSearchPage([
        for (var i = offset; i < offset + 45; i++) song('id-$i', 'Song A'),
      ], cursor: cursor == null ? 'second' : null);
    }, refinements: false);
    final first = await session.loadNext(maxSize: 30);
    final second = await session.loadNext(targetSize: 30, maxSize: 30);
    final third = await session.loadNext(targetSize: 30, maxSize: 30);
    expect([first.length, second.length, third.length], [30, 30, 30]);
    expect([...first, ...second, ...third].map((row) => row['ytid']).toSet(), {
      for (var i = 0; i < 90; i++) 'id-$i',
    });
    expect(calls, [null, 'second']);
    expect(session.hasMore, isFalse);
  });

  test('batches continuations without dropping rows over 50', () async {
    final calls = <(String, String?)>[];
    final session = MusicSearchSession('Artist', (query, cursor) async {
      calls.add((query, cursor));
      final start = cursor == null ? 0 : int.parse(cursor);
      return MusicSearchPage([
        for (var i = start; i < start + 23; i++) song('id-$i', 'Artist $i'),
      ], cursor: start < 46 ? '${start + 23}' : null);
    }, refinements: false);

    expect(await session.loadNext(targetSize: 40), hasLength(46));
    expect(await session.loadNext(targetSize: 40), hasLength(23));
    expect(session.hasMore, isFalse);
    expect(calls, [('Artist', null), ('Artist', '23'), ('Artist', '46')]);

    final large = MusicSearchSession('Artist', (_, _) async {
      return MusicSearchPage([
        for (var i = 0; i < 60; i++) song('id-$i', 'Artist $i'),
      ]);
    }, refinements: false);
    expect(await large.loadNext(targetSize: 40), hasLength(50));
    expect(large.hasMore, isTrue);
    expect((await large.loadNext(targetSize: 40)).map((row) => row['ytid']), [
      for (var i = 50; i < 60; i++) 'id-$i',
    ]);
    expect(large.hasMore, isFalse);
  });

  test('returns partial prefetch and retries its failed cursor', () async {
    var calls = 0;
    final session = MusicSearchSession('Artist', (_, cursor) async {
      calls++;
      if (cursor == null) {
        return MusicSearchPage([song('a', 'Artist first')], cursor: 'next');
      }
      if (calls == 2) throw StateError('temporary timeout');
      expect(cursor, 'next');
      return MusicSearchPage([song('b', 'Artist second')]);
    }, refinements: false);
    expect((await session.loadNext(targetSize: 40)).single['ytid'], 'a');
    expect((await session.loadNext(targetSize: 40)).single['ytid'], 'b');
    expect(session.hasMore, isFalse);
  });

  test(
    'follows real cursors, deduplicates and keeps results after page one',
    () async {
      final calls = <(String, String?)>[];
      final cursor = MusicSearchSession('Malayalam trending songs', (
        query,
        token,
      ) async {
        calls.add((query, token));
        return switch (token) {
          null => MusicSearchPage([
            for (var i = 0; i < 20; i++) song('id-$i', 'Malayalam song $i'),
          ], cursor: 'page-2'),
          'page-2' => MusicSearchPage([
            song('id-0', 'Malayalam duplicate'),
          ], cursor: 'page-3'),
          'page-3' => MusicSearchPage([song('id-20', 'Malayalam new song')]),
          _ => throw StateError('Unexpected cursor'),
        };
      });
      expect(await cursor.loadNext(), hasLength(20));
      final second = await cursor.loadNext();
      expect(second.single['ytid'], 'id-20');
      expect(second.single.containsKey('searchEvidence'), isFalse);
      expect(calls.map((entry) => entry.$2), [null, 'page-2', 'page-3']);
    },
  );

  test('alternate searches preserve Malayalam and rap relevance', () async {
    final calls = <String>[];
    final cursor = MusicSearchSession('Malayalam rap', (query, _) async {
      calls.add(query);
      if (calls.length == 1) {
        return MusicSearchPage([song('id-1', 'Malayalam Rap 1')]);
      }
      return MusicSearchPage([
        song('id-1', 'Malayalam Rap 1'),
        song('id-2', 'Malayalam Rap 2'),
        song('id-3', 'Tamil Rap 3'),
        song('id-4', 'Malayalam Ballad 4'),
      ]);
    });
    expect((await cursor.loadNext()).single['ytid'], 'id-1');
    expect((await cursor.loadNext()).single['ytid'], 'id-2');
    expect(calls, ['Malayalam rap', 'Malayalam rap official audio']);
  });

  test(
    'specific title refinements do not add unrelated global songs',
    () async {
      final session = MusicSearchSession('Nee Thanne', (query, _) async {
        if (query == 'Nee Thanne')
          return MusicSearchPage([song('one', 'Nee Thanne')]);
        return MusicSearchPage([song('two', 'Other track')]);
      });
      expect(await session.loadNext(), hasLength(1));
      expect(await session.loadNext(), isEmpty);
      expect(session.hasMore, isFalse);
    },
  );

  test('exact track search does not append merely related rap songs', () async {
    final session = MusicSearchSession('The Wild Theme', (query, _) async {
      if (query == 'The Wild Theme') {
        return MusicSearchPage([
          song('one', 'The Wild Theme', evidence: 'Malayalam rap'),
          song('two', 'Fresh Malayalam Rap'),
        ]);
      }
      return MusicSearchPage([song('three', 'Another Malayalam Rap')]);
    });
    expect((await session.loadNext()).single['ytid'], 'one');
    expect(await session.loadNext(), isEmpty);
    expect(await session.loadNext(), isEmpty);
    expect(session.hasMore, isFalse);
  });

  test(
    'Rap results require independent evidence starting with page one',
    () async {
      final session = MusicSearchSession('rap song', (_, cursor) async {
        return cursor == null
            ? MusicSearchPage([
                {...song('unrelated', 'Love Ballad'), 'homeMood': 'hipHop'},
                song('a', 'Real Hip-Hop'),
                song('b', 'Official Track', evidence: 'Malayalam rap'),
              ], cursor: 'next')
            : MusicSearchPage([
                song('also-unrelated', 'Jazz Session'),
                song('c', 'Actual Rap'),
              ]);
      }, refinements: false);
      expect((await session.loadNext()).map((row) => row['ytid']), ['a', 'b']);
      expect((await session.loadNext()).map((row) => row['ytid']), ['c']);
      expect(session.hasMore, isFalse);
    },
  );

  test('Arabic Malayalam is locked to Malayalam Islamic on page one', () async {
    final session = MusicSearchSession('Arabic Malayalam songs', (_, _) async {
      return MusicSearchPage([
        song('a', 'Mappila Paattu'),
        song('b', 'Arabic Nasheed'),
        song('c', 'Malayalam Ballad'),
      ]);
    }, refinements: false);
    expect((await session.loadNext()).single['ytid'], 'a');
  });

  test('first results do not wait for a provider continuation', () async {
    final calls = <String?>[];
    final pending = Completer<MusicSearchPage>();
    final session = MusicSearchSession('rap', (_, cursor) async {
      calls.add(cursor);
      if (cursor == null) {
        return MusicSearchPage([song('a', 'A rap track')], cursor: 'later');
      }
      return pending.future;
    }, refinements: false);
    expect((await session.loadNext()).single['ytid'], 'a');
    expect(calls, [null]);
    final next = session.loadNext();
    pending.complete(MusicSearchPage([song('b', 'Another Rap Track')]));
    expect((await next).single['ytid'], 'b');
  });

  test(
    'cancels obsolete response and coalesces concurrent pagination',
    () async {
      final pending = Completer<MusicSearchPage>();
      var calls = 0;
      final session = MusicSearchSession('Song A', (_, _) {
        calls++;
        return pending.future;
      });
      final oldPage = session.loadNext();
      expect(await session.loadNext(), isEmpty);
      expect(calls, 1);
      session.close();
      pending.complete(MusicSearchPage([song('old', 'Song A')]));
      expect(await oldPage, isEmpty);
      expect(session.hasMore, isFalse);
    },
  );

  test(
    'repeated continuation ends cleanly instead of creating a loop',
    () async {
      final calls = <String?>[];
      final session = MusicSearchSession('Song A', (_, token) async {
        calls.add(token);
        return MusicSearchPage([song('same', 'Song A')], cursor: 'redundant');
      }, refinements: false);
      expect(await session.loadNext(), hasLength(1));
      expect(await session.loadNext(), isEmpty);
      expect(session.hasMore, isFalse);
      expect(calls, [null, 'redundant']);
    },
  );

  test('failed page can retry the same cursor', () async {
    var fail = true;
    final calls = <String?>[];
    final session = MusicSearchSession('Song A', (_, token) async {
      calls.add(token);
      if (token == null)
        return MusicSearchPage([song('a', 'Song A')], cursor: 'next');
      if (fail) {
        fail = false;
        throw StateError('Unavailable');
      }
      return MusicSearchPage([song('b', 'Song B')]);
    });
    expect(await session.loadNext(), hasLength(1));
    await expectLater(session.loadNext(), throwsStateError);
    expect((await session.loadNext()).single['ytid'], 'b');
    expect(calls, [null, 'next', 'next']);
  });

  test(
    'blocked queries never use either direct or refinement searches',
    () async {
      final session = MusicSearchSession('full movie', (_, _) async {
        fail('Contacted provider for blocked query');
      });
      expect(await session.loadNext(), isEmpty);
      expect(session.hasMore, isFalse);
    },
  );
}
