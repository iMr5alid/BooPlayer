import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';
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

OrbitTone? _toneOf(Uint8List pixels) => PosterTone.read(pixels)?.tone;

/// Corners read off the layout this one follows, at several screen sizes.
final _measured = [
  (
    world: Size(343.59, 651.19),
    turn: -0.16325,
    corners: {
      1: const [
        Offset(180.8, 440.0),
        Offset(139.4, 443.0),
        Offset(134.3, 374.9),
        Offset(175.6, 373.6),
      ],
      8: const [
        Offset(85.7, 82.9),
        Offset(124.7, 61.8),
        Offset(160.4, 128.8),
        Offset(123.1, 152.4),
      ],
      21: const [
        Offset(-2.9, 381.1),
        Offset(-21.1, 319.2),
        Offset(69.0, 296.1),
        Offset(87.9, 355.7),
      ],
      34: const [
        Offset(262.5, 621.6),
        Offset(196.7, 629.1),
        Offset(191.2, 511.0),
        Offset(257.7, 510.1),
      ],
      43: const [
        Offset(121.7, -151.8),
        Offset(194.5, -131.9),
        Offset(167.9, -10.6),
        Offset(93.5, -23.2),
      ],
    },
  ),
  (
    world: Size(375.27, 749.75),
    turn: -0.16596,
    corners: {
      1: const [
        Offset(198.2, 504.8),
        Offset(153.1, 508.3),
        Offset(147.4, 433.9),
        Offset(192.3, 432.5),
      ],
      8: const [
        Offset(92.0, 97.0),
        Offset(134.6, 74.1),
        Offset(173.6, 146.9),
        Offset(133.1, 172.9),
      ],
      21: const [
        Offset(-2.6, 436.6),
        Offset(-22.6, 369.0),
        Offset(75.5, 343.7),
        Offset(96.3, 408.4),
      ],
      34: const [
        Offset(288.4, 712.5),
        Offset(216.7, 721.2),
        Offset(210.3, 592.2),
        Offset(282.8, 591.2),
      ],
      43: const [
        Offset(129.8, -170.5),
        Offset(209.2, -148.6),
        Offset(180.6, -16.7),
        Offset(99.4, -29.8),
      ],
    },
  ),
  (
    world: Size(410.80, 810.00),
    turn: -0.16784,
    corners: {
      1: const [
        Offset(217.2, 545.7),
        Offset(167.9, 549.8),
        Offset(161.4, 468.1),
        Offset(210.7, 466.7),
      ],
      8: const [
        Offset(100.7, 104.6),
        Offset(147.4, 79.5),
        Offset(190.2, 159.1),
        Offset(146.1, 187.8),
      ],
      21: const [
        Offset(-2.8, 473.3),
        Offset(-24.9, 399.1),
        Offset(82.6, 371.2),
        Offset(105.6, 442.0),
      ],
      34: const [
        Offset(316.0, 769.9),
        Offset(237.5, 780.0),
        Offset(230.2, 638.2),
        Offset(309.7, 637.4),
      ],
      43: const [
        Offset(142.1, -185.6),
        Offset(229.0, -161.3),
        Offset(198.0, -17.1),
        Offset(108.8, -30.8),
      ],
    },
  ),
  (
    world: Size(785.19, 810.00),
    turn: -0.19520,
    corners: {
      1: const [
        Offset(417.6, 593.3),
        Offset(369.3, 602.3),
        Offset(355.4, 520.7),
        Offset(403.9, 514.6),
      ],
      8: const [
        Offset(178.0, 175.3),
        Offset(202.3, 127.8),
        Offset(278.1, 172.8),
        Offset(257.7, 221.3),
      ],
      21: const [
        Offset(511.0, 757.9),
        Offset(450.9, 777.3),
        Offset(423.2, 668.2),
        Offset(485.1, 654.5),
      ],
      34: const [
        Offset(580.9, -170.2),
        Offset(646.7, -122.3),
        Offset(580.2, -16.8),
        Offset(510.5, -62.5),
      ],
      53: const [
        Offset(294.8, -399.9),
        Offset(382.9, -377.5),
        Offset(354.9, -231.2),
        Offset(264.8, -242.4),
      ],
    },
  ),
  (
    world: Size(1218.00, 801.00),
    turn: -0.19816,
    corners: {
      1: const [
        Offset(637.9, 607.5),
        Offset(563.1, 622.8),
        Offset(541.0, 495.1),
        Offset(616.5, 486.5),
      ],
      8: const [
        Offset(282.6, 182.1),
        Offset(321.9, 108.7),
        Offset(437.9, 177.8),
        Offset(408.1, 253.5),
      ],
      21: const [
        Offset(774.8, 770.3),
        Offset(682.4, 803.1),
        Offset(638.3, 631.4),
        Offset(735.1, 612.4),
      ],
      34: const [
        Offset(919.1, -223.3),
        Offset(1019.8, -148.2),
        Offset(918.7, 14.7),
        Offset(808.6, -54.7),
      ],
      53: const [
        Offset(484.4, -446.6),
        Offset(620.6, -407.5),
        Offset(578.6, -184.7),
        Offset(437.7, -197.0),
      ],
    },
  ),
];

