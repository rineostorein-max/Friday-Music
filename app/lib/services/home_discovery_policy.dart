// Local-only Home feed category policy and listening-history scoring.
import 'dart:math' as math;

import 'package:musify/services/echo_discovery.dart' show hasMalayalamEvidence;
import 'package:musify/services/music_search_policy.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' show Video;

enum HomeCategory {
  malayalam('Malayalam', [
    'latest Malayalam film songs',
    'Malayalam indie songs Kerala',
    'മലയാളം സിനിമ ഗാനങ്ങൾ',
    'Malayalam evergreen film songs',
    'Malayalam songs Yesudas',
    'new Malayalam soundtrack songs',
  ]),
  english('English', [
    'English pop Taylor Swift Ed Sheeran Dua Lipa',
    'new English songs Adele Billie Eilish Sabrina Carpenter',
    'English rock Queen Coldplay Imagine Dragons',
    'English songs Bruno Mars The Weeknd Rihanna',
  ]),
  melody('Melody', [
    'Malayalam melody songs Sithara',
    'melodic songs India soundtrack',
    'soft ballad love songs Adele',
    'Tamil Telugu melody soundtrack',
    'Hindi melody songs Shreya Ghoshal',
  ]),
  trending('Trending', []),
  hipHop('Rap / Hip-Hop', [
    'Vedan Malayalam rap official songs',
    'Indian hip-hop rap Divine Emiway',
    'hip hop Kendrick Lamar Eminem 2Pac',
    'Malayalam hip hop Dabzee Fejo',
  ]),
  tamil('Tamil', [
    'Tamil songs latest Anirudh',
    'தமிழ் திரைப்பட பாடல்கள்',
    'Tamil soundtrack Ilaiyaraaja A R Rahman',
    'Tamil indie songs Tamil',
  ]),
  party('Energy / Party', [
    'Malayalam party dance film songs',
    'Tamil dance party kuthu songs',
    'dance party songs Dua Lipa',
    'Telugu fast dance party songs',
  ]),
  hindi('Hindi', [
    'Bollywood Hindi songs Arijit Singh',
    'हिन्दी फ़िल्म गाने',
    'new Hindi songs Jasleen Royal',
    'Hindi Bollywood evergreen Kishore Kumar',
  ]),
  chill('Lo-Fi / Chill', [
    'Malayalam lofi chill songs',
    'lofi chillhop Nujabes Jinsang',
    'Tamil lofi songs',
    'Hindi chill acoustic songs',
  ]),
  telugu('Telugu', [
    'Telugu film songs Devi Sri Prasad',
    'తెలుగు సినిమా పాటలు',
    'latest Telugu songs Thaman',
    'Telugu melodic songs Sid Sriram',
  ]),
  sad('Sad / Feel', [
    'Malayalam sad feel songs',
    'Tamil sad heartbreak songs',
    'English sad ballad Adele',
    'Hindi sad songs Arijit Singh',
  ]),
  kannada('Kannada', [
    'Kannada film songs Raghu Dixit',
    'ಕನ್ನಡ ಚಲನಚಿತ್ರ ಗೀತೆಗಳು',
    'new Kannada songs Arjun Janya',
    'Kannada soundtrack Hamsalekha',
  ]),
  workout('Workout', [
    'workout energetic songs Eye of the Tiger',
    'workout songs hip hop Eminem Kanye',
    'Malayalam workout energetic songs',
    'Tamil workout dance songs Anirudh',
  ]),
  nineties('90s Hits', [
    '1990s Malayalam soundtrack hits Manichitrathazhu Kilukkam',
    '1990s Tamil soundtrack hits Roja Bombay',
    '1990s Hindi film hits Dil Se Rangeela',
    '1990s English hits Britney Spears Nirvana Backstreet Boys',
  ]),
  arabic('Arabic', [
    'أغاني عربية جديدة',
    'Arabic pop songs Amr Diab Nancy Ajram',
    'أغاني عربية كلاسيكية فيروز أم كلثوم',
    'Arabic indie songs El Morabba3 Autostrad',
    'أغاني عربية خليجية',
    'Arabic North African songs',
    'أغاني لبنانية مصرية عراقية',
    'Arabic acoustic songs',
  ]),
  islamic('Islamic', [
    'new Islamic nasheed official audio',
    'Arabic nasheed Hamd',
    'Urdu naat official audio',
    'Malayalam Mappilappattu original songs',
  ]);

