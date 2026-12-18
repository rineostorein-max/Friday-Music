import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Accept a deliberate drag even when the user lets go slowly.
class PlayerVerticalSwipe extends StatefulWidget {
  const PlayerVerticalSwipe({
    required this.up,
    required this.onSwipe,
    required this.child,
    this.onTap,
    this.onTapDown,
    this.onTapUp,
    this.onTapCancel,
    super.key,
  });

  final bool up;
  final VoidCallback onSwipe;
  final Widget child;
  final VoidCallback? onTap, onTapCancel;
  final GestureTapDownCallback? onTapDown;
  final GestureTapUpCallback? onTapUp;

  static const distance = 38.0;

  @override
  State<PlayerVerticalSwipe> createState() => _PlayerVerticalSwipeState();
}

class _PlayerVerticalSwipeState extends State<PlayerVerticalSwipe> {
  double _dy = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    dragStartBehavior: DragStartBehavior.down,
    onTap: widget.onTap,
    onTapDown: widget.onTapDown,
    onTapUp: widget.onTapUp,
    onTapCancel: widget.onTapCancel,
    onVerticalDragStart: (_) => _dy = 0,
    onVerticalDragUpdate: (details) => _dy += details.primaryDelta ?? 0,
    onVerticalDragCancel: () => _dy = 0,
    onVerticalDragEnd: (details) {
      final direction = widget.up ? -1 : 1;
      final travel = _dy * direction;
      final speed = (details.primaryVelocity ?? 0) * direction;
      _dy = 0;
      if (travel >= PlayerVerticalSwipe.distance ||
          (travel >= 12 && speed >= 350)) {
        widget.onSwipe();
      }
    },
    child: widget.child,
  );
}
