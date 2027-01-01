import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Lets what's under it go out softly at the side the page reads from, [width]
/// wide. Fading a whole page costs a TV a picture of its own on every frame,
/// so it's only done while [soft].
class TvSoftEdge extends SingleChildRenderObjectWidget {
  final bool soft;
  final double width;

  const TvSoftEdge({
    super.key,
    required this.soft,
    required this.width,
    required super.child,
  });

  @override
  RenderTvSoftEdge createRenderObject(BuildContext context) =>
      RenderTvSoftEdge(soft, width, Directionality.of(context));

  @override
  void updateRenderObject(BuildContext context, RenderTvSoftEdge renderObject) {
    renderObject
      ..soft = soft
      ..width = width
      ..direction = Directionality.of(context);
  }
}

class RenderTvSoftEdge extends RenderProxyBox {
  RenderTvSoftEdge(this._soft, this._width, this._direction);

  bool _soft;
  set soft(bool value) {
    if (value == _soft) return;
    _soft = value;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  double _width;
  set width(double value) {
    if (value == _width) return;
    _width = value;
    markNeedsPaint();
  }

  TextDirection _direction;
  set direction(TextDirection value) {
    if (value == _direction) return;
    _direction = value;
    markNeedsPaint();
  }

  @override
  ShaderMaskLayer? get layer => super.layer as ShaderMaskLayer?;

  @override
  bool get alwaysNeedsCompositing => child != null && _soft;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || !_soft || size.isEmpty) {
      layer = null;
      return super.paint(context, offset);
    }
    layer ??= ShaderMaskLayer();
    layer!
      ..shader = LinearGradient(
        begin: AlignmentDirectional.centerStart,
        end: AlignmentDirectional.centerEnd,
        colors: const [Color(0x00FFFFFF), Color(0xFFFFFFFF)],
        stops: [0, (_width / size.width).clamp(0, 1)],
      ).createShader(Offset.zero & size, textDirection: _direction)
      ..maskRect = offset & size
      ..blendMode = BlendMode.dstIn;
    context.pushLayer(layer!, super.paint, offset);
  }
}
