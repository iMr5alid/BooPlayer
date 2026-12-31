import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// The colors posters are sorted into, each around its own hue.
enum OrbitTone {
  red(0, Color(0xFFFC455B)),
  amber(38, Color(0xFFFFAC3A)),
  green(125, Color(0xFF55DB87)),
  blue(212, Color(0xFF5CB7FF)),
  violet(285, Color(0xFFCE77FE)),

  /// Black, white and grey posters.
  grey(null, Color(0xFFD9DCE6));

  const OrbitTone(this.hue, this.color);

  final double? hue;
  final Color color;

  static OrbitTone ofHue(double hue) => values
      .where((tone) => tone.hue != null)
      .reduce(
        (best, tone) =>
            hueGap(tone.hue!, hue) < hueGap(best.hue!, hue) ? tone : best,
      );

  /// How far two hues are from each other, the short way round.
  static double hueGap(double a, double b) {
    final apart = (a - b).abs() % 360;
    return apart > 180 ? 360 - apart : apart;
  }
}

/// The color that stands out in a poster.
class PosterTone {
  /// Null for a poster that's black, white or grey all over.
  final double? hue;

  const PosterTone(this.hue);

  OrbitTone get tone => hue == null ? OrbitTone.grey : OrbitTone.ofHue(hue!);

  /// What it lights the page with.
  Color get light => hue == null
      ? const Color(0xFF9C9FA8)
      : HSVColor.fromAHSV(1, hue!, 0.71, 0.93).toColor();

  /// Reads one from a picture's plain RGBA bytes. Null when there's nothing to
  /// see in it.
  static PosterTone? read(Uint8List rgba) {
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
    if (total / seen < 0.02) return const PosterTone(null);
    var best = 0;
    double around(int bin) =>
        weights[bin] +
        weights[(bin + 1) % 12] * 0.5 +
        weights[(bin + 11) % 12] * 0.5;
    for (var bin = 1; bin < 12; bin++) {
      if (around(bin) > around(best)) best = bin;
    }
    final hue = math.atan2(sines[best], cosines[best]) * 180 / math.pi;
    return PosterTone((hue + 360) % 360);
  }
}

/// Where a poster is at one moment. A poster is drawn from its own middle,
/// [OrbitSky.poster] large, through [transform].
class OrbitSpot {
  const OrbitSpot(this.transform, this.light);

  final Matrix4 transform;

  /// From nothing, in the dark, to one.
  final double light;

  Offset _put(double x, double y) =>
      MatrixUtils.transformPoint(transform, Offset(x, y));

  Offset get center => _put(0, 0);

  /// Its four corners on the screen, in order.
  List<Offset> get corners {
    final x = OrbitSky.poster.width / 2, y = OrbitSky.poster.height / 2;
    return [_put(-x, -y), _put(x, -y), _put(x, y), _put(-x, y)];
  }

  bool contains(Offset point) {
    final at = corners;
    var side = 0;
    for (var i = 0; i < 4; i++) {
      final a = at[i], b = at[(i + 1) % 4];
      final cross =
          (b.dx - a.dx) * (point.dy - a.dy) - (b.dy - a.dy) * (point.dx - a.dx);
      if (cross == 0) continue;
      final now = cross > 0 ? 1 : -1;
      if (side != 0 && now != side) return false;
      side = now;
    }
    return true;
  }
}

/// Posters winding out from the picked one: small, dim and tilted beside it,
/// and larger, brighter ones on the way to the edge. A second, still layer of
/// them lies behind.
///
/// Posters are counted from 1, the one nearest to the middle.
class OrbitSky {
  const OrbitSky(this.world, {bool? wide}) : _wide = wide;

  /// The part of the screen it's laid out in. Posters run past its edges.
  final Rect world;

  final bool? _wide;

  /// Whether it's laid out for a tablet, or a phone on its side.
  bool get wide => _wide ?? (world.width >= 760 || world.width > world.height);

  /// How large a poster is before it's put in its place.
  static const poster = Size(100, 150);

  /// How many wind around the middle.
  int get count => wide ? 53 : 43;

  /// How many lie still behind them.
  static const still = 19;

