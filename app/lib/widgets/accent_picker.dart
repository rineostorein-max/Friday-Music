import 'package:material_ui/material_ui.dart';
import 'package:musify/constants/app_brand.dart';
import 'package:musify/services/settings_manager.dart' show defaultLokifyAccent;
import 'package:musify/widgets/glass_modal.dart';
import 'package:musify/widgets/liquid_glass.dart';
import 'package:musify/widgets/settings_picker.dart';

Future<Color?> showLokifyAccentPicker(
  BuildContext context, {
  required List<Color> choices,
  required Color selected,
  required String title,
  required bool desktop,
  Color defaultColor = defaultLokifyAccent,
}) {
  Widget panel(BuildContext pickerContext) => LiquidGlass(
    radius: 27,
    dense: true,
    padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 525),
      child: Column(
        key: const ValueKey('lokify-accent-picker'),
        mainAxisSize: MainAxisSize.min,
        children: [
          SettingsPickerHeader(title: title),
          const SizedBox(height: 8),
          Flexible(
            child: CustomScrollView(
              shrinkWrap: true,
              primary: false,
              slivers: [
                SliverToBoxAdapter(
                  child: LiquidGlass(
                    radius: 15,
                    padding: const EdgeInsets.fromLTRB(12, 5, 7, 5),
                    child: Row(
                      children: [
                        _AccentDot(
                          color: defaultColor,
                          selected: _sameShade(defaultColor, selected),
                        ),
                        const SizedBox(width: 9),
                        const Expanded(child: Text(appDisplayName)),
                        FilledButton(
                          key: const ValueKey('accent-default'),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xff075dbd),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: () =>
                              Navigator.of(pickerContext).pop(defaultColor),
                          child: const Text('Default'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 12)),
                SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: desktop ? 8 : 5,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: choices.length,
                  itemBuilder: (context, index) {
                    final color = choices[index];
                    return Semantics(
                      button: true,
                      selected: _sameShade(color, selected),
                      label: 'Color ${index + 1}',
                      child: InkWell(
                        key: ValueKey('accent-option-$index'),
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.of(pickerContext).pop(color),
                        child: _AccentDot(
                          color: color,
                          selected: _sameShade(color, selected),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  if (desktop) {
    return showGlassDialog<Color>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 470),
          child: panel(context),
        ),
      ),
    );
  }
  return showGlassBottomSheet<Color>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .68,
        ),
        child: panel(context),
      ),
    ),
  );
}

bool _sameShade(Color a, Color b) => a.toARGB32() == b.toARGB32();

class _AccentDot extends StatelessWidget {
  const _AccentDot({required this.color, required this.selected});

  final Color color;
  final bool selected;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 24,
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: Border.all(
          color: selected
              ? Theme.of(context).colorScheme.onSurface
              : Colors.white38,
          width: selected ? 2.2 : .8,
        ),
      ),
      child: selected
          ? Center(
              child: Icon(
                Icons.check_rounded,
                size: 17,
                color: color.computeLuminance() > .179
                    ? Colors.black
                    : Colors.white,
              ),
            )
          : null,
    ),
  );
}
