import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:material_ui/material_ui.dart';

/// The hero card and floating mini player use the same filled play/pause glyphs.
class LokifyHeroPlaybackIcon extends StatelessWidget {
  const LokifyHeroPlaybackIcon({super.key, required this.playing});

  final bool playing;

  @override
  Widget build(BuildContext context) => Icon(
    playing ? FluentIcons.pause_16_filled : FluentIcons.play_16_filled,
    color: const Color(0xff171521),
    size: 27,
  );
}
