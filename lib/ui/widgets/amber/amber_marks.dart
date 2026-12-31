import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moonfin_design/moonfin_design.dart';

/// What a mark says once it's on, which is also how it moves.
enum AmberMarkKind {
  /// A thumb that swings up with sparks.
  like,

  /// A plus that shrinks away and leaves a tick being drawn.
  list,

  /// An eye that blinks.
  watched,
}

/// The icon of a button that turns something on and off, moving from one to
/// the other. It's still when the page opens, and only moves on a change.
class AmberMark extends StatefulWidget {
  final AmberMarkKind kind;
  final bool active;
  final Color color;
  final double size;

  const AmberMark({
    super.key,
    required this.kind,
    required this.active,
    required this.color,
    this.size = 27,
  });

  @override
  State<AmberMark> createState() => _AmberMarkState();
}

class _AmberMarkState extends State<AmberMark>
    with SingleTickerProviderStateMixin {
  late final _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
    value: 1,
  );

  @override
  void didUpdateWidget(AmberMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active == widget.active || oldWidget.kind != widget.kind) {
      return;
    }
    if (widget.active) HapticFeedback.lightImpact();
    if (MediaQuery.disableAnimationsOf(context)) {
      _move.value = 1;
    } else {
      _move.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: AnimatedBuilder(
      animation: _move,
      builder: (context, _) => switch (widget.kind) {
        AmberMarkKind.like => _like(_move.value),
        AmberMarkKind.list => CustomPaint(
          painter: _PlusTickPainter(
            progress: _move.value,
            active: widget.active,
            color: widget.color,
          ),
        ),
        AmberMarkKind.watched => _eye(_move.value),
      },
    ),
  );

  Widget _icon(IconData icon) =>
      Icon(icon, size: widget.size, color: widget.color);

  Widget _like(double t) {
    final on = widget.active;
    // Dips, jumps past its size and settles.
    final jump = on
        ? TweenSequence([
            TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.7), weight: 16),
            TweenSequenceItem(
              tween: Tween(
                begin: 0.7,
                end: 1.32,
              ).chain(CurveTween(curve: Curves.easeOut)),
              weight: 30,
            ),
            TweenSequenceItem(
              tween: Tween(
                begin: 1.32,
                end: 1.0,
              ).chain(CurveTween(curve: Curves.elasticOut)),
              weight: 54,
            ),
          ]).transform(t)
        : 1 - 0.22 * math.sin(t * math.pi);
    final swing = on
        ? -0.42 * math.sin((t * 1.6).clamp(0, 1) * math.pi)
        : 0.2 * math.sin(t * math.pi);
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        if (on && t < 1)
          CustomPaint(painter: AmberSparksPainter(t, widget.color)),
        Transform.rotate(
          angle: swing,
          alignment: Alignment.bottomLeft,
          child: Transform.scale(
            scale: jump,
            child: _icon(
              on && t > 0.16
                  ? Icons.thumb_up_alt_rounded
                  : on || t > 0.5
                  ? Icons.thumb_up_off_alt_outlined
                  : Icons.thumb_up_alt_rounded,
            ),
          ),
        ),
      ],
    );
  }

  Widget _eye(double t) {
    // Shut in the middle, where the filled eye takes the place of the other.
    final lid = (1 - math.sin(t * math.pi) * 0.92).clamp(0.08, 1.0);
    final past = t >= 0.5;
    return Transform.scale(
      scaleY: lid,
      child: _icon(
        widget.active == past
            ? Icons.visibility_rounded
            : Icons.visibility_outlined,
      ),
    );
  }
}

/// A ring of sparks thrown out from the middle of a mark.
class AmberSparksPainter extends CustomPainter {
  final double progress;
  final Color color;

  const AmberSparksPainter(this.progress, this.color);

  static const _count = 8;

