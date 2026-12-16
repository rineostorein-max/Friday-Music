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

  test(
    'recognizes an exact rap track and suggests only related tracks',
    () async {
      final calls = <String>[];
      final session = MusicSearchSession('The Wild Theme', (query, _) async {
        calls.add(query);
        if (query == 'The Wild Theme') {
          return MusicSearchPage([
            song('one', 'The Wild Theme', evidence: 'Malayalam rap'),
          ]);
        }
        if (query.startsWith('Malayalam rap')) {
          return MusicSearchPage([
            song('two', 'Fresh Malayalam Rap'),
            song('three', 'Tamil Rap'),
            song('four', 'Malayalam Ballad'),
          ]);
        }
        return const MusicSearchPage([]);
      });
      expect((await session.loadNext()).single['ytid'], 'one');
      expect((await session.loadNext()).single['ytid'], 'two');
      expect(calls.any((query) => query.startsWith('Malayalam rap')), isTrue);
    },
  );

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
