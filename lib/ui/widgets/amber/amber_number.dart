import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'amber_cards.dart' show AmberCardSizes, AmberNumbered;

/// What a title's place in a list is written in.
const amberNumberFont = 'OutfitNumbers';

/// A title's place as a large gold number beside its poster. It's drawn once
/// into a picture of its own. Written out again on every frame, in a layer for
/// its gold, a row of these is the heaviest thing a TV draws.
class AmberNumber extends StatelessWidget {
  final int rank;

  const AmberNumber({super.key, required this.rank});

  /// The poster it's measured for, and as tall as its line is beside that.
  static const double _poster = 120;
  static const double _size = _poster * 1.5;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final sizes = AmberCardSizes.of(context);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final box = Size(
      _poster * AmberNumbered.roomOf(rank) + 5,
      _poster * 1.305,
    );
    Widget number(double scale) => FittedBox(
      alignment: rtl ? Alignment.topRight : Alignment.topLeft,
      fit: BoxFit.fitHeight,
      child: _Baked(rank: rank, box: box, scale: scale, rtl: rtl),
    );
    return ExcludeSemantics(
      // A card that grows says how large it gets, so that one picture does for
      // the whole way.
      child: sizes != null
          ? number(sizes.width * sizes.most * ratio / _poster)
          : LayoutBuilder(
              builder: (_, room) =>
                  number(room.maxHeight * ratio / box.height),
            ),
    );
  }
}

class _Baked extends StatefulWidget {
  final int rank;
  final Size box;

  /// How many pixels one of the box's points gets at the most.
  final double scale;
  final bool rtl;

  const _Baked({
    required this.rank,
    required this.box,
    required this.scale,
    required this.rtl,
  });

  @override
  State<_Baked> createState() => _BakedState();
}

class _BakedState extends State<_Baked> {
  ui.Image? _picture;
  Rect _at = Rect.zero;

  @override
  void didUpdateWidget(_Baked old) {
    super.didUpdateWidget(old);
    if (widget.rank == old.rank &&
        widget.scale == old.scale &&
        widget.rtl == old.rtl) {
      return;
    }
    _picture?.dispose();
    _picture = null;
  }

  @override
  void dispose() {
    _picture?.dispose();
    super.dispose();
  }

  void _bake() {
    const size = AmberNumber._size;
    final words = TextPainter(
      text: TextSpan(
        text: '${widget.rank}',
        style: TextStyle(
          fontFamily: amberNumberFont,
          fontSize: size,
          height: 1,
          leadingDistribution: TextLeadingDistribution.even,
          fontWeight: FontWeight.w800,
          letterSpacing: size * -0.045,
          foreground: Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x00E0B25C),
                Color(0xE6F3D595),
                Color(0xE6D9A648),
                Color(0xE67A541D),
              ],
              stops: [0, 0.16, 0.52, 0.86],
            ).createShader(
              const Rect.fromLTWH(0, 0, AmberNumber._poster * 2, size),
            ),
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    // It stands at the far side of its room, and goes a little behind the
    // poster, whichever side that's on.
    const after = size * 0.06;
    final room = math.max(widget.box.width, words.width + after);
    final left = widget.rtl
        ? widget.box.width - room
        : room - after - words.width;
    // Round digits go a little past their own width.
    final at = Rect.fromLTWH(left, 0, words.width, size).inflate(6);
    final scale = widget.scale.clamp(0.5, 6.0);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(scale)
      ..translate(-at.left, -at.top);
    words
      ..paint(canvas, Offset(left, 0))
      ..dispose();
    final picture = recorder.endRecording();
    _picture = picture.toImageSync(
      (at.width * scale).ceil(),
      (at.height * scale).ceil(),
    );
    _at = at;
    picture.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_picture == null) _bake();
    return CustomPaint(size: widget.box, painter: _NumberPainter(_picture!, _at));
  }
}

class _NumberPainter extends CustomPainter {
  final ui.Image picture;
  final Rect at;

  const _NumberPainter(this.picture, this.at);

  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
    picture,
    Offset.zero & Size(picture.width.toDouble(), picture.height.toDouble()),
    at,
    Paint()..filterQuality = FilterQuality.low,
  );

  @override
  bool shouldRepaint(_NumberPainter old) =>
      picture != old.picture || at != old.at;
}
