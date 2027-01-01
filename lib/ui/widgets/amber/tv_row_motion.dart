import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

/// A number on its way to another as if a spring drew it there. Sent somewhere
/// else on the way, it turns without a jerk, which is what keeps a page smooth
/// under a remote that is pressed again and again.
class TvGlide {
  TvGlide([this.at = 0]) : to = at;

  /// How firmly the spring draws. Most of the way takes a quarter of a second.
  static const double _pull = 15.5;

  double at;
  double to;
  double _speed = 0;

  bool get isStill => at == to && _speed == 0;

  /// Goes on for [seconds], and stops once it's [near] enough.
  void step(double seconds, {double near = 0.0015}) {
    if (isStill) return;
    final away = at - to;
    final turn = _speed + _pull * away;
    final left = math.exp(-_pull * seconds);
    at = to + (away + turn * seconds) * left;
    _speed = (_speed - _pull * turn * seconds) * left;
    if ((at - to).abs() < near && _speed.abs() < near * 12) stop();
  }

  void stop() {
    at = to;
    _speed = 0;
  }
}

/// How large a row is drawn, and which of its cards stands open beside its
/// picture. It tells the row each time either moves.
class TvRowMotion extends ChangeNotifier {
  final _grown = TvGlide();
  final Map<int, TvGlide> _open = {};

  /// Whether it's the large row, or on its way there.
  final large = ValueNotifier(false);

  /// The card that stands open, with the others stepped back.
  final telling = ValueNotifier<int?>(null);

  /// The card that has something beside it to draw, until it has closed.
  final shown = ValueNotifier<int?>(null);

  /// How large it is, from 0 for a row among the others to 1.
  double get grown => _grown.at;

  /// How large it's going to be.
  double get willBe => _grown.to;

  /// How far the card at [index] has opened, up to 1.
  double openOf(int index) => _open[index]?.at ?? 0;

  bool get isStill => _grown.isStill && _open.values.every((o) => o.isStill);

  /// Says where it goes from where it is now.
  void aim({required bool grown, required int? open}) {
    _grown.to = grown ? 1 : 0;
    large.value = grown;
    for (final glide in _open.values) {
      glide.to = 0;
    }
    if (open != null) {
      (_open[open] ??= TvGlide()).to = 1;
      shown.value = open;
    }
    telling.value = open;
  }

  /// Goes on for [seconds]. Says whether its height changed.
  bool step(double seconds) {
    if (isStill) return false;
    final was = _grown.at;
    _grown.step(seconds);
    for (final glide in _open.values) {
      glide.step(seconds);
    }
    _open.removeWhere((_, glide) => glide.isStill && glide.at == 0);
    if (telling.value == null && _open.isEmpty) shown.value = null;
    notifyListeners();
    return _grown.at != was;
  }

  @override
  void dispose() {
    large.dispose();
    telling.dispose();
    shown.dispose();
    super.dispose();
  }
}

enum TvCardPart { shadow, banner, face }

/// Puts what opens beside a card where it belongs while the card moves: the
/// picture at the side the row reads from, and the rest under its far edge.
class TvOpenLayout extends MultiChildLayoutDelegate {
  final TvRowMotion motion;
  final int index;

  /// How much wider the card is when it's open.
  final double more;

  /// How far what opens goes in under the picture.
  final double tucked;

  /// The room before the picture, in pictures, for the number in it.
  final double lead;

  /// The shape of the picture.
  final double aspectRatio;
  final bool rtl;

  TvOpenLayout({
    required this.motion,
    required this.index,
    required this.more,
    required this.tucked,
    required this.lead,
    required this.aspectRatio,
    required this.rtl,
  }) : super(relayout: motion);

  @override
  void performLayout(Size size) {
    final face = size.width - more * motion.openOf(index);
    final picture = face / (1 + lead);
    final height = picture / aspectRatio;
    void put(TvCardPart part, double start, double width, double height) {
      if (!hasChild(part)) return;
      layoutChild(part, BoxConstraints.tight(Size(width, height)));
      positionChild(part, Offset(rtl ? size.width - start - width : start, 0));
    }

    put(TvCardPart.shadow, face - picture, picture + size.width - face, height);
    put(TvCardPart.banner, face - tucked, more + tucked, height);
    put(TvCardPart.face, 0, face, size.height);
  }

  @override
  bool shouldRelayout(TvOpenLayout old) =>
      motion != old.motion ||
      index != old.index ||
      more != old.more ||
      lead != old.lead ||
      aspectRatio != old.aspectRatio ||
      rtl != old.rtl;
}
