import 'package:musify/services/home_discovery_policy.dart';

/// A single listening signal. A style can never rank or fetch on its own.
typedef FridayTastePair = ({HomeCategory primaryLanguage, HomeCategory? style});

final _mappila = RegExp(
  r'mappila(?:ppattu|pattu|\s+(?:song|paattu|pattu))?|മാപ്പിള(?:പ്പാട്ട്|പാട്ട്)?',
  caseSensitive: false,
);
final _arabic = RegExp(r'\barabic\b', caseSensitive: false);
final _subtitle = RegExp(
  r'\b(?:arabic|malayalam|hindi|tamil|telugu|kannada|english)\s+'
  r'(?:subtitles?|subtitled|translation|translated lyrics|captions?|meaning)\b',
  caseSensitive: false,
);
final _islamic = RegExp(
  r'\b(?:islamic|nasheeds?|naat|hamd)\b|ഇസ്ലാമിക്',
  caseSensitive: false,
);
final _rap = RegExp(r'\b(?:rap|hip[ -]?hop)\b|റാപ്പ്', caseSensitive: false);
final _knownMalayalamRap = RegExp(
  r'\b(?:vedan|dabzee|fejo|thirumali|street academics|hanumankind)\b',
  caseSensitive: false,
);
final _malayalamRapCredit = RegExp(
  r'\b(?:vedan|dabzee|fejo|thirumali|street academics)\b',
  caseSensitive: false,
);

FridayTastePair? parseFridayTastePair(String text) =>
    _parse(text.replaceAll(_subtitle, ' '));

FridayTastePair? _parse(String evidence, {HomeCategory? verifiedLanguage}) {
  final malayalamFusion =
      _mappila.hasMatch(evidence) ||
      (_arabic.hasMatch(evidence) &&
          homeHasLanguage(HomeCategory.malayalam, evidence));
  final found = [
    for (final category in HomeCategory.values)
      if (category.isLanguage && homeHasLanguage(category, evidence)) category,
  ];
  final language =
      malayalamFusion &&
          (verifiedLanguage == null ||
              verifiedLanguage == HomeCategory.malayalam)
      ? HomeCategory.malayalam
      : verifiedLanguage ??
            (found.length == 1
                ? found.single
                : found.isEmpty && _malayalamRapCredit.hasMatch(evidence)
                ? HomeCategory.malayalam
                : null);
  if (language == null) return null;
  final moods = homeSongMoods({'title': evidence});
  final style = malayalamFusion || _islamic.hasMatch(evidence)
      ? HomeCategory.islamic
      : _rap.hasMatch(evidence) ||
            (language == HomeCategory.malayalam &&
                _knownMalayalamRap.hasMatch(evidence))
      ? HomeCategory.hipHop
      : HomeCategory.values
            .where(
              (category) =>
                  !category.isLanguage && moods.contains(category.name),
            )
            .firstOrNull;
  return (primaryLanguage: language, style: style);
}

/// The clicked track must supply its own language/style evidence. Search text
/// may describe a competing intent, never convert a foreign track into a match.
FridayTastePair? fridayPairFromTrack(Map song, {bool trustVerified = true}) {
  final checkedLanguage = trustVerified
      ? HomeCategory.values
            .where(
              (c) =>
                  c.isLanguage && c.languageCode == song['fridayTrackLanguage'],
            )
            .firstOrNull
      : null;
  final checkedStyle = HomeCategory.values
      .where(
        (c) =>
            !c.isLanguage &&
            c != HomeCategory.trending &&
            c.name == song['fridayTrackStyle'],
      )
      .firstOrNull;
  if (checkedLanguage != null) {
    return (primaryLanguage: checkedLanguage, style: checkedStyle);
  }
  final channels = song['catalogChannels'];
  final core = [
    song['catalogTitle'] ?? song['title'],
    song['artist'],
    song['movie'],
    song['genre'],
  ].whereType<String>().join(' ').replaceAll(_subtitle, ' ');
  final evidence = [
    core,
    song['catalogCredits'],
    if (channels is List) ...channels.whereType<String>(),
  ].whereType<String>().join(' ').replaceAll(_subtitle, ' ');
  final direct = _parse(core);
  final combined = _parse(evidence);
  // Multi-language promo/translation credits must not override the actual
  // recording's identified language or a definite style in its own metadata.
  final original = direct == null
      ? combined
      : direct.style == null &&
            combined?.primaryLanguage == direct.primaryLanguage
      ? combined
      : direct;
  if (original != null || !trustVerified) return original;
  // Older entries could have a verified language, but their standalone mood
  // was sometimes copied from search text. Do not migrate that mood.
  final legacy = HomeCategory.values
      .where((c) => c.isLanguage && c.languageCode == song['homeLanguage'])
      .firstOrNull;
  return legacy == null ? null : _parse(evidence, verifiedLanguage: legacy);
}