  @override
  void paint(Canvas canvas, Size size) {
    final t = ((progress - 0.18) / 0.62).clamp(0.0, 1.0);
    if (t == 0 || t == 1) return;
    final out = Curves.easeOutCubic.transform(t);
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..color = color.withValues(alpha: 1 - t)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.width * 0.075 * (1 - t * 0.6);
    for (var i = 0; i < _count; i++) {
      final angle = (i + 0.5) * 2 * math.pi / _count;
      final way = Offset(math.cos(angle), math.sin(angle));
      final reach = size.width * (0.5 + 0.42 * out);
      canvas.drawLine(
        center + way * (reach - size.width * 0.13 * (1 - t)),
        center + way * reach,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(AmberSparksPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

/// A plus and a tick, one going as the other comes.
class _PlusTickPainter extends CustomPainter {
  final double progress;
  final bool active;
  final Color color;

  const _PlusTickPainter({
    required this.progress,
    required this.active,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Taking a title off the list runs the same way backwards.
    final t = active ? progress : 1 - progress;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = size.width * 0.095;
    final center = size.center(Offset.zero);
    final plus = 1 - Curves.easeIn.transform((t / 0.4).clamp(0.0, 1.0));
    if (plus > 0) {
      final arm = size.width * 0.31 * plus;
      canvas
        ..drawLine(center - Offset(arm, 0), center + Offset(arm, 0), paint)
        ..drawLine(center - Offset(0, arm), center + Offset(0, arm), paint);
    }
    final tick = Curves.easeOutCubic.transform(
      ((t - 0.42) / 0.58).clamp(0.0, 1.0),
    );
    if (tick <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.2, size.height * 0.53)
      ..lineTo(size.width * 0.42, size.height * 0.74)
      ..lineTo(size.width * 0.8, size.height * 0.28);
    final metric = path.computeMetrics().first;
    canvas.drawPath(metric.extractPath(0, metric.length * tick), paint);
  }

  @override
  bool shouldRepaint(_PlusTickPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.active != active ||
      oldDelegate.color != color;
}

/// Gives under a finger and springs back, whatever is pressed inside.
class AmberPressable extends StatefulWidget {
  final Widget child;

  const AmberPressable({super.key, required this.child});

  @override
  State<AmberPressable> createState() => _AmberPressableState();
}

class _AmberPressableState extends State<AmberPressable> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down ? 0.86 : 1,
      duration: Duration(milliseconds: _down ? 90 : 320),
      curve: _down ? Curves.easeOut : Curves.elasticOut,
      child: widget.child,
    ),
  );
}

/// Five stars to rate a title by. Pressing the rating it already has takes it
/// away. They fill one after the other, up to the one that was pressed.
class AmberStars extends StatefulWidget {
  final int? stars;
  final ValueChanged<int?>? onRate;
  final String label;
  final double size;

  const AmberStars({
    super.key,
    required this.stars,
    required this.onRate,
    required this.label,
    this.size = 24,
  });

  @override
  State<AmberStars> createState() => _AmberStarsState();
}

class _AmberStarsState extends State<AmberStars>
    with SingleTickerProviderStateMixin {
  late final _fill = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
    value: 1,
  );
  int _from = 0;

  @override
  void didUpdateWidget(AmberStars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stars == widget.stars) return;
    _from = oldWidget.stars ?? 0;
    if (widget.stars != null) HapticFeedback.selectionClick();
    if (MediaQuery.disableAnimationsOf(context)) {
      _fill.value = 1;
    } else {
      _fill.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stars = widget.stars ?? 0;
    final idle = AppColorScheme.onBackground.withValues(alpha: 0.42);
    return Semantics(
      label: widget.label,
      value: widget.stars == null ? null : '$stars / 5',
      child: AnimatedBuilder(
        animation: _fill,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var star = 1; star <= 5; star++)
              ExcludeFocus(
                child: InkResponse(
                  radius: 24,
                  onTap: widget.onRate == null
                      ? null
                      : () => widget.onRate!(
                          star == widget.stars ? null : star,
                        ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 9,
                    ),
                    child: _star(star, stars, idle),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _star(int star, int stars, Color idle) {
    // Each one starts a little after the one before it.
    final start = (star - 1 - _from).clamp(0, 4) * 0.12;
    final t = ((_fill.value - start) / 0.45).clamp(0.0, 1.0);
    final fresh = star > _from && star <= stars;
    final on = star <= stars && (!fresh || t > 0);
    return Transform.scale(
      scale: fresh ? 1 + 0.42 * math.sin(t * math.pi) : 1,
      child: Transform.rotate(
        angle: fresh ? -0.5 * (1 - Curves.easeOut.transform(t)) : 0,
        child: Icon(
          on ? Icons.star_rounded : Icons.star_border_rounded,
          size: widget.size,
          color: on ? AppColorScheme.accent : idle,
        ),
      ),
    );
  }
}
