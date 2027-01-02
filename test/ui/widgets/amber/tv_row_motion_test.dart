import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/preference/preference_constants.dart'
    show DevicePerformanceMode;
import 'package:moonfin/ui/widgets/amber/tv_growth.dart';
import 'package:moonfin/ui/widgets/amber/tv_row_motion.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _frame = 1 / 60;

List<double> _steps(TvGlide glide, int frames) => [
  for (var i = 0; i < frames; i++)
    () {
      final before = glide.at;
      glide.step(_frame);
      return glide.at - before;
    }(),
];

void main() {
  group('a move', () {
    test('sets off gently, never passes its end, and stops there', () {
      final glide = TvGlide()..to = 100;
      final steps = _steps(glide, 15);
      expect(steps.first, lessThan(steps[3]));
      expect(glide.at, greaterThan(85), reason: 'in a quarter of a second');
      for (var i = 0; i < 120; i++) {
        glide.step(_frame);
        expect(glide.at, lessThanOrEqualTo(100));
      }
      expect(glide.isStill, isTrue);
      expect(glide.at, 100);
    });

    test('pressed again on the way goes on without a jerk', () {
      final glide = TvGlide()..to = 100;
      var last = _steps(glide, 6).last;
      glide.to = 200;
      for (final step in _steps(glide, 20)) {
        expect((step - last).abs(), lessThan(6));
        last = step;
      }
    });

    test('turned around slows down first', () {
      final glide = TvGlide()..to = 100;
      final last = _steps(glide, 6).last;
      glide.to = 0;
      final next = _steps(glide, 1).single;
      expect(next, lessThan(last));
      expect(next, greaterThan(0));
    });

    test('is as far after the same time at any frame rate', () {
      final smooth = TvGlide()..to = 100;
      final rough = TvGlide()..to = 100;
      _steps(smooth, 12);
      for (var i = 0; i < 4; i++) {
        rough.step(3 * _frame);
      }
      expect(rough.at, closeTo(smooth.at, 0.001));
    });
  });

  group('a TV', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    const fast = Duration(milliseconds: 6);
    const slow = Duration(milliseconds: 30);

    void more(TvGrowth growth, {required int late}) {
      for (var i = 0; i < 240; i++) {
        growth.count(build: fast, raster: i < late ? slow : fast);
      }
    }

    Future<TvGrowth> watched({required int late}) async {
      final growth = TvGrowth.fresh();
      more(growth, late: late);
      await pumpEventQueue();
      return growth;
    }

    test('that keeps up is left as it is', () async {
      final growth = await watched(late: 30);
      expect(growth.growing, TvGrowing.all);
      expect(growth.light, isFalse);
      expect(growth.asks, isFalse);
    });

    test(
      'that falls behind is drawn with less, and asks when it still does',
      () async {
        final growth = await watched(late: 90);
        expect(growth.light, isTrue);
        expect(growth.growing, TvGrowing.all);
        expect(growth.asks, isFalse);
        more(growth, late: 90);
        expect(growth.asks, isTrue);
        await growth.choose(TvGrowing.numbered);
        expect(growth.asks, isFalse);

        final next = TvGrowth.fresh();
        await next.load();
        expect(next.growing, TvGrowing.numbered);
        expect(next.light, isTrue);
      },
    );

    test(
      'that keeps up once there is less to draw is never asked about',
      () async {
        final growth = await watched(late: 90);
        more(growth, late: 10);
        expect(growth.light, isTrue);
        expect(growth.growing, TvGrowing.all);
        expect(growth.asks, isFalse);
      },
    );

    test(
      'short on memory starts light, with the numbered rows alone',
      () async {
        final growth = TvGrowth.fresh();
        await growth.load(weak: true);
        expect(growth.light, isTrue);
        expect(growth.growing, TvGrowing.numbered);
        await growth.choose(TvGrowing.all);
        expect(growth.growing, TvGrowing.all);
      },
    );

    test('does as the settings say, whatever was measured', () async {
      final growth = TvGrowth.fresh()
        ..modeOf = (() => DevicePerformanceMode.standard);
      more(growth, late: 90);
      expect(growth.light, isFalse);
      expect(growth.asks, isTrue);
      growth.modeOf = () => DevicePerformanceMode.reduced;
      expect(growth.light, isTrue);
      expect(growth.growing, TvGrowing.numbered);
    });

    test(
      'in the performance mode is drawn with less, until all is back',
      () async {
        final growth = await watched(late: 90);
        await growth.choose(TvGrowing.none, afresh: true);
        expect(growth.light, isTrue);
        await growth.choose(TvGrowing.numbered, afresh: true);
        expect(growth.light, isTrue);
        await growth.choose(TvGrowing.all, afresh: true);
        expect(growth.light, isFalse);

        final next = TvGrowth.fresh();
        await next.load();
        expect(next.growing, TvGrowing.all);
        expect(next.light, isFalse);
      },
    );

    test('that an older version found slow stays as it was', () async {
      SharedPreferences.setMockInitialValues({'boo_tv_rows_grow_v1': false});
      final growth = TvGrowth.fresh();
      await growth.load();
      expect(growth.growing, TvGrowing.numbered);
      expect(growth.light, isTrue);
    });
  });
}
