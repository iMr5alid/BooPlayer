import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

/// How large a row is drawn, and which of its cards stands open beside its
/// picture. It tells the row each time either moves.
class TvRowMotion extends ChangeNotifier {
  double _grown = 0;
  double _grownFrom = 0;
  double _grownTo = 0;
  Map<int, double> _open = const {};
  Map<int, double> _openFrom = const {};

  /// Whether it's the large row, or on its way there.
  final large = ValueNotifier(false);

  /// The card that stands open, with the others stepped back.
  final telling = ValueNotifier<int?>(null);

  /// The card that has something beside it to draw, until it has closed.
  final shown = ValueNotifier<int?>(null);

  /// How large it is, from 0 for a row among the others to 1.
  double get grown => _grown;

  /// How far the card at [index] has opened, up to 1.
  double openOf(int index) => _open[index] ?? 0;

  /// Sets where it's going from where it is now.
  void aim({required bool grown, required int? open}) {
    _grownFrom = _grown;
    _grownTo = grown ? 1 : 0;
    _openFrom = {..._open, ?open: _open[open] ?? 0};
    large.value = grown;
    telling.value = open;
    if (open != null) shown.value = open;
  }

  /// Goes [share] of the way. Says whether its height changed.
  bool step(double share) {
    final grown = lerpDouble(_grownFrom, _grownTo, share)!;
    final taller = grown != _grown;
    final moves = taller || _openFrom.isNotEmpty;
    _grown = grown;
    if (_openFrom.isNotEmpty) {
      _open = {
        for (final MapEntry(key: index, value: from) in _openFrom.entries)
          index: lerpDouble(from, index == telling.value ? 1 : 0, share)!,
      };
    }
    if (share >= 1) {
      _open = {?telling.value: 1};
      _openFrom = const {};
      if (telling.value == null) shown.value = null;
    }
    if (moves) notifyListeners();
    return taller;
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
