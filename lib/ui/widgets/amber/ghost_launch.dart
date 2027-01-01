import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../navigation/app_router.dart';
import '../../navigation/destinations.dart';

/// The app opens on its name coming out of the dark like a ghost: two letters
/// rise, the third flies in after them with its echoes, and the word hangs
/// there until the first page is ready. Any key or touch hurries it.
///
/// It stands over the app once, and then there's nothing left of it.
class GhostLaunch extends StatefulWidget {
  const GhostLaunch({super.key});

  static final _home = ValueNotifier(false);
  static final _over = ValueNotifier(false);

  /// Whether it has played, and the page under it can be seen.
  static ValueListenable<bool> get over => _over;

  /// Called by the home page once it has something to show.
  static void homeIsReady() {
    if (!_over.value) _home.value = true;
  }

  /// As if it had played.
  @visibleForTesting
  static void played() => _over.value = true;

  /// Lets it play again.
  @visibleForTesting
  static void forget() {
    _over.value = false;
    _home.value = false;
  }

  /// How long it waits for a page that isn't coming.
  static const patience = Duration(seconds: 9);

  @override
  State<GhostLaunch> createState() => _GhostLaunchState();
}

class _GhostLaunchState extends State<GhostLaunch>
    with TickerProviderStateMixin {
  /// When the word is whole, in seconds.
  static const _whole = 3.1;

  final _seconds = ValueNotifier<double>(0);
  late final Ticker _clock = createTicker(
    (elapsed) => _seconds.value =
        elapsed.inMicroseconds / Duration.microsecondsPerSecond,
  );
  late final AnimationController _leaving = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  _Letters? _letters;
  Timer? _limit;
  Timer? _rest;
  bool _hurried = false;
  bool _gone = GhostLaunch._over.value;

  @override
  void initState() {
    super.initState();
    if (_gone) return;
    HardwareKeyboard.instance.addHandler(_onKey);
    GhostLaunch._home.addListener(_look);
    appRouter.routerDelegate.addListener(_look);
    _limit = Timer(GhostLaunch.patience, _leave);
    _leaving.addStatusListener((status) {
      if (status.isCompleted) _end();
    });
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final letters = await _Letters.load();
      if (!mounted || _gone) return letters.dispose();
      setState(() => _letters = letters);
      unawaited(_clock.start().orCancel.catchError((Object _) {}));
      _rest = Timer(Duration(milliseconds: (_whole * 1000).round()), _look);
    } catch (error) {
      debugPrint('[GhostLaunch] No letters to show: $error');
      _leave();
    }
  }

  @override
  void dispose() {
    _stop();
    _clock.dispose();
    _leaving.dispose();
    _seconds.dispose();
    _letters?.dispose();
    super.dispose();
  }

  void _stop() {
    _limit?.cancel();
    _rest?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    GhostLaunch._home.removeListener(_look);
    appRouter.routerDelegate.removeListener(_look);
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent) _hurry();
    return !_leaving.isAnimating;
  }

  void _hurry() {
    _hurried = true;
    _look();
  }

  /// Whether the page under it has something to show.
  bool get _pageThere {
    final path = appRouter.routerDelegate.currentConfiguration.uri.path;
    return path == Destinations.home
        ? GhostLaunch._home.value
        : path != Destinations.startup;
  }

  void _look() {
    if (!mounted || _gone || _letters == null || !_pageThere) return;
    if (_hurried || _seconds.value >= _whole - 0.1) _leave();
  }

  void _leave() {
    if (!mounted || _gone || _leaving.isAnimating) return;
    unawaited(_leaving.forward().orCancel.catchError((Object _) {}));
  }

  void _end() {
    GhostLaunch._over.value = true;
    _stop();
    _clock.stop();
    setState(() {
      _gone = true;
      _letters?.dispose();
      _letters = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_gone) return const SizedBox.shrink();
    final letters = _letters;
    return ExcludeSemantics(
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _hurry(),
        child: AbsorbPointer(
          child: FadeTransition(
            opacity: ReverseAnimation(
              CurvedAnimation(
                parent: _leaving,
                curve: const Interval(0.11, 0.89, curve: Curves.easeIn),
              ),
            ),
            child: RepaintBoundary(
              child: ColoredBox(
                color: AppColors.black,
                child: letters == null
                    ? const SizedBox.expand()
                    : CustomPaint(
                        size: Size.infinite,
                        painter: _GhostPainter(letters, _seconds, _leaving),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Letters {
  final ui.Image b, o, a, softB, softO, softA;

  const _Letters(this.b, this.o, this.a, this.softB, this.softO, this.softA);

  static Future<_Letters> load() async {
    final all = await Future.wait([
      for (final name in const ['b', 'o', 'a', 'b-soft', 'o-soft', 'a-soft'])
        _read('assets/ghost/$name.png'),
    ]);
    return _Letters(all[0], all[1], all[2], all[3], all[4], all[5]);
  }

  static Future<ui.Image> _read(String asset) async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    return image;
  }

  void dispose() {
    for (final image in [b, o, a, softB, softO, softA]) {
      image.dispose();
    }
  }
}

/// A value that passes through [values] at the moments [at], eased on each
/// stretch between two of them.
class _Path {
  final List<double> at;
  final List<double> values;
  final Curve curve;

  const _Path(this.at, this.values, [this.curve = Curves.easeOut]);

  double of(double t) {
    if (t <= at.first) return values.first;
    for (var i = 1; i < at.length; i++) {
      if (t < at[i]) {
        final part = (t - at[i - 1]) / (at[i] - at[i - 1]);
        return values[i - 1] +
            (values[i] - values[i - 1]) * curve.transform(part);
      }
    }
    return values.last;
  }
}

/// Drawn in the 1920 by 1080 the television's is, so both move alike.
class _GhostPainter extends CustomPainter {
  final _Letters letters;
  final ValueNotifier<double> seconds;
  final Animation<double> leaving;

  _GhostPainter(this.letters, this.seconds, this.leaving)
    : super(repaint: Listenable.merge([seconds, leaving]));

  static const _gold = Color(0xFFE0B25C);
  static const _pale = Color(0xFFF0DEBA);

  static const _glowSeen = _Path([0, .7, .84, 1], [0, .55, 1, .8]);
  static const _glowSize = _Path([0, 1], [.45, 1]);
  static const _fogSeen = _Path([0, .4, 1], [0, 1, .5]);
  static const _fogLeft = _Path([0, 1], [-260, 180]);
  static const _fogRight = _Path([0, 1], [240, -200]);
  static const _bumpX = _Path([0, .35, .7, 1], [0, -13, 3, 0]);
  static const _bumpTurn = _Path([0, .35, .7, 1], [0, -1.5, 0, 0]);
  static const _softSeen = _Path([0, .45, 1], [0, .8, .22]);
  static const _softY = _Path([0, 1], [96, 0]);
  static const _softSize = _Path([0, 1], [1.3, 1]);
  static const _riseSeen = _Path([0, .3, .72, 1], [0, 0, .92, 1]);
  static const _riseY = _Path([0, .72, 1], [52, -9, 0]);
  static const _riseTurn = _Path([0, .72, 1], [-6, 2, 0]);
  static const _flyAt = <double>[0, .3, .56, .8, .91, 1];
  static const _flySeen = _Path(
    [0, .3, .56, .8, 1],
    [0, .55, .75, 1, 1],
    Curves.easeInOut,
  );
  static const _flyX = _Path(_flyAt, [
    800,
    440,
    185,
    -13,
    4,
    0,
  ], Curves.easeInOut);
  static const _flyY = _Path(_flyAt, [
    -290,
    46,
    -84,
    9,
    -3,
    0,
  ], Curves.easeInOut);
  static const _flyTurn = _Path(_flyAt, [
    26,
    -13,
    11,
    -5,
    2,
    0,
  ], Curves.easeInOut);
  static const _flySize = _Path(
    [0, .3, .56, .8, 1],
    [.8, .95, 1.03, 1, 1],
    Curves.easeInOut,
  );

  double _part(double delay, double length) =>
      ((seconds.value - delay) / length).clamp(0.0, 1.0);

  /// Back and forth for ever, from 0 to 1 in [length].
  double _sway(double delay, double length) {
    final t = math.max(0, seconds.value - delay) / length;
    final part = t % 2;
    return Curves.easeInOut.transform(part > 1 ? 2 - part : part.toDouble());
  }

  void _cloud(
    Canvas canvas,
    Rect box,
    List<Color> colors,
    List<double> stops, {
    double size = 1,
  }) {
    canvas
      ..save()
      ..translate(box.center.dx, box.center.dy)
      ..scale(size * box.width / 2, size * box.height / 2)
      ..drawCircle(
        Offset.zero,
        1,
        Paint()..shader = ui.Gradient.radial(Offset.zero, 1, colors, stops),
      )
      ..restore();
  }

  void _letter(
    Canvas canvas,
    ui.Image image,
    Rect box, {
    required double seen,
    double x = 0,
    double y = 0,
    double turn = 0,
    double size = 1,
  }) {
    if (seen <= 0) return;
    canvas
      ..save()
      ..translate(box.center.dx + x, box.center.dy + y)
      ..rotate(turn * math.pi / 180)
      ..scale(size)
      ..drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        Rect.fromCenter(
          center: Offset.zero,
          width: box.width,
          height: box.height,
        ),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = AppColors.black.withValues(alpha: seen.clamp(0.0, 1.0)),
      )
      ..restore();
  }

  void _rising(
    Canvas canvas,
    ui.Image soft,
    ui.Image letter,
    Rect softBox,
    Rect box, {
    required double softDelay,
    required double delay,
  }) {
    final bump = _part(2.16, .6);
    canvas
      ..save()
      ..translate(box.left + _bumpX.of(bump), 0)
      ..rotate(_bumpTurn.of(bump) * math.pi / 180)
      ..translate(-box.left, 0);
    final ghost = _part(softDelay, 1.7);
    _letter(
      canvas,
      soft,
      softBox,
      seen: _softSeen.of(ghost),
      y: _softY.of(ghost),
      size: _softSize.of(ghost),
    );
    final body = _part(delay, 1.7);
    _letter(
      canvas,
      letter,
      box,
      seen: _riseSeen.of(body),
      y: _riseY.of(body),
      turn: _riseTurn.of(body),
    );
    canvas.restore();
  }

  void _flying(
    Canvas canvas,
    ui.Image image,
    Rect box,
    double delay, [
    double fade = 1,
  ]) {
    final t = _part(delay, 1.9);
    _letter(
      canvas,
      image,
      box,
      seen: _flySeen.of(t) * fade,
      x: _flyX.of(t),
      y: _flyY.of(t),
      turn: _flyTurn.of(t),
      size: _flySize.of(t),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    // As large as a television's, or most of the width of a phone held up.
    final scale = size.width > size.height
        ? math.min(size.width / 1920, size.height / 1080)
        : size.width / 1000;
    final out = Curves.easeIn.transform(leaving.value);
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale)
      ..translate(0, -46 * out)
      ..scale(1 + 0.12 * out)
      ..translate(-960, -540);

    final glow = _part(0, 2.6);
    final shine = seconds.value < 2.6
        ? _glowSeen.of(glow)
        : .8 - .3 * _sway(2.6, 3.4);
    _cloud(
      canvas,
      const Rect.fromLTWH(260, 90, 1400, 900),
      [
        _gold.withValues(alpha: .3 * shine),
        _gold.withValues(alpha: .1 * shine),
        _gold.withValues(alpha: 0),
      ],
      const [0, .45, 1],
      size: _glowSize.of(glow),
    );
    for (final (left, top, delay, path) in [
      (200.0, 470.0, .1, _fogLeft),
      (800.0, 330.0, .5, _fogRight),
    ]) {
      final t = _part(delay, 7);
      _cloud(
        canvas,
        Rect.fromLTWH(left + path.of(t), top, 1000, 420),
        [
          _pale.withValues(alpha: .13 * _fogSeen.of(t)),
          _pale.withValues(alpha: 0),
        ],
        const [0, 1],
      );
    }

    canvas.translate(660, 403 - 12 * _sway(2.9, 2.6));
    const a = Rect.fromLTWH(382, 0, 218, 274);
    const softA = Rect.fromLTWH(322, -60, 338, 394);
    for (final (delay, from, to, start, length) in const [
      (1.02, .28, 0.0, 1.7, 1.1),
      (.9, .42, 0.0, 1.8, 1.2),
      (.8, .6, .22, 1.9, 1.2),
    ]) {
      final fade = Curves.easeIn.transform(_part(start, length));
      _flying(canvas, letters.softA, softA, delay, from + (to - from) * fade);
    }
    _rising(
      canvas,
      letters.softB,
      letters.b,
      const Rect.fromLTWH(-60, -60, 320, 394),
      const Rect.fromLTWH(0, 0, 200, 274),
      softDelay: .15,
      delay: .25,
    );
    _rising(
      canvas,
      letters.softO,
      letters.o,
      const Rect.fromLTWH(134, -60, 308, 394),
      const Rect.fromLTWH(194, 0, 187, 274),
      softDelay: .5,
      delay: .6,
    );
    _flying(canvas, letters.a, a, .75);
  }

  @override
  bool shouldRepaint(_GhostPainter old) => old.letters != letters;
}
