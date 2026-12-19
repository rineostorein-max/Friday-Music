import 'package:material_ui/material_ui.dart';
import 'package:musify/widgets/liquid_glass.dart';

/// A shared introduction for the four main surfaces. The gradient and icon
/// are painted once; no blur, artwork request, or animation is needed.
class FridayEditorialHeader extends StatelessWidget {
  const FridayEditorialHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String eyebrow;
  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LiquidGlass(
      radius: 28,
      selected: true,
      selectedTint: colors.tertiary,
      dense: true,
      padding: const EdgeInsetsDirectional.fromSTEB(20, 19, 16, 21),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eyebrow,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    letterSpacing: 1.8,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 7),
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w800,
                      height: 1.08,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  description,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurface,
                    height: 1.38,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ExcludeSemantics(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.tertiaryContainer,
                borderRadius: BorderRadius.circular(18),
              ),
              child: SizedBox.square(
                dimension: 46,
                child: Icon(icon, color: colors.onTertiaryContainer),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
