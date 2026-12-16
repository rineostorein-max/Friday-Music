import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// Samples only a tiny thumbnail and caches colors, not decoded cover art.
class HomePlaybackTint extends StatefulWidget {
  const HomePlaybackTint({
    super.key,
    required this.artwork,
    required this.active,
    this.fadeAt = .56,
    this.ambient = false,
  });

  final Uri? artwork;
  final bool active;
  final double fadeAt;
  final bool ambient;

  @override
  State<HomePlaybackTint> createState() => _HomePlaybackTintState();
}

class _HomePlaybackTintState extends State<HomePlaybackTint> {
  static final _cache = <(Uri, Brightness), Color>{};
  static final _samples = <(Uri, Brightness), Future<Color>>{};
  Color? _accent;
  (Uri, Brightness)? _request;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateColor();
  }

  @override
  void didUpdateWidget(HomePlaybackTint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artwork != widget.artwork ||
        oldWidget.active != widget.active) {
      _updateColor();
    }
  }

  void _updateColor() {
    final uri = widget.active ? widget.artwork : null;
    final brightness = Theme.of(context).brightness;
    final next = uri != null && (uri.scheme == 'https' || uri.scheme == 'file')
        ? (uri, brightness)
        : null;
    if (_request == next) return;
    _request = next;
    _accent = next == null ? null : _cache[next];
    if (next != null && _accent == null) unawaited(_sample(next));
  }

  Future<void> _sample((Uri, Brightness) request) async {
    final (uri, brightness) = request;
    try {
      final accent = await _samples.putIfAbsent(
        request,
        () => Future<Color>(() async {
          try {
            final provider = uri.scheme == 'file'
                ? ResizeImage(FileImage(File.fromUri(uri)), width: 48)
                : ResizeImage(
                    CachedNetworkImageProvider(uri.toString()),
                    width: 48,
                  );
            final scheme = await ColorScheme.fromImageProvider(
              provider: provider,
              brightness: brightness,
              dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
            ).timeout(const Duration(seconds: 5));
            _cache[request] = scheme.primary;
            return scheme.primary;
          } finally {
            _samples.removeWhere((key, _) => key == request);
          }
        }),
      );
      while (_cache.length > 32) {
        _cache.remove(_cache.keys.first);
      }
      if (mounted && _request == request) {
        setState(() => _accent = accent);
      }
    } on Object {
      // Missing or corrupt artwork must never interrupt Home or playback.
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final top = widget.active || widget.ambient
        ? Color.alphaBlend(
            (widget.active ? _accent ?? colors.primary : colors.primary)
                .withValues(
                  alpha: widget.active
                      ? (dark ? .43 : .31)
                      : (dark ? .19 : .16),
                ),
            colors.surface,
          )
        : colors.surface;
    return IgnorePointer(
      child: AnimatedContainer(
        key: const ValueKey('home-playback-gradient'),
        // The palette and its foreground change on the same frame. Do not
        // interpolate a previous light surface behind new dark-theme text.
        duration: Duration.zero,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, widget.fadeAt],
            colors: [top, colors.surface],
          ),
        ),
      ),
    );
  }
}