  const HomeCategory(this.label, this.queries);
  final String label;
  final List<String> queries;

  bool get isLanguage => const {
    malayalam,
    english,
    tamil,
    hindi,
    telugu,
    kannada,
    arabic,
  }.contains(this);

  String get languageCode => switch (this) {
    malayalam => 'ml',
    english => 'en',
    tamil => 'ta',
    hindi => 'hi',
    telugu => 'te',
    kannada => 'kn',
    arabic => 'ar',
    _ => '',
  };
}

String homeArtistKey(String value) => value.trim().toLowerCase().replaceAll(
  RegExp(r'[^\p{L}\p{N}\p{M}]', unicode: true),
  '',
);

List<String> homeArtistsOf(Map song) => (song['artist']?.toString() ?? '')
    .split(RegExp(r'\s*[•·]\s*|\s+feat\.?\s+', caseSensitive: false))
    .map(
      (s) => s
          .replaceFirst(RegExp(r'\s+-\s+topic$', caseSensitive: false), '')
          .trim(),
    )
    .where((s) => s.isNotEmpty)
    .toList();

const _languageArtists = {
  HomeCategory.english: 'taylor swift|ed sheeran|dua lipa|adele|billie eilish|sabrina carpenter|bruno mars|the weeknd|rihanna|coldplay|imagine dragons|elton john|queen|britney spears|nirvana|backstreet boys|eminem|kendrick lamar|2pac|beyonc[eé]',
  HomeCategory.tamil:
      'ilaiyaraaja|anirudh ravichander|tamil|kollywood|roja|bombay',
  HomeCategory.hindi: 'hindi|bollywood|kishore kumar|lata mangeshkar|jasleen royal|dil se|rangeela',
  HomeCategory.telugu: 'telugu|tollywood|devi sri prasad|thaman s|micky j meye',
  HomeCategory.kannada:
      'kannada|sandalwood|hamsalekha|arjun janya|vijay prakash|raghu dixit',
};

final _explicitArabic = RegExp(r'\barabic\b');
final _subtitleLanguage = RegExp(
  r'\b(?:arabic|persian|farsi|urdu|punjabi|pashto|pashtu|dari|sindhi|'
  r'uyghur|uighur|kurdish|sorani|balochi|malayalam|english|tamil|hindi|'
  r'telugu|kannada|turkish|hebrew)[\s-]+'
  r'(?:translation|subtitles?|subtitled|captions?|translated lyrics)\b',
);

final _anotherLanguage = RegExp(
  r'\b(?:persian|farsi|urdu|punjabi|pashto|pashtu|dari|sindhi|uyghur|uighur|'
  r'kurdish|sorani|balochi|malayalam|english|tamil|hindi|telugu|kannada|'
  r'turkish|hebrew)\b',
  caseSensitive: false,
);

final _nonArabicScriptEvidence = RegExp(
  r'[ٹڈڑںھہےەێڕڵۆ]|(?:فارسی|اردو|پنجابی|پښتو|کوردی|دری|سنڌي|اۇيغۇر)',
);

final _knownArabicArtist = RegExp(
  r'\b(?:amr diab|nancy ajram|fairuz|fayrouz|umm kulthum|oum kalthoum|'
  r'abdel halim hafez|abdel haleem hafez|kadim al sahir|kazem al saher|'
  r'wael kfoury|elissa|sherine abdel wahab|tamer hosny|'
  r'ragheb alama|mohamed mounir|asala nasri|assala nasri|'
  r'majida el roumi|cheb khaled|saber rebai|autostrad|el morabba3|'
  r'hassan shakosh|yasmin raeis|maha ftouni|rahma mohsen|al shami|'
  r'leen hayek|amjad jomaa|elyanna|aseel hameem|pousi|mohamed hamaki)\b',
  caseSensitive: false,
);

