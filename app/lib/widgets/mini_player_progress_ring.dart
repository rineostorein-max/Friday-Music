import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:musify/models/position_data.dart';

double miniPlayerProgress(
  PositionData data, {
  Duration? fallbackDuration,
  bool completed = false,
}) {
  if (completed) return 1;
  final duration = data.duration > Duration.zero
      ? data.duration
      : fallbackDuration ?? Duration.zero;
  if (duration <= Duration.zero) return 0;
  return (data.position.inMicroseconds / duration.inMicroseconds).clamp(0, 1);
}

class MiniPlayerProgressRing extends StatelessWidget {
  const MiniPlayerProgressRing({
    required this.size,
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    super.key,
  });

  final double size;
  final double progress;
  final Color trackColor;
  final Color progressColor;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      size: Size.square(size),
      painter: MiniPlayerProgressPainter(
        progress: progress,
        trackColor: trackColor,
        progressColor: progressColor,
      ),
    ),
  );
}

/// Flutter equivalent of an SVG dashoffset ring: only the painted arc length
/// changes, starting from 12 o'clock and moving clockwise.
class MiniPlayerProgressPainter extends CustomPainter {
  const MiniPlayerProgressPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
  });

  static const double _stroke = 2.5;

  final double progress;
  final Color trackColor;
  final Color progressColor;

  Paint _ink(Color color) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = _stroke
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - _stroke) / 2;
    if (radius <= 0) return;
    canvas.drawCircle(center, radius, _ink(trackColor));
    if (progress >= 1) {
      canvas.drawCircle(center, radius, _ink(progressColor));
    } else if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        math.pi * 2 * progress,
        false,
        _ink(progressColor),
      );
    }
  }

  @override
  bool shouldRepaint(MiniPlayerProgressPainter old) =>
      old.progress != progress ||
      old.trackColor != trackColor ||
      old.progressColor != progressColor;
}
