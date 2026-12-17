import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Mount the real network image only after its fixed-size placeholder has
/// actually painted. Sliver cache-extent children can be built and laid out
/// without being painted; they should not start competing network requests.
class FridayDeferredArtwork extends StatefulWidget {
  const FridayDeferredArtwork({
    required this.placeholder,
    required this.builder,
    super.key,
  });

  final Widget placeholder;
  final WidgetBuilder builder;

  @override
  State<FridayDeferredArtwork> createState() => _FridayDeferredArtworkState();
}

class _FridayDeferredArtworkState extends State<FridayDeferredArtwork> {
  bool _hasPainted = false;

  void _reveal() {
    if (mounted && !_hasPainted) setState(() => _hasPainted = true);
  }

  @override
  Widget build(BuildContext context) => _hasPainted
      ? widget.builder(context)
      : _OnArtworkPaint(onPaint: _reveal, child: widget.placeholder);
}

class _OnArtworkPaint extends SingleChildRenderObjectWidget {
  const _OnArtworkPaint({required this.onPaint, required super.child});

  final VoidCallback onPaint;

  @override
  _ArtworkPaintBox createRenderObject(BuildContext context) =>
      _ArtworkPaintBox(onPaint);

  @override
  void updateRenderObject(BuildContext context, _ArtworkPaintBox renderObject) {
    renderObject.onPaint = onPaint;
  }
}

class _ArtworkPaintBox extends RenderProxyBox {
  _ArtworkPaintBox(this.onPaint);

  VoidCallback onPaint;
  bool _scheduled = false;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    if (_scheduled || size.isEmpty) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onPaint();
    });
  }
}
