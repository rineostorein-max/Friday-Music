import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// In-app attribution mark, not an external verification or endorsement.
class DeveloperCreditBadge extends StatelessWidget {
  const DeveloperCreditBadge({required this.gold, this.size = 20, super.key});

  final bool gold;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _CreditSealPainter(gold));
}

class _CreditSealPainter extends CustomPainter {
  const _CreditSealPainter(this.gold);

  final bool gold;

  Path _seal(Offset center, double radius, {double offsetY = 0}) {
    final path = Path();
    for (var i = 0; i <= 144; i++) {
      final angle = math.pi * 2 * i / 144 - math.pi / 2;
      final edge = radius * (0.936 + 0.064 * math.cos(12 * angle));
      final x = center.dx + edge * math.cos(angle);
      final y = center.dy + edge * math.sin(angle) + offsetY;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide;
    final center = size.center(Offset.zero);
    final radius = unit * .45;
    final bounds = Rect.fromCircle(center: center, radius: radius);
    final outline = _seal(center, radius);
    final rim = gold
        ? const [Color(0xfffff9d9), Color(0xffd0b649), Color(0xff746014)]
        : const [Color(0xffb0e4ff), Color(0xff287fde), Color(0xff104383)];
    final face = gold
        ? const [
            Color(0xfffff0a0),
            Color(0xfff6dc67),
            Color(0xffd9bc42),
            Color(0xffa58b28),
          ]
        : const [
            Color(0xff83d0ff),
            Color(0xff349afa),
            Color(0xff1876d8),
            Color(0xff1556b0),
          ];
    canvas.drawPath(
      _seal(center, radius, offsetY: unit * .035),
      Paint()..color = const Color(0x40000000),
    );
    canvas.drawPath(
      outline,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: rim,
        ).createShader(bounds),
    );
    canvas.drawPath(
      _seal(center, radius * .90),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: face,
          stops: const [0, .34, .68, 1],
        ).createShader(bounds),
    );

    Path tick(double dy) => Path()
      ..moveTo(center.dx - unit * .17, center.dy + unit * .005 + dy)
      ..lineTo(center.dx - unit * .047, center.dy + unit * .13 + dy)
      ..lineTo(center.dx + unit * .195, center.dy - unit * .12 + dy);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = unit * .087
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      tick(unit * .014),
      line..color = gold ? const Color(0x88634f10) : const Color(0x88203d6b),
    );
    canvas.drawPath(tick(0), line..color = const Color(0xfffffdf4));
  }

  @override
  bool shouldRepaint(_CreditSealPainter oldDelegate) =>
      oldDelegate.gold != gold;
}
