import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:musify/widgets/glass_modal.dart';
import 'package:musify/widgets/liquid_glass.dart';

/// A modal picker: the close button, scrim, drag and system Back all cancel,
/// and a selection dismisses the route with exactly one result.
Future<T?> showLokifySettingsPicker<T>(
  BuildContext context, {
  required String title,
  required IndexedWidgetBuilder itemBuilder,
  required int itemCount,
  required bool desktop,
}) {
  Widget content(BuildContext pickerContext) {
    final availableSize = MediaQuery.sizeOf(pickerContext);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: math.min(460, availableSize.height * .64),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SettingsPickerHeader(title: title),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                primary: false,
                padding: const EdgeInsets.only(bottom: 8),
                itemCount: itemCount,
                itemBuilder: itemBuilder,
              ),
            ),
          ],
        ),
      ),
    );
  }

  if (desktop) {
    return showGlassDialog<T>(
      context: context,
      builder: (pickerContext) => Dialog(
        backgroundColor: Colors.transparent,
        child: LiquidGlass(
          dense: true,
          child: SizedBox(width: 420, child: content(pickerContext)),
        ),
      ),
    );
  }
  return showGlassBottomSheet<T>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (pickerContext) => LiquidGlass(
      dense: true,
      radius: 24,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(
            height: 4,
            width: 32,
            decoration: BoxDecoration(
              color: Theme.of(pickerContext).colorScheme.outlineVariant,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 2),
          content(pickerContext),
        ],
      ),
    ),
  );
}

class SettingsPickerHeader extends StatelessWidget {
  const SettingsPickerHeader({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: 48),
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        IconButton(
          key: const ValueKey('lokify-settings-picker-close'),
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
