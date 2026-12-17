import 'package:flutter_test/flutter_test.dart';
import 'package:musify/utilities/friday_list_artwork.dart';

void main() {
  test(
    'known list artwork is smaller without rewriting signed or custom URLs',
    () {
      expect(
        listArtworkUrl(
          'https://lh3.googleusercontent.com/song=w640-h640-l90-rj',
        ),
        'https://lh3.googleusercontent.com/song=w192-h192',
      );
      expect(
        listArtworkUrl('https://i.ytimg.com/vi/song/hqdefault.jpg'),
        'https://i.ytimg.com/vi/song/default.jpg',
      );
      const opaque =
          'https://lh3.googleusercontent.com/song=w640-h640?token=signed';
      expect(listArtworkUrl(opaque), opaque);
      expect(listArtworkUrl(null), isNull);
    },
  );
}
