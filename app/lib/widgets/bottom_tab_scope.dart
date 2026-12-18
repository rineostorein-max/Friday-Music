import 'package:material_ui/material_ui.dart';

/// Scroll positions stay with their branch while the indexed shell swaps tabs.
class BottomTabScrolls {
  final _controllers = <int, ScrollController>{};

  void register(int branch, ScrollController controller) {
    _controllers[branch] = controller;
  }

  void unregister(int branch, ScrollController controller) {
    if (identical(_controllers[branch], controller)) {
      _controllers.remove(branch);
    }
  }

  Future<void> scrollToTop(int branch, {bool disableAnimations = false}) async {
    final controller = _controllers[branch];
    if (controller == null || controller.positions.length != 1) return;
    final position = controller.position;
    if (!position.hasPixels ||
        !position.hasContentDimensions ||
        position.extentBefore <= 0.5) {
      return;
    }

    if (disableAnimations) {
      position.jumpTo(position.minScrollExtent);
    } else {
      await position.animateTo(
        position.minScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }
}

class BottomTabScope extends InheritedWidget {
  const BottomTabScope({
    required this.activeBranch,
    required this.scrolls,
    required super.child,
    super.key,
  });

  final int activeBranch;
  final BottomTabScrolls scrolls;

  static BottomTabScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BottomTabScope>();

  @override
  bool updateShouldNotify(BottomTabScope oldWidget) =>
      activeBranch != oldWidget.activeBranch || scrolls != oldWidget.scrolls;
}
