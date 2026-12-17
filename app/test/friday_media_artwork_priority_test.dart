import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musify/utilities/mediaitem.dart';

void main() {
  final song = MediaItem(
    id: 'new-song',
    title: 'Song title',
    artist: 'Artist',
    artUri: Uri.parse('https://example.org/small.jpg'),
    extras: {'highResImage': 'https://example.org/large.jpg'},
  );

  test('song metadata is available before any online artwork', () {
    final pending = deferMediaArtwork(song);
    expect(pending.title, song.title);
    expect(pending.artist, song.artist);
    expect(pending.artUri, isNull);
    expect(mediaItemArtworkSource(pending), isNull);
    expect(mediaItemArtworkSource(pending, fullResolution: true), isNull);
    expect(isMediaArtworkPending(pending), isTrue);
  });

  test('only the currently selected loaded audio reveals the cover', () {
    final pending = deferMediaArtwork(song)
        .copyWith(duration: const Duration(minutes: 3));
    expect(
      revealLoadedMediaArtwork(pending, song.copyWith(id: 'old-song')),
      same(pending),
    );
    final loaded = revealLoadedMediaArtwork(pending, song);
    expect(isMediaArtworkPending(loaded), isFalse);
    expect(loaded.artUri, song.artUri);
    expect(loaded.duration, pending.duration);
    expect(
      mediaItemArtworkSource(loaded, fullResolution: true),
      'https://example.org/large.jpg',
    );
  });

  test('offline file artwork needs no network and is not suppressed', () {
    final local = song.copyWith(artUri: Uri.file('/offline/art.jpg'));
    expect(deferMediaArtwork(local), same(local));
  });
}
