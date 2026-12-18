import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

/// Controls the audio playback rate, not the lyrics' timing offset.
class PlaybackSpeedControl extends StatelessWidget {
  const PlaybackSpeedControl({required this.handler, super.key});

  final AudioHandler handler;
  static const _rates = [1.0, 1.25, 1.5, 1.75, 2.0];

  static String _label(double rate) {
    final value = rate.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    return '$value×';
  }

  Future<void> _setSpeed(BuildContext context, double rate) async {
    try {
      await handler.setSpeed(rate);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Could not change playback speed')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<PlaybackState>(
    stream: handler.playbackState,
    initialData: handler.playbackState.value,
    builder: (context, snapshot) {
      final speed = snapshot.requireData.speed;
      return PopupMenuButton<double>(
        tooltip: 'Playback speed',
        initialValue: speed,
        onSelected: (rate) => _setSpeed(context, rate),
        itemBuilder: (context) => [
          for (final rate in _rates)
            PopupMenuItem(value: rate, child: Text(_label(rate))),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.speed_rounded, size: 18),
              const SizedBox(width: 8),
              Text('Playback speed ${_label(speed)}'),
              const Icon(Icons.arrow_drop_down_rounded),
            ],
          ),
        ),
      );
    },
  );
}