final _arabicWord = RegExp(
  r'(?:^|[^\p{L}])(?:اغني[هة]|اغاني|العربي[هة]|عربي[هة]|'
  r'البوم|الموسيقى|المصري[هة]|اللبناني[هة]|الخليجي[هة]|العراقي[هة]|'
  r'حبيبي|حبيبتي|بحبك|بتحبني|بتوحشني|اشتقتلك|قلبي|القلب|'
  r'عايش|معايا|تملي|قمرين|ليلي|عيني|عيوني|احساسي|كلامك|اخبارك|'
  r'عمرو دياب|نانسي عجرم|فيروز|ام كلثوم|عبد الحليم حافظ|'
  r'وائل كفوري|كاظم الساهر|شيرين عبد الوهاب|تامر حسني|اليسا|'
  r'راغب علام[هة]|محمد منير|اصال[هة] نصري|ماجد[هة] الرومي|الشاب خالد|'
  r'حسن شاكوش|مها فتوني|رحم[هة] محسن|الشامي|لين حايك|امجد جمع[هة]|'
  r'حمز[هة] المحمداوي|اصيل هميم|محمد حماقي|بوسي)'
  r'(?!\p{L})',
  unicode: true,
);

bool _hasArabicEvidence(String value) {
  final normalized = value
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
      .replaceAll(_subtitleLanguage, ' ');
  // A language tag/native title beats script inference, but a subtitle or
  // translation credit isn't the recording's language.
  final affirmative =
      _explicitArabic.hasMatch(normalized) ||
      RegExp(r'اغاني عربي[هة]|اغني[هة] عربي[هة]|النسخ[هة] العربي[هة]')
          .hasMatch(normalized);
  if (_anotherLanguage.hasMatch(normalized) ||
      _nonArabicScriptEvidence.hasMatch(normalized))
    return false;
  if (affirmative || _knownArabicArtist.hasMatch(normalized)) return true;
  if (RegExp(r'[پچژگ]').hasMatch(normalized)) return false;
  return _arabicWord.hasMatch(normalized);
}

String _metadata(Video track) =>
    '${track.title} ${track.author} ${track.description}';

bool homeHasLanguage(HomeCategory category, String text) {
  if (!category.isLanguage) return false;
  final label = category.label.toLowerCase();
  final normalized = text.toLowerCase();
  final explicitOtherVersion = RegExp(
    r'\b(malayalam|english|tamil|hindi|telugu|kannada|arabic)\s+(?:dub(?:bed)?|version)\b',
  ).allMatches(normalized).any((m) => m.group(1) != label);
  if (explicitOtherVersion) return false;
  if (category == HomeCategory.malayalam) return hasMalayalamEvidence(text);
  if (category == HomeCategory.arabic) return _hasArabicEvidence(text);
  final script = switch (category) {
    HomeCategory.tamil => r'[\u0B80-\u0BFF]',
    HomeCategory.hindi => r'[\u0900-\u097F]',
    HomeCategory.telugu => r'[\u0C00-\u0C7F]',
    HomeCategory.kannada => r'[\u0C80-\u0CFF]',
    _ => '',
  };
  if (script.isNotEmpty && RegExp(script).hasMatch(text)) return true;
  // Explicit foreign-language descriptions are stronger than an artist's
  // usual language. Do not assign a multi-industry artist to the wrong track.
  final otherLanguage = RegExp(
    r'\b(malayalam|english|tamil|hindi|telugu|kannada|arabic)\b',
  ).allMatches(normalized).any((m) => m.group(1) != label);
  if (otherLanguage && !RegExp('\\b$label\\b').hasMatch(normalized))
    return false;
  return RegExp('\\b(?:$label|${_languageArtists[category] ?? r'$^'})\\b')
      .hasMatch(normalized);
}

