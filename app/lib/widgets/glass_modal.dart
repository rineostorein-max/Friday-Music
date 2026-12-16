import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:musify/widgets/liquid_glass.dart';

const _radius = 28.0;

/// Blur only the route beneath a popup. The dialog itself remains sharp and
/// the framework's modal barrier still manages scrim taps and accessibility.
Widget _frostedBarrier(Widget barrier, bool highContrast) => highContrast
    ? barrier
    : ClipRect(
        key: const ValueKey('friday-glass-modal-backdrop'),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: barrier,
        ),
      );

class _GlassDialogRoute<T> extends DialogRoute<T> {
  _GlassDialogRoute({
    required super.context,
    required super.builder,
    required super.themes,
    required super.barrierDismissible,
    required super.barrierColor,
    required super.useSafeArea,
    required this.highContrast,
  });

  final bool highContrast;

  @override
  Widget buildModalBarrier() =>
      _frostedBarrier(super.buildModalBarrier(), highContrast);
}

class _GlassSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _GlassSheetRoute({
    required super.builder,
    required super.isScrollControlled,
    required super.capturedThemes,
    required super.barrierLabel,
    required super.barrierOnTapHint,
    required super.modalBarrierColor,
    required super.backgroundColor,
    required super.useSafeArea,
    super.showDragHandle,
    required this.highContrast,
  }) : super(elevation: 0, shape: const RoundedRectangleBorder());

  final bool highContrast;

  @override
  Widget buildModalBarrier() =>
      _frostedBarrier(super.buildModalBarrier(), highContrast);
}

Color _scrim(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Colors.black45
    : Colors.black26;

Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useSafeArea = true,
  bool useRootNavigator = true,
  Color? barrierColor,
}) {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  return navigator.push(
    _GlassDialogRoute<T>(
      context: context,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      barrierDismissible: barrierDismissible,
      barrierColor: barrierColor ?? _scrim(context),
      useSafeArea: useSafeArea,
      highContrast: MediaQuery.highContrastOf(context),
      builder: (context) {
        final theme = Theme.of(context);
        final contrast = MediaQuery.highContrastOf(context);
        return Theme(
          data: theme.copyWith(
            dialogTheme: theme.dialogTheme.copyWith(
              backgroundColor: glassOverlayColor(
                theme.colorScheme,
                opaque: contrast,
              ),
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(_radius),
                side: glassOutline(theme.colorScheme, strong: true),
              ),
            ),
          ),
          child: Builder(builder: builder),
        );
      },
    ),
  );
}

Future<T?> showGlassBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool useRootNavigator = false,
  bool? showDragHandle,
}) {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final l10n = MaterialLocalizations.of(context);
  return navigator.push(
    _GlassSheetRoute<T>(
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      showDragHandle: showDragHandle,
      barrierLabel: l10n.scrimLabel,
      barrierOnTapHint: l10n.scrimOnTapHint(l10n.bottomSheetLabel),
      modalBarrierColor: _scrim(context),
      backgroundColor: Colors.transparent,
      highContrast: MediaQuery.highContrastOf(context),
      // Existing custom pickers already paint their own glass panel.
      builder: backgroundColor == Colors.transparent
          ? builder
          : (context) => LiquidGlass(
              radius: _radius,
              dense: true,
              child: builder(context),
            ),
    ),
  );
}
