import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

Color glassOverlayColor(ColorScheme colors, {bool opaque = false}) {
  final dark = colors.brightness == Brightness.dark;
  return Color.alphaBlend(
    colors.primary.withValues(alpha: dark ? .08 : .035),
    colors.surfaceContainerHigh,
  ).withValues(alpha: opaque ? 1 : (dark ? .86 : .89));
}

BorderSide glassOutline(ColorScheme colors, {bool strong = false}) {
  final dark = colors.brightness == Brightness.dark;
  return BorderSide(
    color: (dark ? Colors.white : colors.outline).withValues(
      alpha: dark ? (strong ? .36 : .23) : (strong ? .37 : .28),
    ),
    width: .8,
  );
}

/// Shared page chrome, kept separate from the transparent page backdrop.
class GlassHeaderSurface extends StatelessWidget {
  const GlassHeaderSurface({super.key});

  @override
  Widget build(BuildContext context) => const LiquidGlass(
    radius: 0,
    dense: true,
    frosted: true,
    child: SizedBox.expand(),
  );
}

class GlassAppBar extends AppBar {
  GlassAppBar({
    super.key,
    super.title,
    super.leading,
    super.actions,
    bool prominent = false,
  }) : super(
         toolbarHeight: prominent ? 66 : null,
         backgroundColor: Colors.transparent,
         surfaceTintColor: Colors.transparent,
         flexibleSpace: const GlassHeaderSurface(),
         centerTitle: false,
         titleSpacing: 16,
       );
}

/// Low-cost layered glass: a translucent body and a directional highlight.
BoxDecoration liquidGlassDecoration(
  ColorScheme colors, {
  double radius = 26,
  bool selected = false,
  Color? selectedTint,
  bool dense = false,
  bool shadow = false,
}) {
  final dark = colors.brightness == Brightness.dark;
  final oled = dark && colors.surface == Colors.black;
  final tint = selected
      ? (selectedTint ?? colors.primary)
      : oled
      ? Color.lerp(Colors.white, colors.primary, .22)!
      : Colors.white;
  final top = Color.alphaBlend(
    tint.withValues(alpha: selected ? .22 : (dark ? (oled ? .14 : .10) : .61)),
    colors.surfaceContainerHigh.withValues(alpha: dense ? .94 : .66),
  );
  final bottom = Color.alphaBlend(
    (selected && selectedTint != null
            ? selectedTint
            : (dark ? Colors.black : colors.primary))
        .withValues(alpha: dark ? .07 : .05),
    colors.surfaceContainerLow.withValues(alpha: dense ? .93 : .73),
  );
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      stops: const [0, .45, 1],
      colors: [top, Color.lerp(top, bottom, .72)!, bottom],
    ),
    border: Border.fromBorderSide(
      selected
          ? BorderSide(
              color: tint.withValues(alpha: dark ? .52 : .39),
              width: .8,
            )
          : glassOutline(colors, strong: dense || oled),
    ),
    boxShadow: shadow
        ? [
            BoxShadow(
              color: colors.shadow.withValues(alpha: dark ? .26 : .12),
              blurRadius: 22,
              offset: const Offset(0, 7),
            ),
          ]
        : null,
  );
}

/// Use blur only on the small, persistent chrome. Content cards use paint
/// instead of a filter so scrolling a long catalog doesn't multiply GPU work.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.radius = 26,
    this.selected = false,
    this.selectedTint,
    this.frosted = false,
    this.dense = false,
    this.shadow = false,
    this.padding,
  });

  final Widget child;
  final double radius;
  final bool selected, frosted, dense, shadow;
  final EdgeInsetsGeometry? padding;
  final Color? selectedTint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final decoration = liquidGlassDecoration(
      scheme,
      radius: radius,
      selected: selected,
      selectedTint: selectedTint,
      dense: dense || highContrast,
      shadow: shadow,
    );
    Widget body = Material(
      type: MaterialType.transparency,
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );
    body = DecoratedBox(
      decoration: decoration.copyWith(boxShadow: const []),
      child: body,
    );
    if (frosted && !highContrast) {
      body = BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 9, sigmaY: 9),
        child: body,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: decoration.boxShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Material(type: MaterialType.transparency, child: body),
      ),
    );
  }
}
