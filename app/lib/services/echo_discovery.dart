// Lokify discovery, adapted from the public browse structure in Echo Music
// (GPL-3.0). UI and data adapters are implemented in Dart.
import 'package:musify/services/home_discovery_policy.dart';
import 'package:musify/utilities/formatter.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' show Video;
import 'package:youtube_music_explode_dart/youtube_music_explode_dart.dart';

/// Editorial fallbacks remain separate from the live catalog. These IDs point
/// to official artist/label uploads, rather than bundled audio or mirrors.
const malayalamReleasePicks = <(String, String, String, String, String)>[
  ('0Et62HWoy7E', 'Thooki', 'Arcado · Maalavika Sundar', 'Vaazha 2', 'Energy'),
  (
    'kzpS-A3QJqE',
    'Kaattuchembakam',
    'Vishal Mishra · Aavani Malhar',
    'Pallichattambi',
    'Melody',
  ),
  (
    '27QmkvKQLDk',
    'Ada Bommale',
    'Rzee · Chinmayi Kiranlal',
    'Vaazha 2',
    'Energy',
  ),
  (
    '55KzMQB6b18',
    'Sulthaan',
    'Shaan Rahman · Anila Rajeev',
    'Aadu 3',
    'Energy',
  ),
  (
    '3igIAOJlJ2s',
    'Asalayavale',
    'Jakes Bejoy · Sid Sriram',
    'Khalifa',
    'Energy',
  ),
  (
    'z10BLYwETlM',
    'Maanthrikam',
    'Vishnu Vijay · M. G. Sreekumar',
    'Bethlehem Kudumba Unit',
    'Melody',
  ),
  (
    '1HYtMUY_Omc',
    'Nenchaadiye',
    'Ankit Menon · Nihal Sadiq',
    'Prempaatta',
    'Melody',
  ),
  (
    'SFnp52N0qTY',
    'Flesh & Blood',
    'Jakes Bejoy · Baby Jean · Zeba Tommy',
    'I’m Game (Malayalam)',
    'Energy',
  ),
  (
    'PXU61rNbbXA',
    'Vellarathaaram',
    'Justin Prabhakaran · Vineeth Sreenivasan',
    'Sarvam Maya',
    'Melody',
  ),
  (
    '2JFwdefFUzA',
    'Chatha Pacha Title Track',
    'Shankar Mahadevan · Siddharth Mahadevan · Fejo',
    'Chatha Pacha',
    'Energy',
  ),
  ('d46YA-fte8g', 'Yakshiye Chiri', 'Sam C. S.', 'Karakkam', 'Energy'),
  ('Wh3hPaYgKHA', 'Kiliye', 'K. S. Harisankar · Anila Rajeev', 'ARM', 'Melody'),
  ('3r_ZNfAl7yY', 'Neela Nilave', 'Kapil Kapilan', 'RDX', 'Melody'),
  (
    'kAP72G5R4H8',
    'Cherathukal',
    'Sithara Krishnakumar · Sushin Shyam',
    'Kumbalangi Nights',
    'Melody',
  ),
];

const _extraEditorialIds = {
  '3igIAOJlJ2s',
  'z10BLYwETlM',
  '1HYtMUY_Omc',
  'SFnp52N0qTY',
  'PXU61rNbbXA',
  '2JFwdefFUzA',
  'd46YA-fte8g',
};

List<Map<String, dynamic>> editorialSongs([
  String mood = 'Malayalam',
  bool includeExtras = false,
]) => [
  for (final (id, title, artist, movie, category) in malayalamReleasePicks)
    if ((includeExtras || !_extraEditorialIds.contains(id)) &&
        (mood == 'Malayalam' || mood == category))
      {
        'ytid': id,
        'title': title,
        'artist': artist,
        'movie': movie,
        'category': category,
        'image': 'https://i.ytimg.com/vi/$id/mqdefault.jpg',
        'lowResImage': 'https://i.ytimg.com/vi/$id/mqdefault.jpg',
        'highResImage': 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
      },
];

/// Fresh editorial fallback; it is intentionally not labeled a live chart.
List<Map<String, dynamic>> selectedReleaseSongs() {
  final all = editorialSongs('Malayalam', true);
  final byId = {for (final song in all) song['ytid']: song};
  return [
    for (final id in [
      '3igIAOJlJ2s',
      'z10BLYwETlM',
      '1HYtMUY_Omc',
      'SFnp52N0qTY',
      'kzpS-A3QJqE',
      '0Et62HWoy7E',
      '55KzMQB6b18',
    ])
      if (byId[id] case final song?) song,
  ];
}

