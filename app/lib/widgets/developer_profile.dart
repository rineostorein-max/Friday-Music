import 'package:material_ui/material_ui.dart';
import 'package:musify/constants/app_brand.dart';
import 'package:musify/constants/version.dart';
import 'package:musify/services/friday_website_updates.dart';
import 'package:musify/widgets/developer_credit_badge.dart';
import 'package:musify/widgets/glass_modal.dart';
import 'package:musify/widgets/liquid_glass.dart';

/// The same public identity and version are shown in Settings and Home.
class LokifyDeveloperProfile extends StatelessWidget {
  const LokifyDeveloperProfile({
    super.key,
    this.onClose,
    this.showCredits = false,
  });

  /// Home places its close control beside the title instead of reserving
  /// another full row. The Settings profile keeps its original spacing.
  final VoidCallback? onClose;
  final bool showCredits;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final close = onClose;
    final title = Text(
      appDisplayName,
      textAlign: TextAlign.center,
      style: theme.textTheme.displaySmall?.copyWith(
        color: theme.colorScheme.primary,
        fontFamily: 'paytoneOne',
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (close == null) ...[
          const SizedBox(height: 16),
          title,
        ] else
          Stack(
            alignment: Alignment.topCenter,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 48),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: FittedBox(fit: BoxFit.scaleDown, child: title),
                  ),
                ),
              ),
              PositionedDirectional(
                end: 0,
                top: 0,
                child: IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: close,
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ],
          ),
        SizedBox(height: close == null ? 8 : 4),
        const Text('Version $appVersion', textAlign: TextAlign.center),
        SizedBox(height: close == null ? 20 : 12),
        Builder(
          builder: (context) {
            final info = ListTile(
              title: Text('Abdul Samad', style: theme.textTheme.titleMedium),
              subtitle: Text(
                showCredits ? 'Friday App Developer' : 'Developer',
              ),
              trailing: const Tooltip(
                message: '$appDisplayName developer',
                child: DeveloperCreditBadge(gold: false, size: 29),
              ),
            );
            return showCredits
                ? LiquidGlass(
                    key: const ValueKey('developer-name-glass'),
                    radius: 20,
                    child: info,
                  )
                : Card(child: info);
          },
        ),
      ],
    );
  }
}

class HomeDeveloperButton extends StatelessWidget {
  const HomeDeveloperButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Developer information',
    icon: const Icon(Icons.help_outline_rounded),
    onPressed: () async {
      await showGlassDialog<void>(
        context: context,
        barrierColor: Colors.black26,
        builder: (context) => Dialog(
          key: const ValueKey('home-developer-dialog'),
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            child: LokifyDeveloperProfile(
              onClose: () => Navigator.of(context).pop(),
            ),
          ),
        ),
      );
    },
  );
}

/// The bell stays available after dismissing the startup dialog.
class HomeUpdateButton extends StatelessWidget {
  const HomeUpdateButton({super.key, this.fallback = const SizedBox.shrink()});

  final Widget fallback;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: fridayPendingUpdate,
    builder: (context, release, _) {
      if (release == null) return fallback;
      return IconButton(
        tooltip: 'Update available',
        onPressed: () => showFridayWebsiteUpdateDialog(context, release),
        icon: const Stack(
          clipBehavior: Clip.none,
          children: [
            Icon(Icons.notifications_none_rounded),
            PositionedDirectional(
              top: 0,
              end: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xff36d477),
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(dimension: 7),
              ),
            ),
          ],
        ),
      );
    },
  );
}
