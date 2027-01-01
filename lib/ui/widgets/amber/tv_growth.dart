import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether this TV draws a row getting larger without falling behind. It's
/// watched over the first moves, and one that can't keep up grows the numbered
/// rows alone from then on.
class TvGrowth {
  TvGrowth._();

  static final instance = TvGrowth._();

  @visibleForTesting
  TvGrowth.fresh();

  static const _storageKey = 'boo_tv_rows_grow_v1';

  /// The first moves are slow on any TV, since everything is drawn for the
  /// first time.
  static const _warmUp = 4;
  static const _enough = 240;
  static const _budget = Duration(microseconds: 17500);

  /// Whether every row grows, and not just the numbered ones.
  bool get everyRow => _everyRow;
  bool _everyRow = true;

  bool _known = kDebugMode;
  bool _watching = false;
  int _moves = 0;
  int _frames = 0;
  int _late = 0;

  Future<void> load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getBool(
        _storageKey,
      );
      if (saved == null) return;
      _everyRow = saved;
      _known = true;
    } catch (error) {
      debugPrint('[TvGrowth] The last answer could not be read: $error');
    }
  }

  /// A row begins to grow.
  void begin() {
    if (_known || _watching || ++_moves <= _warmUp) return;
    _watching = true;
    SchedulerBinding.instance.addTimingsCallback(_onFrames);
  }

  /// It's large now.
  void end() {
    if (!_watching) return;
    _watching = false;
    SchedulerBinding.instance.removeTimingsCallback(_onFrames);
  }

  void _onFrames(List<FrameTiming> frames) {
    for (final frame in frames) {
      count(build: frame.buildDuration, raster: frame.rasterDuration);
    }
  }

  @visibleForTesting
  void count({required Duration build, required Duration raster}) {
    _frames++;
    if (build > _budget || raster > _budget) _late++;
    if (_frames < _enough) return;
    end();
    _known = true;
    _everyRow = _late * 4 < _frames;
    debugPrint('[TvGrowth] $_late of $_frames frames came late');
    unawaited(_save());
  }

  Future<void> _save() async {
    try {
      await (await SharedPreferences.getInstance()).setBool(
        _storageKey,
        _everyRow,
      );
    } catch (error) {
      debugPrint('[TvGrowth] The answer could not be kept: $error');
    }
  }
}
