import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// The colors posters are sorted into, each around its own hue.
enum OrbitTone {
  red(0, Color(0xFFF0555A)),
  amber(38, Color(0xFFF5AE45)),
  green(125, Color(0xFF5CC878)),
  blue(214, Color(0xFF5AA9F5)),
  violet(285, Color(0xFFB56FF0)),

  /// Black, white and grey posters.
  grey(null, Color(0xFFD5D6E0));

  const OrbitTone(this.hue, this.color);

  final double? hue;
  final Color color;

  static OrbitTone ofHue(double hue) => values
      .where((tone) => tone.hue != null)
      .reduce(
        (best, tone) =>
            _apart(tone.hue!, hue) < _apart(best.hue!, hue) ? tone : best,
      );

  static double _apart(double a, double b) {
    final apart = (a - b).abs() % 360;
    return apart > 180 ? 360 - apart : apart;
  }
}

/// The color that stands out in a picture, from its plain RGBA bytes. Null when
/// there's nothing to see in it.
OrbitTone? toneOf(Uint8List rgba) {
  // Hues in twelve parts, a strong color counting for more than a faint one.
  final weights = List.filled(12, 0.0);
  final sines = List.filled(12, 0.0);
  final cosines = List.filled(12, 0.0);
  var total = 0.0;
  var seen = 0;
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    if (rgba[i + 3] < 128) continue;
    seen++;
    final r = rgba[i] / 255, g = rgba[i + 1] / 255, b = rgba[i + 2] / 255;
    final high = math.max(r, math.max(g, b));
    final low = math.min(r, math.min(g, b));
    final range = high - low;
    if (high < 0.16 || range < 0.09) continue;
    final part = high == r
        ? ((g - b) / range) % 6
        : high == g
        ? (b - r) / range + 2
        : (r - g) / range + 4;
    final hue = part * 60;
    final weight = range * high;
    final bin = (hue ~/ 30) % 12;
    weights[bin] += weight;
    sines[bin] += math.sin(hue * math.pi / 180) * weight;
    cosines[bin] += math.cos(hue * math.pi / 180) * weight;
    total += weight;
  }
  if (seen == 0) return null;
  if (total / seen < 0.02) return OrbitTone.grey;
  var best = 0;
  double around(int bin) =>
      weights[bin] +
      weights[(bin + 1) % 12] * 0.5 +
      weights[(bin + 11) % 12] * 0.5;
  for (var bin = 1; bin < 12; bin++) {
    if (around(bin) > around(best)) best = bin;
  }
  final hue = math.atan2(sines[best], cosines[best]) * 180 / math.pi;
  return OrbitTone.ofHue((hue + 360) % 360);
}

/// Where a poster is at one moment.
class OrbitSpot {
  const OrbitSpot({
    required this.rect,
    required this.turn,
    required this.light,
  });

  /// As it would stand without [turn].
  final Rect rect;

  /// How far it leans, in radians. Its top points away from the middle.
  final double turn;

  /// From nothing, in the dark, to one.
  final double light;

  bool contains(Offset point) {
    final away = point - rect.center;
    final cos = math.cos(-turn), sin = math.sin(-turn);
    return rect.contains(
      rect.center +
          Offset(away.dx * cos - away.dy * sin, away.dx * sin + away.dy * cos),
    );
  }
}

/// Posters winding out from the picked one, small and dim beside it and large
/// at the edge of the screen.
class OrbitSky {
  const OrbitSky({required this.size, required this.among});

  final Size size;

  /// How many posters there are. A fraction while it's changing.
  final double among;

  /// How many go round once.
  static const _round = 15.0;

  /// Fewer than this stay beside the middle, where all of them can be seen.
  static const _full = 30.0;

  /// The middle, a little above the screen's own to leave room for words.
  Offset get middle => Offset(size.width / 2, size.height * 0.42);

  double get _posterWidth => (size.shortestSide * 0.24).clamp(64.0, 150.0);

  /// The poster in place [slot], counted from the middle, once the sky has
  /// turned by [spin] and leans by [tilt]. [presence] goes from one to nothing
  /// as it leaves.
  OrbitSpot spot(double slot, double spin, double tilt, {double presence = 1}) {
    final out = slot / math.max(_full, among);
    // The fewer there are, the less the near ones have to be small and dim.
    final spare = 1 - math.min(1, among / _full);
    final angle =
        slot * 2 * math.pi / math.max(1, math.min(among, _round)) + spin;
    final reach =
        _between(size.shortestSide * 0.37, size.longestSide * 0.5, out) *
        (1.25 - 0.25 * presence);
    final x = math.sin(angle) * reach;
    // Room for a picked poster that is taller than it's wide.
    final y = -math.cos(angle) * (reach + size.shortestSide * 0.09);
    // Leans as a plate would, so one side is nearer than the other.
    final z = y * math.sin(tilt) + x * 0.22;
    final near = 1 / (1 - z / (size.longestSide * 1.5));
    final width =
        _posterWidth *
        _between(0.54 + spare * 0.2, 0.96, out) *
        near *
        (0.5 + presence / 2);
    return OrbitSpot(
      rect: Rect.fromCenter(
        center: middle + Offset(x, y * math.cos(tilt)) * near,
        width: width,
        height: width * 1.5,
      ),
      turn: angle,
      light: (_between(0.42 + spare * 0.5, 1, out) * presence).clamp(0.0, 1.0),
    );
  }

  static double _between(double a, double b, double t) => a + (b - a) * t;
}
