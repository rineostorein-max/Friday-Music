import 'package:material_ui/material_ui.dart';

/// One short sweep, then a stationary placeholder. Never keeps a ticker
/// running for each visible thumbnail on a slow or unavailable connection.
class FridayArtworkShimmer extends StatelessWidget {
  const FridayArtworkShimmer({
    super.key,
    this.borderRadius = 0,
    this.animate = true,
  });

  final double borderRadius;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final base = colors.surfaceContainerHighest;
    final background = BoxDecoration(
      color: base,
      borderRadius: BorderRadius.circular(borderRadius),
    );
    if (!animate || MediaQuery.disableAnimationsOf(context)) {
      return DecoratedBox(decoration: background);
    }
    final highlight = Color.alphaBlend(
      colors.onSurface.withValues(alpha: 0.09),
      base,
    );
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: -2, end: 2),
        duration: const Duration(milliseconds: 750),
        builder: (_, position, _) {
          if (position >= 2) return DecoratedBox(decoration: background);
          return DecoratedBox(
            decoration: background.copyWith(
              gradient: LinearGradient(
                begin: Alignment(position - 0.7, 0),
                end: Alignment(position + 0.7, 0),
                colors: [base, highlight, base],
              ),
            ),
          );
        },
      ),
    );
  }
}
