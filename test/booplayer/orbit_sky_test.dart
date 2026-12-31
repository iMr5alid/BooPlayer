import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/orbit_sky.dart';

Uint8List _pixels(List<(Color, int)> colors) => Uint8List.fromList([
  for (final (color, times) in colors)
    for (var i = 0; i < times; i++) ...[
      (color.r * 255).round(),
      (color.g * 255).round(),
      (color.b * 255).round(),
      (color.a * 255).round(),
    ],
]);

void main() {
  test('a poster goes by the color that stands out', () {
    expect(
      toneOf(
        _pixels([
          (const Color(0xFF101010), 300),
          (const Color(0xFF1E4FD8), 40),
        ]),
      ),
      OrbitTone.blue,
    );
    expect(
      toneOf(
        _pixels([
          (const Color(0xFFB9B0A8), 200),
          (const Color(0xFFD9261C), 90),
        ]),
      ),
      OrbitTone.red,
    );
    expect(toneOf(_pixels([(const Color(0xFFFF1133), 50)])), OrbitTone.red);
  });

  test('every tone is found from its own color', () {
    for (final tone in OrbitTone.values) {
      expect(toneOf(_pixels([(tone.color, 50)])), tone);
    }
  });

  test('one without color goes with the greys, an empty one with nothing', () {
    expect(
      toneOf(
        _pixels([(const Color(0xFF000000), 90), (const Color(0xFFEEEEEE), 90)]),
      ),
      OrbitTone.grey,
    );
    expect(toneOf(Uint8List(0)), isNull);
    expect(toneOf(_pixels([(const Color(0x00FF0000), 30)])), isNull);
  });

  group('the sky', () {
    const sky = OrbitSky(size: Size(390, 844), among: 45);

    test('comes back after one turn', () {
      final start = sky.spot(4, 0, 0.3);
      final half = sky.spot(4, math.pi, 0.3);
      final full = sky.spot(4, 2 * math.pi, 0.3);
      expect((half.rect.center - start.rect.center).distance, greaterThan(100));
      expect(full.rect.center.dx, closeTo(start.rect.center.dx, 0.01));
      expect(full.rect.center.dy, closeTo(start.rect.center.dy, 0.01));
    });

    test('winds outward, larger and brighter on the way', () {
      final inner = sky.spot(0, 0, 0);
      final outer = sky.spot(44, 0, 0);
      double away(OrbitSpot spot) => (spot.rect.center - sky.middle).distance;
      expect(away(outer), greaterThan(away(inner) * 2));
      expect(outer.rect.width, greaterThan(inner.rect.width));
      expect(outer.light, greaterThan(inner.light));
    });

    test('nothing covers the picked one', () {
      // Its cover is 29 parts of the height, see AmberOrbit.
      const cover = 844 * 0.29 / 3;
      for (var slot = 0; slot < 45; slot++) {
        final spot = sky.spot(slot.toDouble(), 0.7, 0.3);
        expect(
          spot.contains(sky.middle),
          isFalse,
          reason: 'poster $slot is over the middle',
        );
        expect((spot.rect.center - sky.middle).distance, greaterThan(cover));
      }
    });

    test('a few posters all stay in sight', () {
      const few = OrbitSky(size: Size(390, 844), among: 6);
      for (var slot = 0; slot < 6; slot++) {
        final spot = few.spot(slot.toDouble(), 0.4, 0.3);
        expect(
          const Rect.fromLTWH(0, 0, 390, 844).contains(spot.rect.center),
          isTrue,
          reason: 'poster $slot is off the screen',
        );
        expect(spot.light, greaterThan(0.7));
      }
    });

    test('a leaning poster is felt where it is drawn', () {
      final spot = OrbitSpot(
        rect: Rect.fromCenter(center: Offset.zero, width: 20, height: 60),
        turn: math.pi / 2,
        light: 1,
      );
      expect(spot.contains(const Offset(25, 0)), isTrue);
      expect(spot.contains(const Offset(0, 25)), isFalse);
    });

    test('holds with hardly any posters and on any screen', () {
      for (final size in const [
        Size(320, 568),
        Size(844, 390),
        Size(1024, 768),
      ]) {
        for (final among in [1.0, 1.5, 2.0, 7.0]) {
          final few = OrbitSky(size: size, among: among);
          for (var slot = 0; slot < among; slot++) {
            final spot = few.spot(slot.toDouble(), 1, 0.3, presence: 0.4);
            expect(spot.rect.isFinite, isTrue);
            expect(spot.light, inInclusiveRange(0, 1));
          }
        }
      }
    });
  });
}