const _moodPatterns = {
  'islamic': r'\b(islamic|nasheed|nasheeds|naat|hamd|mappilappattu)\b',
  'melody': r'\b(melod(?:y|ic|ious)|ballad|soft|romantic|love song)\b',
  'hipHop': r'\b(rap|hip[ -]?hop|vedan|dabzee|fejo|eminem|kendrick lamar)\b',
  'party': r'\b(party|dance|remix|kuthu|energy|club edit)\b',
  'chill': r'\b(lo[ -]?fi|chillhop|chill|nujabes|jinsang|acoustic)\b',
  'sad': r'\b(sad|heartbreak|heartbroken|unplugged|emotional)\b',
  'workout': r'\b(workout|gym|exercise|eye of the tiger)\b',
  'nineties': r'\b(199\d|90s|kilukkam|manichitrathazhu|roja|rangeela|dil se|baby one more time|smells like teen spirit|i want it that way)\b',
};

Set<String> homeSongLanguages(Map song) {
  final assigned = song['homeLanguage'];
  if (assigned is String && assigned.isNotEmpty) return {assigned};
  final evidence =
      '${song['title'] ?? ''} ${song['artist'] ?? ''} ${song['movie'] ?? ''}';
  return {
    for (final category in HomeCategory.values)
      if (homeHasLanguage(category, evidence)) category.languageCode,
  };
}

Set<String> homeSongMoods(Map song) {
  final tags = <String>{};
  final assigned = song['homeMood'];
  if (assigned is String && _moodPatterns.containsKey(assigned))
    tags.add(assigned);
  final legacy = song['category']?.toString().toLowerCase();
  if (legacy == 'melody') tags.add('melody');
  if (legacy == 'energy') tags.add('party');
  final evidence =
      '${song['title'] ?? ''} ${song['artist'] ?? ''} '
      '${song['movie'] ?? ''} ${song['genre'] ?? ''} ${song['category'] ?? ''}';
  for (final pattern in _moodPatterns.entries) {
    if (RegExp(pattern.value, caseSensitive: false).hasMatch(evidence))
      tags.add(pattern.key);
  }
  return tags;
}

bool acceptsHomeVideo(
  Video track,
  HomeCategory category, {
  String musicMetadata = '',
  String? album,
  Iterable<String> channels = const [],
  String? providerType,
}) {
  if (!isMusicSearchCandidate(
    title: track.title,
    author: track.author,
    isLive: track.isLive,
    musicCatalog: true,
    duration: track.duration,
    album: album,
    channels: channels,
    credits: track.description,
    providerType: providerType,
  ))
    return false;
  if (category.isLanguage) {
    return homeHasLanguage(category, '${_metadata(track)} $musicMetadata');
  }
  if (category == HomeCategory.islamic) {
    return RegExp(
      _moodPatterns['islamic']!,
      caseSensitive: false,
    ).hasMatch('${_metadata(track)} $musicMetadata');
  }
  // Provider song-only ranked search gives mood relevance, but a decade is
  // factual: require metadata evidence rather than applying a guessed year.
  if (category == HomeCategory.nineties) {
    return RegExp(_moodPatterns['nineties']!)
        .hasMatch(_metadata(track).toLowerCase());
  }
  return true;
}

Map<String, dynamic> tagHomeSong(Map song, HomeCategory category) => {
  ...Map<String, dynamic>.from(song),
  if (category.isLanguage) 'homeLanguage': category.languageCode,
  if (!category.isLanguage && category != HomeCategory.trending)
    'homeMood': category.name,
};

class HomeTaste {
  const HomeTaste({
    this.languages = const {},
    this.moods = const {},
    this.artists = const {},
  });