const _measuredStill = {
  0: [
    Offset(118.6, 663.6),
    Offset(94.0, 644.8),
    Offset(121.5, 608.5),
    Offset(145.7, 627.2),
  ],
  6: [
    Offset(323.3, 865.2),
    Offset(293.5, 881.1),
    Offset(268.8, 826.1),
    Offset(299.6, 811.8),
  ],
  12: [
    Offset(424.8, 377.1),
    Offset(425.8, 423.6),
    Offset(354.6, 420.4),
    Offset(354.8, 372.8),
  ],
  18: [
    Offset(170.2, -261.4),
    Offset(216.9, -237.5),
    Offset(182.6, -160.4),
    Offset(134.4, -181.8),
  ],
};

void main() {
  test('a poster goes by the color that stands out', () {
    expect(
      _toneOf(
        _pixels([
          (const Color(0xFF101010), 300),
          (const Color(0xFF1E4FD8), 40),
        ]),
      ),
      OrbitTone.blue,
    );
    expect(
      _toneOf(
        _pixels([
          (const Color(0xFFB9B0A8), 200),
          (const Color(0xFFD9261C), 90),
        ]),
      ),
      OrbitTone.red,
    );
    expect(_toneOf(_pixels([(const Color(0xFFFF1133), 50)])), OrbitTone.red);
  });

  test('every tone is found from its own color', () {
    for (final tone in OrbitTone.values) {
      expect(_toneOf(_pixels([(tone.color, 50)])), tone);
    }
  });

  test('one without color goes with the greys, an empty one with nothing', () {
    expect(
      _toneOf(
        _pixels([(const Color(0xFF000000), 90), (const Color(0xFFEEEEEE), 90)]),
      ),
      OrbitTone.grey,
    );
    expect(_toneOf(Uint8List(0)), isNull);
    expect(_toneOf(_pixels([(const Color(0x00FF0000), 30)])), isNull);
  });

  test('the light it throws keeps the hue of the poster', () {
    final tone = PosterTone.read(_pixels([(const Color(0xFF1E4FD8), 40)]))!;
    expect(HSVColor.fromColor(tone.light).hue, closeTo(tone.hue!, 1));
    expect(const PosterTone(null).light, isNot(const Color(0xFF000000)));
  });

  group('the sky', () {
    test('has every poster where the measured layout has it', () {
      for (final each in _measured) {
        final sky = OrbitSky(Offset.zero & each.world);
        for (final MapEntry(key: n, value: corners) in each.corners.entries) {
          final mine = sky.spot(n, each.turn).corners;
          for (var i = 0; i < 4; i++) {
            expect(
              (mine[i] - corners[i]).distance,
              // Under half a percent of the width.
              lessThan(math.max(1.6, each.world.width * 0.0045)),
              reason: 'corner $i of poster $n at ${each.world}',
            );
          }
        }
      }
      const sky = OrbitSky(Rect.fromLTWH(0, 0, 375.27, 749.75));
      for (final MapEntry(key: n, value: corners) in _measuredStill.entries) {
        for (var i = 0; i < 4; i++) {
          final mine = sky.stillSpot(n).corners[i];
          expect((mine - corners[i]).distance, lessThan(0.8));
        }
      }
    });

    const sky = OrbitSky(Rect.fromLTWH(0, 40, 390, 780));

    test('comes back after one turn', () {
      final start = sky.spot(9, 0.3).center;
      expect(
        (sky.spot(9, 0.3 + math.pi).center - start).distance,
        greaterThan(100),
      );
      expect(
        (sky.spot(9, 0.3 + 2 * math.pi).center - start).distance,
        lessThan(0.01),
      );
    });

    test('winds outward, brighter on the way, clear of the picked one', () {
      final cover = Rect.fromCenter(
        center: sky.middle,
        width: sky.cover.width,
        height: sky.cover.height,
      );
      for (var turn = 0.0; turn < 6.3; turn += 0.35) {
        for (var n = 1; n <= sky.count; n++) {
          expect(cover.contains(sky.spot(n, turn).center), isFalse);
          if (n > 1) {
            expect(
              sky.spot(n, turn).light,
              greaterThan(sky.spot(n - 1, turn).light),
            );
          }
        }
      }
      expect(sky.spot(sky.count, 0).light, closeTo(0.99, 0.001));
    });

    test('a tap finds the poster that lies on top', () {
      for (final n in [1, 12, sky.count]) {
        final found = sky.at(sky.spot(n, 0.8).center, 0.8)!;
        expect(found, greaterThanOrEqualTo(n));
        expect(sky.spot(found, 0.8).contains(sky.spot(n, 0.8).center), isTrue);
      }
      expect(sky.at(sky.spot(sky.count, 1).center, 1), sky.count);
      expect(sky.at(const Offset(-4000, 0), 1), isNull);
    });

    test('holds on any screen', () {
      for (final size in const [
        Size(320, 568),
        Size(844, 390),
        Size(1024, 768),
        Size(2400, 500),
      ]) {
        final any = OrbitSky(Offset.zero & size);
        expect(any.cover.height, lessThan(size.height * 0.45));
        for (var n = 1; n <= any.count; n++) {
          final spot = any.spot(n, 2);
          expect(spot.corners.every((corner) => corner.isFinite), isTrue);
          expect(spot.light, inInclusiveRange(0, 1));
        }
      }
    });
  });
}
