import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A list whose card at [lifted] is painted after the others, so what it casts
/// or grows over them lies on top on both of its sides.
class SliverLiftedList extends SliverVariedExtentList {
  final ValueListenable<int> lifted;

  const SliverLiftedList({
    super.key,
    required super.delegate,
    required super.itemExtentBuilder,
    required this.lifted,
  });

  @override
  RenderSliverVariedExtentList createRenderObject(BuildContext context) =>
      _RenderLiftedList(
        childManager: context as SliverMultiBoxAdaptorElement,
        itemExtentBuilder: itemExtentBuilder,
        lifted: lifted,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSliverVariedExtentList renderObject,
  ) {
    super.updateRenderObject(context, renderObject);
    (renderObject as _RenderLiftedList).lifted = lifted;
  }
}

class _RenderLiftedList extends RenderSliverVariedExtentList {
  _RenderLiftedList({
    required super.childManager,
    required super.itemExtentBuilder,
    required ValueListenable<int> lifted,
  }) : _lifted = lifted;

  ValueListenable<int> _lifted;
  set lifted(ValueListenable<int> value) {
    if (identical(value, _lifted)) return;
    if (attached) {
      _lifted.removeListener(markNeedsPaint);
      value.addListener(markNeedsPaint);
    }
    _lifted = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _lifted.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _lifted.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final top = _lifted.value;
    RenderBox? above;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (indexOf(child) == top) {
        above = child;
      } else {
        _paintCard(context, offset, child);
      }
    }
    if (above != null) _paintCard(context, offset, above);
  }

  void _paintCard(PaintingContext context, Offset offset, RenderBox child) {
    final along = childMainAxisPosition(child);
    final extent = child.size.width;
    // What's off the screen isn't painted, except for what it casts on it.
    if (along >= constraints.remainingPaintExtent || along + extent <= 0) {
      return;
    }
    final reversed =
        applyGrowthDirectionToAxisDirection(
          constraints.axisDirection,
          constraints.growthDirection,
        ) ==
        AxisDirection.left;
    context.paintChild(
      child,
      offset +
          Offset(reversed ? geometry!.paintExtent - along - extent : along, 0),
    );
  }
}
