import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

export '../../../data/utils/quality_marks.dart' show amberQualityOf, amberQualityOfItem;

/// The marks of `amberQualityOf` drawn the way a player's box or a TV shows
/// them, to be read at a glance. There is nothing to press.
class AmberQuality extends StatelessWidget {
  final List<String> marks;
  final bool centered;

  /// Small light letters with nothing behind them, for the corner of a card,
  /// where the picture comes first.
  final bool soft;

  const AmberQuality({
    super.key,
    required this.marks,
    this.centered = true,
    this.soft = false,
  });

  static const double _height = 20;

  @override
  Widget build(BuildContext context) => Semantics(
    label: marks.join(', '),
    excludeSemantics: true,
    child: MediaQuery.withNoTextScaling(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Wrap(
          alignment: centered ? WrapAlignment.center : WrapAlignment.start,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: soft ? 7 : 14,
          runSpacing: 8,
          children: [for (final mark in marks) _icon(mark)],
        ),
      ),
    ),
  );

  Widget _icon(String mark) => switch (mark) {
    'Dolby Vision' when soft => const _SoftDolby('Vision'),
    _ when soft => _SoftWord(mark),
    'Dolby Vision' => const _Dolby('VISION'),
    'Dolby Atmos' => const _Dolby('ATMOS'),
    '5.1' || '7.1' => _Sound(mark),
    _ => _Plate(mark),
  };
}

final _ink = AppColors.white.withValues(alpha: 0.9);

final _softInk = AppColors.white.withValues(alpha: 0.82);

class _SoftWord extends StatelessWidget {
  final String word;

  const _SoftWord(this.word);

  @override
  Widget build(BuildContext context) => Text(
    word,
    style: TextStyle(
      color: _softInk,
      fontSize: 11,
      height: 1.2,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.3,
    ),
  );
}

class _SoftDolby extends StatelessWidget {
  final String word;

  const _SoftDolby(this.word);

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 4,
    children: [
      CustomPaint(size: const Size(12, 8.5), painter: _FacingDs(_softInk)),
      _SoftWord(word),
    ],
  );
}

/// Letters cut out of a light plate: 4K, FHD, HDR10+.
class _Plate extends StatelessWidget {
  final String word;

  const _Plate(this.word);

  @override
  Widget build(BuildContext context) => SizedBox(
    height: AmberQuality._height,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: _ink,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Center(
          widthFactor: 1,
          child: Text(
            word,
            style: TextStyle(
              color: AppColorScheme.background,
              fontSize: word.length < 3 ? 14 : 12,
              height: 1,
              fontWeight: FontWeight.w900,
              letterSpacing: 0,
            ),
          ),
        ),
      ),
    ),
  );
}

/// The two facing Ds with the name beside them.
class _Dolby extends StatelessWidget {
  final String word;

  const _Dolby(this.word);

  @override
  Widget build(BuildContext context) => SizedBox(
    height: AmberQuality._height,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        CustomPaint(size: const Size(24, 16.9), painter: _FacingDs(_ink)),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Dolby',
              style: TextStyle(
                color: _ink,
                fontSize: 10.5,
                height: 1,
                fontWeight: FontWeight.w800,
                letterSpacing: 0,
              ),
            ),
            Text(
              word,
              style: TextStyle(
                color: _ink,
                fontSize: 8,
                height: 1.1,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.1,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _FacingDs extends CustomPainter {
  final Color color;

  const _FacingDs(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final half = Radius.circular(size.height / 2);
    final width = size.width * 0.455;
    canvas
      ..drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(0, 0, width, size.height),
          topRight: half,
          bottomRight: half,
        ),
        paint,
      )
      ..drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(size.width - width, 0, width, size.height),
          topLeft: half,
          bottomLeft: half,
        ),
        paint,
      );
  }

  @override
  bool shouldRepaint(_FacingDs oldDelegate) => oldDelegate.color != color;
}

/// How many speakers the sound is made for.
class _Sound extends StatelessWidget {
  final String channels;

  const _Sound(this.channels);

  @override
  Widget build(BuildContext context) => SizedBox(
    height: AmberQuality._height,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Icon(Icons.speaker_outlined, size: 18, color: _ink),
        Text(
          channels,
          style: TextStyle(
            color: _ink,
            fontSize: 14,
            height: 1,
            fontWeight: FontWeight.w800,
            letterSpacing: 0,
          ),
        ),
      ],
    ),
  );
}