/// Positive evidence only: Kerala-language script, an explicit Malayalam
/// release credit, or a known Malayalam track/film. Never fill with global pop.
bool hasMalayalamEvidence(String input) {
  final text = input.toLowerCase();
  if (RegExp(r'[\u0D00-\u0D7F]').hasMatch(text) ||
      RegExp(r'\bmalayalam\b|\bmollywood\b').hasMatch(text)) {
    return true;
  }
  final words = ' ${text.replaceAll(RegExp('[^a-z0-9]+'), ' ')} ';
  return malayalamReleasePicks.any((pick) {
        final terms = [pick.$2.toLowerCase(), pick.$4.toLowerCase()];
        return terms.any(
          (term) => term.length >= 5 && words.contains(' $term '),
        );
      }) ||
      const [
        'thalava',
        'prathichaya',
        'yakshiye chiri',
        'karakkam',
        'erunno',
        'unmadham',
        'pikkilikki',
        'aavesham',
        'manjummel boys',
        'premalu',
        'sarvam maya',
        'nostalgia trip',
        'lokah',
        'harivarasanam',
        'adrishyam',
        'ariyathe ariyathe',
        'sahasam',
        'ajagajantharam',
        'punchiri',
        'thrissur pooram',
        'hemanthamen',
        'parakkum thennale',
        'thudarum',
        'aashaan',
        'perilla raajyathe',
        'uyirin naadhane',
        'sarkeet',
        'kadukittu varuthoru',
        'abhilasham',
        'ravanaprabhu',
        'malikappuram',
        'abraham ozler',
        'bramayugam',
        'thanmathra',
        'daive wounded father',
        'poomaaname',
        'gabriyelinte',
        'themma themma themmadikkatte',
        'makane x koodappirannor',
        'oru kinnara gaanam',
        'oru kinnaragaanam',
        'kadamizhiyil',
        'k s harisankar',
        'job kurian',
        'avial band',
        'thaikkudam bridge',
        'dabzee',
        'vedan',
        'fejo',
        'jakes bejoy malayalam',

        'devadoothan',
        'chandralekha',
        'anandabhadram',
        'thoovanathumbikal',
        'kireedam',
        'namukku parkkan munthirithoppukal',
        'classmates malayalam',
        'kilukkam',
        'bhramaram',
        'pandippada',
        'meesa madhavan',
        'sushin shyam',
        'vineeth sreenivasan',
        'shaan rahman',
        'vishnu vijay',
        'sithara krishnakumar',
      ].any((term) => words.contains(' $term '));
}

List<Map> rotateVisibleMalayalam(
  Iterable<Map> input, {
  required int offset,
  Set<String> previous = const {},
  int limit = 8,
}) {
  final unique = <String, Map>{};
  for (final song in input) {
    final id = song['ytid'];
    if (id is String && id.isNotEmpty) unique.putIfAbsent(id, () => song);
  }
  final list = unique.values.toList(growable: false);
  if (list.isEmpty || limit <= 0) return const [];
  final at = offset % list.length;
  final rotated = [...list.skip(at), ...list.take(at)];
  return [
    ...rotated.where((s) => !previous.contains(s['ytid'])),
    ...rotated.where((s) => previous.contains(s['ytid'])),
  ].take(limit).toList(growable: false);
}

/// Mix a small number of local listening matches into each Malayalam edition.
List<Map> discoverySongMix({
  required Iterable<Map> catalog,
  required Iterable<Map> taste,
  required int edition,
  Set<String> previous = const {},
  Set<String> exclude = const {},
  int limit = 5,
}) {
  final candidates = catalog.where((s) => !exclude.contains(s['ytid']));
  final personal = rotateVisibleMalayalam(
    taste.where((s) => !exclude.contains(s['ytid'])),
    offset: edition,
    previous: previous,
    limit: 2,
  );
  final picks = rotateVisibleMalayalam(
    candidates,
    offset: edition * 3,
    previous: previous,
    limit: limit,
  );
  if (personal.isEmpty || picks.length < 2) return picks;

  final preferred = personal.first;
  if (picks.any((s) => s['ytid'] == preferred['ytid'])) return picks;
  // Do not keep a fixed personalized card if it was visible last time.
  if (previous.contains(preferred['ytid'])) return picks;
  return [picks.first, preferred, ...picks.skip(1)].take(limit).toList();
}

Map<String, dynamic> malayalamSongLayout(Video video) => {
  ...returnSongLayout(0, video),
  'id': video.id.value,
  'highResImage': 'https://i.ytimg.com/vi/${video.id.value}/hqdefault.jpg',
  'title': video.title,
  'artist': video.author,
};

/// Offline editorial tracks only where their classification was reviewed.
List<Map> editorialHomeSongs(HomeCategory category) {
  final candidates = switch (category) {
    HomeCategory.malayalam => editorialSongs('Malayalam', true),
    HomeCategory.melody => editorialSongs('Melody', true),
    HomeCategory.party => editorialSongs('Energy', true),
    _ => const <Map<String, dynamic>>[],
  };
  return [
    for (final track in candidates)
      tagHomeSong({...track, 'homeLanguage': 'ml'}, category),
  ];
}

class EchoDiscoveryFeed {
  const EchoDiscoveryFeed(
    this.releases,
    this.songs, {
    this.personal = const [],
    this.artists = const [],
    this.category = HomeCategory.malayalam,
    this.taste = const HomeTaste(),
  });
  final List<MusicAlbum> releases;
  final List<Map> songs;
  final List<Map> personal;
  final List<(MusicArtist, Map)> artists;
  final HomeCategory category;
  final HomeTaste taste;
}
