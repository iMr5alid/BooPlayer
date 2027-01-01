import 'package:flutter_test/flutter_test.dart';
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

    Future<TvGrowth> watched({required int late}) async {
      final growth = TvGrowth.fresh();
      for (var i = 0; i < 240; i++) {
        growth.count(build: fast, raster: i < late ? slow : fast);
      }
      await pumpEventQueue();
      return growth;
    }

    test('that keeps up grows every row', () async {
      expect((await watched(late: 30)).everyRow, isTrue);
    });

    test('that falls behind grows the numbered rows alone, for good', () async {
      expect((await watched(late: 90)).everyRow, isFalse);
      final next = TvGrowth.fresh();
      expect(next.everyRow, isTrue);
      await next.load();
      expect(next.everyRow, isFalse);
    });
  });
}