  factory HomeTaste.fromHistory(
    Iterable<Map> history,
    Iterable<Map> liked, {
    Map<String, double> completion = const {},
  }) {
    final languages = <String, double>{};
    final moods = <String, double>{};
    final artists = <String, double>{};
    void add(Map<String, double> target, Set<String> values, double amount) {
      if (values.isEmpty) return;
      for (final v in values) {
        target.update(
          v,
          (n) => n + amount / values.length,
          ifAbsent: () => amount / values.length,
        );
      }
    }

    void score(Map song, double weight) {
      add(languages, homeSongLanguages(song), weight);
      add(moods, homeSongMoods(song), weight);
      add(
        artists,
        homeArtistsOf(song)
            .map(homeArtistKey)
            .where((s) => s.isNotEmpty)
            .toSet(),
        weight,
      );
    }

    for (final (i, song) in history.take(100).indexed) {
      final raw = song['listeningCount'];
      final count = raw is num && raw.isFinite
          ? raw.clamp(1, 80).toDouble()
          : 1.0;
      final ratio = completion[song['ytid']];
      final completionWeight = ratio == null ? 1.0 : .65 + .7 * ratio;
      score(song, completionWeight * (1 + math.log(count)) / (1 + i / 22));
    }
    for (final song in liked.take(100)) {
      score(song, 1.4);
    }
    return HomeTaste(languages: languages, moods: moods, artists: artists);
  }

  final Map<String, double> languages;
  final Map<String, double> moods;
  final Map<String, double> artists;

  double score(Map song) {
    double maxScore(Set<String> keys, Map<String, double> source) =>
        keys.fold<double>(0, (max, key) => math.max(max, source[key] ?? 0));
    return maxScore(homeSongLanguages(song), languages) * .45 +
        maxScore(homeSongMoods(song), moods) +
        maxScore(homeArtistsOf(song).map(homeArtistKey).toSet(), artists) * 1.4;
  }
}

/// Per-shelf scope is already filtered. Preserve some new discoveries with a
/// rotating interleave rather than letting favorites permanently pin cards.
List<Map> rankHomeSongs(
  Iterable<Map> items,
  HomeTaste taste, {
  required int edition,
  int salt = 0,
  Set<String> previous = const {},
  int? limit,
  bool useTaste = true,
}) {
  final unique = <String, Map>{};
  for (final s in items) {
    final id = s['ytid']?.toString();
    if (id != null && id.isNotEmpty) unique.putIfAbsent(id, () => s);
  }
  final songs = unique.values.toList();
  if (songs.isEmpty) return const [];
  final offset = (edition * 3 + salt) % songs.length;
  final rotated = [...songs.skip(offset), ...songs.take(offset)];
  final fresh = rotated.where((s) => !previous.contains(s['ytid'])).toList();
  final scores = {
    if (useTaste)
      for (final song in rotated) song['ytid']: taste.score(song),
  };
  final ranked = useTaste
      ? ([...rotated.indexed]..sort((a, b) {
          final earlier = previous.contains(a.$2['ytid']);
          final later = previous.contains(b.$2['ytid']);
          if (earlier != later) return earlier ? 1 : -1;
          final comparison = scores[b.$2['ytid']]!.compareTo(
            scores[a.$2['ytid']]!,
          );
          return comparison == 0 ? a.$1.compareTo(b.$1) : comparison;
        }))
      : <(int, Map)>[];
  final queue = <Map>[];
  final seen = <Object?>{};
  void push(Map song) {
    if (seen.add(song['ytid'])) queue.add(song);
  }

  if (fresh.isEmpty) push(rotated.first);
  final rankedFresh = ranked
      .where((s) => !previous.contains(s.$2['ytid']))
      .iterator;
  for (final (index, song) in fresh.indexed) {
    if (index % 3 == 1 && rankedFresh.moveNext()) push(rankedFresh.current.$2);
    push(song);
  }
  for (final item in ranked) {
    push(item.$2);
  }
  for (final song in rotated) {
    push(song);
  }
  return limit == null ? queue : queue.take(limit).toList();
}