Map<String, dynamic> withFridayTrackPair(
  Map<String, dynamic> song, {
  String originalEvidence = '',
  String query = '',
}) {
  final actual = fridayPairFromTrack({
    ...song,
    'catalogCredits': [
      song['catalogCredits'],
      originalEvidence,
    ].whereType<String>().join(' '),
  }, trustVerified: false);
  if (actual != null) {
    final intent = parseFridayTastePair(query);
    final agrees =
        intent?.primaryLanguage == actual.primaryLanguage &&
        intent?.style == actual.style;
    // Persist verified facts, with exact matching compound context kept whole.
    final pair = agrees ? intent! : actual;
    song['fridayTrackLanguage'] = pair.primaryLanguage.languageCode;
    song['fridayTrackStyle'] = pair.style?.name ?? '';
  }
  return song;
}

String fridayPairKey(FridayTastePair pair) =>
    '${pair.primaryLanguage.languageCode}|${pair.style?.name ?? ''}';

FridayTastePair? fridayPairFromKey(String key) {
  final parts = key.split('|');
  if (parts.length != 2) return null;
  final language = HomeCategory.values
      .where((c) => c.isLanguage && c.languageCode == parts.first)
      .firstOrNull;
  final style = HomeCategory.values
      .where(
        (c) =>
            !c.isLanguage && c != HomeCategory.trending && c.name == parts.last,
      )
      .firstOrNull;
  if (language == null || (parts.last.isNotEmpty && style == null)) return null;
  return (primaryLanguage: language, style: style);
}

bool fridayTrackMatchesPair(Map song, FridayTastePair pair) {
  final actual = fridayPairFromTrack(song);
  return actual != null &&
      actual.primaryLanguage == pair.primaryLanguage &&
      (pair.style == null || actual.style == pair.style);
}

/// Each refresh rotates genuine provider queries rather than injecting a
/// random salt or falling back to a different language or to a genre alone.
Map<String, FridayTastePair> fridayPairQueries(
  List<FridayTastePair> pairs,
  int edition, {
  int? year,
}) {
  const editions = [
    'latest',
    'independent',
    'new releases',
    'underrated',
    'popular',
    'new artists',
    'recent',
    'original',
  ];
  final first = edition % editions.length;
  final rotated = [...editions.skip(first), ...editions.take(first)];
  final currentYear = year ?? DateTime.now().year;
  return {
    for (final modifier in [
      ...rotated,
      for (var offset = 0; offset < 8; offset++)
        '${currentYear - ((offset + edition) % 12)}',
    ])
      for (final pair in pairs)
        '${pair.primaryLanguage.label} ${switch (pair.style) {
              HomeCategory.hipHop => 'rap hip hop ',
              HomeCategory.islamic when pair.primaryLanguage == HomeCategory.malayalam => 'Mappila Islamic Malayalam ',
              HomeCategory.islamic => 'Islamic nasheed ',
              final style? => '${style.label.replaceAll(' / ', ' ')} ',
              null => '',
            }}$modifier songs':
            pair,
  };
}
