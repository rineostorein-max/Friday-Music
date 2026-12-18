const fridayTonalPresets = <String, String>{
  'fridayStudio': 'Friday Studio',
  'vocalFocus': 'Vocal Focus',
  'deepBass': 'Deep Bass',
  'nightListening': 'Night Listening',
};

/// Use actual band centers, since Android devices expose different EQ bands.
double fridayPresetGain(String preset, double hz) => switch (preset) {
  'fridayStudio' => hz < 120 ? 0.5 : (hz > 7000 ? 0.5 : 0),
  'vocalFocus' => hz < 250 ? -2 : (hz < 4500 ? 2.5 : 0),
  'deepBass' => hz < 120 ? 4 : (hz < 350 ? 1.5 : 0),
  'nightListening' => hz < 250 ? -2.5 : (hz > 4500 ? -2 : 0.5),
  _ => 0,
};