  /// How far it turns by itself, in radians a second.
  static const drift = 0.061;

  /// The turn it opens with.
  static const start = 0.0256;

  /// How far one step to another title turns it, and how soon that dies down.
  static const step = 0.255;
  static const settle = 0.19;

  Offset get middle =>
      Offset(world.left + world.width / 2, world.top + world.height * 0.42);

  Size get cover {
    final height = wide
        ? math.min(world.height * 0.4, math.min(world.width * 0.357, 316.0))
        : math.min(world.width * 0.576, world.height * 0.32);
    return Size(height * 2 / 3, height);
  }

  /// Poster [n] of the ones that turn, once they turned by [turn].
  OrbitSpot spot(int n, double turn) {
    final angle = n * (wide ? 0.29875 : 0.36824) + turn;
    // The way out is even upwards and grows sideways. On a wide screen it
    // leans a little more the wider it gets.
    final flat = ((world.width / world.height - 0.969) / 0.58).clamp(0.0, 1.2);
    double curve(double a, double b, double c, double d) =>
        a + n * (b + n * (c + n * d));
    final across = wide
        ? curve(0.1925, 0.00518, 0.0001553, -8.97e-7)
        : curve(0.2908, 0.00336, 0.0001771, -1.163e-6);
    final up = wide
        ? curve(0.2649, 0.01014, 0, 0)
        : curve(0.2077, 0.00766, 0, 0);
    final aslant = wide
        ? curve(0.01333, 0.00065, -8.97e-6, 6e-8) * (1 - flat) +
              curve(0.00459, 0.000296, -8.21e-6, 5e-8) * flat
        : curve(0.0197, 0.001135, -9.4e-6, 6e-8);
    final dip = wide
        ? curve(0.00236, -0.000084, 1.25e-5, -7e-8) * (1 - flat) +
              curve(0.01182, 0.000127, 2.19e-5, -1.4e-7) * flat
        : curve(0.0018, -0.000241, 7.4e-6, -5e-8);
    final sin = math.sin(angle), cos = math.cos(angle);
    return _place(
      Offset(
        (aslant * cos - across * sin) * world.width,
        (up * cos + dip * sin - 0.0049) * world.height,
      ),
      angle: angle,
      lean: angle + 2.873 + n * (wide ? 0.00988 : 0.01216),
      scale: wide ? 0.000679 + n * 0.00001193 : 0.001281 + n * 0.0000278,
      light: 0.42 + 0.57 * n / count,
    );
  }

  /// Poster [n] of the ones that lie still, from 0.
  OrbitSpot stillSpot(int n) {
    final angle = n * 0.8334 + 0.9063;
    final sin = math.sin(angle), cos = math.cos(angle);
    return _place(
      Offset(
        ((0.08462 + n * 0.005427) * cos -
                (0.32511 + n * 0.01726) * sin +
                0.0236) *
            world.width,
        ((0.41966 + n * 0.02615) * cos -
                (0.00194 + n * 0.0003) * sin +
                0.1709) *
            world.height,
      ),
      angle: angle,
      lean: angle + 2.892 + n * 0.0275,
      scale: (wide ? 0.55 : 1) * (0.000823 + n * 0.00003905),
      light: 0.35 + 0.03 * n,
    );
  }

  OrbitSpot _place(
    Offset from, {
    required double angle,
    required double lean,
    required double scale,
    required double light,
  }) {
    final at = middle + from;
    return OrbitSpot(
      Matrix4.translationValues(at.dx, at.dy, 0)
        // Seen from 670 pixels away.
        ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 670))
        ..rotateZ(lean)
        ..rotateY(32 * math.pi / 180 * math.cos(angle - 2.5903))
        ..rotateX(14 * math.pi / 180 * math.cos(angle + 1.6223))
        ..scaleByDouble(scale * world.width, scale * world.width, 1, 1),
      light,
    );
  }

  /// The nearest poster under [point] once they turned by [turn].
  int? at(Offset point, double turn) {
    for (var n = count; n >= 1; n--) {
      if (spot(n, turn).contains(point)) return n;
    }
    return null;
  }
}