/// Keep real performer identities unique and move the ones not previously
/// featured up front, even if the provider repeats an album in several songs.
List<(String, Map)> rankDiscoveryArtists(
  Iterable<Map> songs, {
  Set<String> previous = const {},
}) {
  final credited = <String, (String, Map)>{};
  for (final song in songs) {
    for (final artist in homeArtistsOf(song)) {
      final key = homeArtistKey(artist);
      if (key.isEmpty ||
          key.contains('variousartists') ||
          key.contains('unknownartist'))
        continue;
      credited.putIfAbsent(key, () => (artist, song));
    }
  }
  return [
    for (final entry in credited.entries)
      if (!previous.contains(entry.key)) entry.value,
    for (final entry in credited.entries)
      if (previous.contains(entry.key)) entry.value,
  ].take(9).toList(growable: false);
}

/// Rank this edition's already-vetted new IDs, retaining provider relevance
/// for ties and exploration. The caller never supplies a prior edition.
List<Map> rankFreshHomeSongs(
  Iterable<Map> items,
  HomeTaste taste, {
  int? limit,
  bool useTaste = true,
}) {
  final unique = <String, Map>{};
  for (final song in items) {
    final id = song['ytid'];
    if (id is String && id.isNotEmpty) unique.putIfAbsent(id, () => song);
  }
  final songs = unique.values.toList(growable: false);
  if (!useTaste || songs.length < 2) {
    return limit == null ? songs : songs.take(limit).toList(growable: false);
  }
  final ranked =
      [
        for (final (index, song) in songs.indexed)
          (index: index, song: song, score: taste.score(song)),
      ]..sort((a, b) {
        final score = b.score.compareTo(a.score);
        if (score != 0) return score;
        final official = musicOfficialPriority(b.song)
            .compareTo(musicOfficialPriority(a.song));
        return official == 0 ? a.index.compareTo(b.index) : official;
      });
  final seen = <String>{};
  final output = <Map>[];
  final discovered = songs.iterator;
  for (final row in ranked) {
    if ((output.length + 1) % 4 == 0) {
      while (discovered.moveNext()) {
        final item = discovered.current;
        if (seen.add(item['ytid'] as String)) {
          output.add(item);
          break;
        }
      }
    }
    if (seen.add(row.song['ytid'] as String)) output.add(row.song);
    if (limit != null && output.length >= limit) break;
  }
  return limit == null ? output : output.take(limit).toList(growable: false);
}

/// Pick unique candidates from provider pools with a 60/25/15 cadence.
List<T> mixHomeCandidates<T>(
  Iterable<T> candidates,
  Map Function(T) songOf,
  List<HomeCategory> preferences,
  int limit,
) {
  if (preferences.isEmpty)
    return candidates.take(limit).toList(growable: false);
  final buckets = List.generate(3, (_) => <T>[]);
  for (final item in candidates) {
    final song = songOf(item);
    final source = song['homeSourceCategory'];
    final index = preferences.indexWhere(
      (category) =>
          source == category.name ||
          (source == null &&
              (category.isLanguage
                  ? homeSongLanguages(song).contains(category.languageCode)
                  : homeSongMoods(song).contains(category.name))),
    );
    buckets[index < 0
            ? 2
            : index == 0
            ? 0
            : 1]
        .add(item);
  }
  const cadence = [0, 0, 1, 0, 2, 0, 1, 0, 0, 1, 0, 2, 0, 0, 1, 0, 2, 0, 1, 0];
  final positions = [0, 0, 0];
  final result = <T>[];
  while (result.length < limit) {
    final wanted = cadence[result.length % cadence.length];
    final group = [
      wanted,
      0,
      1,
      2,
    ].firstWhere((i) => positions[i] < buckets[i].length, orElse: () => -1);
    if (group < 0) break;
    result.add(buckets[group][positions[group]++]);
  }
  return result;
}
