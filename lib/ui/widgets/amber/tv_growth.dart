import 'dart:async';
import 'dart:ui' show FrameTiming, PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../preference/preference_constants.dart';

/// Which rows get larger under the remote. Anything short of all of them is the
/// performance mode.
enum TvGrowing { all, numbered, none }

/// How much this TV can draw without falling behind. Its frames are watched
/// over the first moves. One that can't keep up is drawn with less by itself,
/// where nobody sees the difference, and if that isn't enough the viewer is
/// offered the performance mode, once. It's in the settings too.
class TvGrowth extends ChangeNotifier {
  TvGrowth._();

  static final instance = TvGrowth._();

  @visibleForTesting
  TvGrowth.fresh();

  static const _growingKey = 'boo_tv_growing_v1';
  static const _lightKey = 'boo_tv_light_v1';
  static const _measuredKey = 'boo_tv_measured_v1';

  /// Where versions before 3.4 kept whether every row grows.
  static const _oldKey = 'boo_tv_rows_grow_v1';

  /// The first moves are slow on any TV, since everything is drawn for the
  /// first time.
  static const _warmUp = 4;
  static const _enough = 240;
  static const _budget = Duration(microseconds: 17500);

  /// What the viewer has asked of this device in the settings.
  DevicePerformanceMode Function() modeOf = () => DevicePerformanceMode.auto;

  TvGrowing? _chosen;
  bool _weak = false;
  bool _behind = false;
  bool _asks = false;

  bool _known = kDebugMode;
  bool _watching = false;
  bool _hears = false;
  final _moving = <int>{};
  int _moves = 0;
  int _frames = 0;
  int _late = 0;

  /// Which rows get larger: what the viewer chose, or else every row, and the
  /// numbered ones alone where the device is known to be a weak one or is asked
  /// to hold back.
  TvGrowing get growing =>
      _chosen ??
      (_weak || modeOf() == DevicePerformanceMode.reduced
          ? TvGrowing.numbered
          : TvGrowing.all);

  /// Whether pages are drawn with less.
  bool get light =>
      growing != TvGrowing.all ||
      switch (modeOf()) {
        DevicePerformanceMode.reduced => true,
        DevicePerformanceMode.standard => false,
        DevicePerformanceMode.auto => _weak || _behind,
      };

  /// Whether it's still slow with less to draw, and the viewer hasn't been
  /// asked about it yet.
  bool get asks => _asks;

  /// Reads what was found out before. [weak] is a device short on memory.
  Future<void> load({bool weak = false}) async {
    _weak = weak;
    try {
      final saved = await SharedPreferences.getInstance();
      _chosen = TvGrowing.values.asNameMap()[saved.getString(_growingKey)];
      _behind = saved.getBool(_lightKey) ?? false;
      if (saved.getBool(_measuredKey) ?? false) _known = true;
      if (_chosen == null && saved.getBool(_oldKey) == false) {
        _chosen = TvGrowing.numbered;
        _behind = _known = true;
      }
    } catch (error) {
      debugPrint('[TvGrowth] The last answer could not be read: $error');
    }
  }

  /// What the viewer wants, from the settings or as the answer. All of it back
  /// [afresh] is without what was found out before.
  Future<void> choose(TvGrowing growing, {bool afresh = false}) async {
    _chosen = growing;
    final clears = afresh && growing == TvGrowing.all;
    if (clears) _behind = false;
    _settle();
    notifyListeners();
    await _save((saved) async {
      await saved.setString(_growingKey, growing.name);
      if (clears) await saved.setBool(_lightKey, false);
    });
  }

  /// The page sets off.
  void begin() {
    if (_known || _asks || _watching || ++_moves <= _warmUp) return;
    _watching = true;
    if (_hears) return;
    _hears = true;
    SchedulerBinding.instance.addTimingsCallback(_onFrames);
  }

  /// Draws one more frame on the way. How long it took is told up to a second
  /// later, when the page may have come to rest.
  void frame() {
    if (_watching) {
      _moving.add(PlatformDispatcher.instance.frameData.frameNumber);
    }
  }

  /// It has come to rest.
  void end() => _watching = false;

  void _onFrames(List<FrameTiming> frames) {
    for (final frame in frames) {
      if (!_hears || !_moving.contains(frame.frameNumber)) continue;
      count(build: frame.buildDuration, raster: frame.rasterDuration);
    }
    if (frames.isEmpty) return;
    final last = frames.last.frameNumber;
    _moving.removeWhere((number) => number <= last);
  }

  @visibleForTesting
  void count({required Duration build, required Duration raster}) {
    _frames++;
    if (build > _budget || raster > _budget) _late++;
    if (_frames < _enough) return;
    final slow = _late * 4 >= _frames;
    debugPrint('[TvGrowth] $_late of $_frames frames came late');
    _frames = _late = _moves = 0;
    end();
    if (slow && !light && modeOf() == DevicePerformanceMode.auto) {
      // That may be all it takes. It's watched once more to see.
      _behind = true;
      unawaited(_save((saved) => saved.setBool(_lightKey, true)));
    } else if (slow && _chosen == null && growing == TvGrowing.all) {
      _asks = true;
    } else {
      _settle();
    }
    notifyListeners();
  }

  /// Nothing more to find out.
  void _settle() {
    end();
    _asks = false;
    _known = true;
    _moving.clear();
    if (_hears) SchedulerBinding.instance.removeTimingsCallback(_onFrames);
    _hears = false;
    unawaited(_save((saved) => saved.setBool(_measuredKey, true)));
  }

  Future<void> _save(Future<void> Function(SharedPreferences saved) put) async {
    try {
      await put(await SharedPreferences.getInstance());
    } catch (error) {
      debugPrint('[TvGrowth] The answer could not be kept: $error');
    }
  }
}
