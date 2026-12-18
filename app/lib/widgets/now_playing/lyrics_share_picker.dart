import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/widgets/glass_modal.dart';

Future<String?> showLyricsSharePicker(
  BuildContext context, {
  required String lyrics,
  required String credit,
}) async {
  final lines = lyrics
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList(growable: false);
  if (lines.isEmpty) return null;

  final shareLabel = context.l10n?.share ?? 'Share';
  final picked = <int>{};
  return showGlassBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (modal) => FractionallySizedBox(
      heightFactor: .83,
      child: StatefulBuilder(
        builder: (context, setChoice) => Column(
          children: [
            ListTile(
              title: const Text('Select lyrics'),
              subtitle: Text('${picked.length} of ${lines.length} selected'),
              trailing: IconButton(
                icon: const Icon(FluentIcons.dismiss_24_regular),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.pop(modal),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => setChoice(() {
                    if (picked.length == lines.length) {
                      picked.clear();
                    } else {
                      picked.addAll(Iterable<int>.generate(lines.length));
                    }
                  }),
                  child: Text(
                    picked.length == lines.length
                        ? 'Clear selection'
                        : 'Select all',
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: lines.length,
                itemBuilder: (_, i) => CheckboxListTile(
                  key: ValueKey('lyric-share-line-$i'),
                  value: picked.contains(i),
                  title: Text(lines[i]),
                  onChanged: (value) => setChoice(() {
                    if (value ?? false) {
                      picked.add(i);
                    } else {
                      picked.remove(i);
                    }
                  }),
                ),
              ),
            ),
            SafeArea(
              top: false,
              minimum: const EdgeInsets.all(14),
              child: FilledButton.icon(
                onPressed: picked.isEmpty
                    ? null
                    : () {
                        final ordered = picked.toList()..sort();
                        Navigator.pop(
                          modal,
                          '${ordered.map((i) => lines[i]).join('\n')}\n\n— $credit',
                        );
                      },
                icon: const Icon(FluentIcons.share_24_regular),
                label: Text(shareLabel),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
