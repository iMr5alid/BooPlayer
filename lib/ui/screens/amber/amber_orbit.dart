import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi, MediaServerClient;

import '../../../booplayer/orbit_sky.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../data/services/amber_catalog.dart';
import '../../../data/services/user_data_sync.dart';
import '../../../l10n/app_localizations.dart';
import '../../navigation/destinations.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_marks.dart';
import '../../widgets/amber/amber_surface.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/focus/context_action.dart';
import '../../widgets/offline_aware_image.dart';

/// The library as a sky of posters winding around the picked one. A drag spins
/// it, a tap brings a poster to the middle, a color brings the posters that
/// have it, and "Spin" stops on one by itself.
class AmberOrbit extends StatefulWidget {
  /// For tests. Read from the active server without one.
  final Future<List<AggregatedItem>> Function(int count)? load;
  final ImageApi? imageApi;
  final Future<ui.Image?> Function(String url)? picture;

  const AmberOrbit({super.key, this.load, this.imageApi, this.picture});

  @override
  State<AmberOrbit> createState() => _AmberOrbitState();
}

/// One title in the sky and what's known of its poster.
class _Star {
  _Star(this.item);

  final AggregatedItem item;

  /// The poster with its corners already round, ready to paint.
  ui.Image? art;
  OrbitTone? tone;

  /// Fades one in as its poster arrives, and out when its color isn't wanted.
  double presence = 0;

  /// Its place, counted from the middle. Moves when a color is picked.
  double slot = 0;
}

class _AmberOrbitState extends State<AmberOrbit> with TickerProviderStateMixin {
  /// How many are around the middle at once.
  static const _inSky = 45;

  /// How many are read to begin with.
  static const _most = 90;

  /// A color with fewer posters than this is looked for in more of the
  /// library, up to [_farthest] titles in all.
  static const _enough = 24;
  static const _farthest = 400;

  /// How fast it turns by itself, in radians a second.
  static const _calm = 0.06;

  late final AmberCatalog? _catalog = widget.load == null
      ? AmberCatalog(GetIt.instance<MediaServerClient>())
      : null;
  late final ImageApi _images = widget.imageApi ?? _catalog!.imageApi;

  List<_Star> _stars = const [];
  bool _loading = true;
  bool _failed = false;

  /// The one in the middle.
  int _focus = 0;
  OrbitTone? _tone;
  bool _held = false;

  // The turning. The painter listens to the frame alone, so a frame draws the
  // sky again and builds nothing.
  final _frame = ValueNotifier(0);
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  double _spin = 0;
  double _speed = _calm;
  double _tilt = 0.3;
  double _among = 1;
  Size _size = Size.zero;

  /// A poster on its way from the sky to the middle.
  late final _flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 440),
  );
  OrbitSpot? _from;
  int? _flying;

  Timer? _roulette;
  bool _still = false;

  bool get _choosing => _roulette != null;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (!_ticker.isActive) unawaited(_ticker.start());
  }

  @override
  void dispose() {
    _roulette?.cancel();
    _ticker.dispose();
    _flight.dispose();
    _frame.dispose();
    for (final star in _stars) {
      star.art?.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final found =
          await (widget.load?.call(_most + 30) ??
              _catalog!.ask(sortBy: 'Random', limit: _most + 30));
      if (!mounted) return;
      final stars = [
        for (final item in found)
          if (amberPosterUrl(item, _images) != null) item,
      ].take(_most).toList();
      setState(() {
        _stars = [for (final item in stars) _Star(item)];
        _seen.addAll([for (final item in stars) item.id]);
        _among = math.min(_inSky, stars.length).toDouble();
        _loading = false;
      });
      // A few at a time, the ones around the middle first: the server makes
      // each of these pictures when it's asked for.
      final waiting = _stars.iterator;
      for (var i = 0; i < 6; i++) {
        unawaited(() async {
          while (mounted && waiting.moveNext()) {
            await _dress(waiting.current);
          }
        }());
      }
    } catch (error) {
      debugPrint('[Orbit] Did not load: $error');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  /// Every title that was looked at, kept or not.
  final _seen = <String>{};
  bool _searching = false;

  /// Reads more of the library until there are enough posters of the picked
  /// color, or nothing new comes.
  Future<void> _findMore() async {
    if (_searching) return;
    _searching = true;
    try {
      while (mounted && _seen.length < _farthest) {
        final tone = _tone;
        if (tone == null) return;
        if (_stars.where((star) => star.tone == tone).length >= _enough) return;
        final found =
            await (widget.load?.call(80) ??
                _catalog!.ask(sortBy: 'Random', limit: 80));
        final fresh = [
          for (final item in found)
            if (_seen.add(item.id) && amberPosterUrl(item, _images) != null)
              _Star(item),
        ];
        if (fresh.isEmpty) return;
        final waiting = fresh.iterator;
        await Future.wait([
          for (var i = 0; i < 6; i++)
            () async {
              while (mounted && _tone == tone && waiting.moveNext()) {
                final star = waiting.current;
                await _dress(star);
                if (mounted && star.tone == tone && star.art != null) {
                  setState(() => _stars = [..._stars, star]);
                } else {
                  star.art?.dispose();
                }
              }
            }(),
        ]);
      }
    } catch (error) {
      debugPrint('[Orbit] No more of this color: $error');
    } finally {
      _searching = false;
    }
  }

  /// Reads a star's poster, rounds its corners and finds its color.
  Future<void> _dress(_Star star) async {
    final url = amberPosterUrl(star.item, _images, width: 300);
    if (url == null) return;
    final image = await (widget.picture ?? _picture)(url);
    if (image == null) return;
    try {
      if (!mounted) return;
      final art = await _round(image);
      if (!mounted) {
        art.dispose();
        return;
      }
      star.art = art;
      star.tone = await _readTone(image);
      if (mounted) setState(() {});
    } catch (error) {
      debugPrint('[Orbit] A poster could not be drawn: $error');
    } finally {
      image.dispose();
    }
  }

  static Future<ui.Image?> _picture(String url) async {
    final done = Completer<ui.Image?>();
    final stream = offlineAwareImageProvider(
      url,
      maxWidth: 300,
    ).resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener(
      (info, _) {
        if (!done.isCompleted) done.complete(info.image.clone());
        info.dispose();
      },
      onError: (_, _) {
        if (!done.isCompleted) done.complete(null);
      },
    );
    stream.addListener(listener);
    try {
      return await done.future;
    } finally {
      stream.removeListener(listener);
    }
  }

  static const _artWidth = 220.0;

  static Rect _cover(ui.Image image) {
    // The middle of a picture that isn't two by three.
    final width = image.width.toDouble(), height = image.height.toDouble();
    return width / height > 2 / 3
        ? Rect.fromCenter(
            center: Offset(width / 2, height / 2),
            width: height * 2 / 3,
            height: height,
          )
        : Rect.fromCenter(
            center: Offset(width / 2, height / 2),
            width: width,
            height: width * 1.5,
          );
  }

  static Future<ui.Image> _round(ui.Image image) {
    const out = Rect.fromLTWH(0, 0, _artWidth, _artWidth * 1.5);
    final recorder = ui.PictureRecorder();
    Canvas(recorder, out)
      ..clipRRect(RRect.fromRectAndRadius(out, const Radius.circular(20)))
      ..drawImageRect(
        image,
        _cover(image),
        out,
        Paint()..filterQuality = FilterQuality.medium,
      );
    final picture = recorder.endRecording();
    return picture
        .toImage(out.width.toInt(), out.height.toInt())
        .whenComplete(picture.dispose);
  }

  static Future<OrbitTone?> _readTone(ui.Image image) async {
    const out = Rect.fromLTWH(0, 0, 20, 30);
    final recorder = ui.PictureRecorder();
    Canvas(recorder, out).drawImageRect(
      image,
      _cover(image),
      out,
      Paint()..filterQuality = FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    final small = await picture.toImage(20, 30);
    picture.dispose();
    final data = await small.toByteData();
    small.dispose();
    return data == null ? null : toneOf(Uint8List.sublistView(data));
  }

  // ---- turning ----

  /// The posters that belong in the sky, from the middle out.
  List<int> get _wanted => [
    for (final (index, star) in _stars.indexed)
      if (_tone == null || star.tone == _tone) index,
  ].take(_inSky).toList();

  void _onTick(Duration now) {
    final seconds = math.min(0.05, (now - _last).inMicroseconds / 1e6);
    _last = now;
    if (_stars.isEmpty) return;
    // Slows down to its own pace, or to a stop while it's held.
    final rest = _held || _still || _dragging ? 0.0 : _calm;
    if (!_choosing) {
      _speed += (rest - _speed) * (1 - math.exp(-seconds * 1.7));
    }
    if (!_dragging) _spin += _speed * seconds;
    var moving = _speed.abs() > 0.001 || _dragging;
    final wanted = _wanted;
    double toward(double now, double goal, double pace) {
      if (now == goal) return now;
      moving = true;
      final next = now + (goal - now) * (1 - math.exp(-seconds * pace));
      return (goal - next).abs() < 0.004 ? goal : next;
    }

    _among = toward(_among, math.max(1, wanted.length).toDouble(), 3);
    for (final (index, star) in _stars.indexed) {
      final place = wanted.indexOf(index);
      // The one in the middle leaves its place empty.
      final here =
          place >= 0 &&
          star.art != null &&
          index != _flying &&
          (index != _focus || _choosing);
      if (place >= 0) {
        star.slot = star.presence == 0
            ? place.toDouble()
            : toward(star.slot, place.toDouble(), 3);
      }
      star.presence = toward(star.presence, here ? 1 : 0, here ? 4 : 9);
    }
    if (moving) _frame.value++;
  }

  bool _dragging = false;

  void _onDragStart(DragStartDetails details) {
    _stopChoosing();
    _dragging = true;
    _speed = 0;
  }

  /// How far a move at [point] turns the sky, as a hand would turn a plate.
  double _turnOf(Offset point, Offset move) {
    final arm = point - OrbitSky(size: _size, among: _among).middle;
    final reach = math.max(arm.distance, _size.shortestSide * 0.25);
    return (arm.dx * move.dy - arm.dy * move.dx) / (reach * reach);
  }

  void _onDrag(DragUpdateDetails details) {
    _spin += _turnOf(details.localPosition, details.delta);
    _tilt = (_tilt + details.delta.dy / _size.height * 0.5).clamp(-0.1, 0.65);
    _frame.value++;
  }

  void _onDragEnd(DragEndDetails details) {
    _dragging = false;
    _speed = _turnOf(
      details.localPosition,
      details.velocity.pixelsPerSecond,
    ).clamp(-7.0, 7.0);
  }

  void _onTapUp(TapUpDetails details) {
    if (_stars.isEmpty || _choosing) return;
    final sky = OrbitSky(size: _size, among: _among);
    for (final index in _fromBack.reversed) {
      final star = _stars[index];
      if (star.presence < 0.5) continue;
      final spot = sky.spot(star.slot, _spin, _tilt);
      if (!spot.contains(details.localPosition)) continue;
      HapticFeedback.lightImpact();
      _bring(index, from: spot);
      return;
    }
  }

  /// The posters that can be seen, the ones behind first.
  List<int> get _fromBack => [
    for (final (index, star) in _stars.indexed)
      if (star.art != null && star.presence > 0.02) index,
  ]..sort((a, b) => _stars[a].slot.compareTo(_stars[b].slot));

  /// Puts [index] in the middle, flying it in when it comes from the sky.
  void _bring(int index, {OrbitSpot? from}) {
    if (from == null || _still || _stars[index].art == null) {
      setState(() => _focus = index);
      return;
    }
    setState(() {
      _from = from;
      _flying = index;
    });
    unawaited(
      _flight.forward(from: 0).orCancel.then((_) {
        if (!mounted || _flying != index) return;
        setState(() {
          _focus = index;
          _flying = null;
        });
      }, onError: (_) {}),
    );
  }

  void _step(int by) {
    _stopChoosing();
    if (_stars.isEmpty) return;
    HapticFeedback.selectionClick();
    final wanted = _wanted;
    if (wanted.isEmpty) return;
    final place = wanted.indexOf(_focus);
    final next = place < 0 ? 0 : (place + by) % wanted.length;
    _speed = by * 1.1;
    _bring(wanted[next]);
  }

  void _pickTone(OrbitTone? tone) {
    _stopChoosing();
    HapticFeedback.selectionClick();
    setState(() => _tone = tone == _tone ? null : tone);
    final wanted = _wanted;
    if (wanted.isNotEmpty && !wanted.contains(_focus)) _bring(wanted.first);
    _speed = 1.4;
    unawaited(_findMore());
  }

  // ---- "Spin" ----

  void _stopChoosing() {
    _roulette?.cancel();
    if (_roulette != null) setState(() => _roulette = null);
  }

  /// Spins hard and runs through the titles, slower and slower, until one
  /// stays.
  void _choose() {
    final pool = [
      for (final (index, star) in _stars.indexed)
        if ((_tone == null || star.tone == _tone) && index != _focus) index,
    ]..shuffle();
    if (pool.isEmpty) return;
    _flying = null;
    if (_still) {
      _bring(pool.first);
      return;
    }
    const steps = 17;
    _speed = 5;
    void next(int step) {
      _roulette = Timer(
        Duration(milliseconds: 55 + (step * step * 1.25).round()),
        () {
          if (!mounted) return;
          _speed = 5 * math.pow(1 - step / steps, 1.4).toDouble() + _calm;
          final last = step == steps;
          last
              ? HapticFeedback.mediumImpact()
              : HapticFeedback.selectionClick();
          setState(() {
            _focus = pool[step % pool.length];
            if (last) _roulette = null;
          });
          if (!last) next(step + 1);
        },
      );
    }

    setState(() => next(0));
  }

  // ---- drawing ----

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: AppColorScheme.background,
      body: _stars.isEmpty ? _nothing(l10n) : _sky(l10n),
    );
  }

  Widget _nothing(AppLocalizations l10n) => SafeArea(
    child: Stack(
      children: [
        Center(
          child: _loading
              ? const CircularProgressIndicator()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_failed ? l10n.failedToLoad : l10n.orbitEmpty),
                    if (_failed)
                      TextButton(
                        onPressed: () => unawaited(_load()),
                        child: Text(l10n.retry),
                      ),
                  ],
                ),
        ),
        PositionedDirectional(
          top: 10,
          end: 16,
          child: AmberIconButton(
            icon: Icons.close_rounded,
            tooltip: l10n.close,
            onPressed: _leave,
          ),
        ),
      ],
    ),
  );

  void _leave() =>
      context.canPop() ? context.pop() : context.go(Destinations.home);

  Widget _sky(AppLocalizations l10n) {
    final star = _stars[_focus];
    final glow = _stars[_flying ?? _focus].tone?.color ?? AppColorScheme.accent;
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        final sky = OrbitSky(size: _size, among: _among);
        final wide = _size.width > _size.height;
        final coverHeight = wide
            ? _size.height * 0.46
            : math.min(_size.height * 0.29, _size.width * 0.62);
        final cover = Rect.fromCenter(
          center: sky.middle,
          width: coverHeight * 2 / 3,
          height: coverHeight,
        );
        return TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: glow),
          duration: const Duration(milliseconds: 600),
          builder: (context, color, _) => Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: _onDragStart,
                onPanUpdate: _onDrag,
                onPanEnd: _onDragEnd,
                onPanCancel: () => _dragging = false,
                onTapUp: _onTapUp,
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _SkyPainter(
                      state: this,
                      size: _size,
                      glow: color ?? glow,
                      ground: AppColorScheme.background,
                    ),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: cover,
                child: _middle(l10n, star, color ?? glow),
              ),
              if (_flying case final flying?)
                AnimatedBuilder(
                  animation: _flight,
                  builder: (context, _) {
                    final t = Curves.easeInOutCubic.transform(_flight.value);
                    // The short way round to standing straight.
                    final turn = math.atan2(
                      math.sin(_from!.turn),
                      math.cos(_from!.turn),
                    );
                    return Positioned.fromRect(
                      rect: Rect.lerp(_from!.rect, cover, t)!,
                      child: IgnorePointer(
                        child: Transform.rotate(
                          angle: turn * (1 - t),
                          child: RawImage(
                            image: _stars[flying].art,
                            fit: BoxFit.fill,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              for (final by in const [-1, 1])
                PositionedDirectional(
                  start: by < 0
                      ? math.max(8, (_size.width - cover.width) / 2 - 62)
                      : null,
                  end: by > 0
                      ? math.max(8, (_size.width - cover.width) / 2 - 62)
                      : null,
                  top: cover.center.dy - 22,
                  child: AmberIconButton(
                    // Both turn with the reading direction by themselves.
                    icon: by < 0
                        ? Icons.chevron_left_rounded
                        : Icons.chevron_right_rounded,
                    tooltip: by < 0 ? l10n.orbitPrevious : l10n.orbitNext,
                    onPressed: () => _step(by),
                  ),
                ),
              _header(l10n),
              _foot(l10n, star.item, wide),
            ],
          ),
        );
      },
    );
  }

  /// The picked poster, over everything that turns around it.
  Widget _middle(AppLocalizations l10n, _Star star, Color glow) {
    final url = amberPosterUrl(star.item, _images, width: 700);
    return Semantics(
      button: true,
      label: star.item.name,
      excludeSemantics: true,
      onTap: () => openAmberItem(context, star.item),
      child: AmberPressable(
        child: GestureDetector(
          onTap: () => openAmberItem(context, star.item),
          // A swipe turns the page: to the left where words run rightwards.
          onHorizontalDragEnd: (details) {
            final speed = details.primaryVelocity ?? 0;
            if (speed.abs() < 80) return;
            final rtl = Directionality.of(context) == TextDirection.rtl;
            _step((speed < 0) == rtl ? -1 : 1);
          },
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: glow.withValues(alpha: 0.42),
                  blurRadius: 70,
                  spreadRadius: 4,
                ),
                const BoxShadow(
                  color: Color(0x99000000),
                  blurRadius: 40,
                  offset: Offset(0, 18),
                ),
              ],
            ),
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: _choosing || _still ? 0 : 260),
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [...previous, ?current],
              ),
              child: ClipRRect(
                key: ValueKey(star.item.id),
                borderRadius: BorderRadius.circular(18),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: AppColorScheme.surface),
                    if (star.art != null)
                      RawImage(image: star.art, fit: BoxFit.fill),
                    // The sharp one isn't worth asking for while they run by.
                    if (url != null && !_choosing)
                      OfflineAwareImage(
                        imageUrl: url,
                        fit: BoxFit.cover,
                        placeholder: (_, _) => const SizedBox.shrink(),
                        errorWidget: (_, _, _) => const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(AppLocalizations l10n) {
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    return Align(
      alignment: Alignment.topCenter,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      spacing: 9,
                      children: [
                        const OrbitMark(size: 26),
                        Flexible(
                          child: Text(
                            l10n.orbitTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.headlineSmall?.copyWith(
                              color: on,
                              fontWeight: FontWeight.w800,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      l10n.orbitHint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(
                        color: on.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              AmberIconButton(
                icon: Icons.close_rounded,
                tooltip: l10n.close,
                onPressed: _leave,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _foot(AppLocalizations l10n, AggregatedItem item, bool wide) {
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final facts = [
      ...item.genres.take(2),
      if (item.productionYear != null) '${item.productionYear}',
    ].join(' · ');
    final counts = <OrbitTone, int>{};
    for (final star in _stars) {
      if (star.tone case final tone?) {
        counts.update(tone, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    // One or two posters make no sky.
    final tones = [
      for (final tone in OrbitTone.values)
        if ((counts[tone] ?? 0) >= 3) tone,
    ];
    final palette = tones.length < 2
        ? null
        // Seven colors are wider than a small phone.
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: _Palette(tones: tones, picked: _tone, onPick: _pickTone),
          );
    return Align(
      alignment: Alignment.bottomCenter,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, wide ? 12 : 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IgnorePointer(
                child: Column(
                  children: [
                    BidiText(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: text.headlineSmall?.copyWith(
                        color: on,
                        fontWeight: FontWeight.w800,
                        height: 1.3,
                      ),
                    ),
                    BidiText(
                      facts,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(
                        color: on.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              if (palette != null && !wide) ...[
                const SizedBox(height: 16),
                palette,
              ],
              SizedBox(height: wide ? 8 : 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 10,
                children: [
                  _Round(
                    label: _held ? l10n.orbitGo : l10n.orbitStop,
                    onTap: () {
                      _stopChoosing();
                      setState(() => _held = !_held);
                    },
                    child: Icon(
                      _held ? Icons.play_circle_outline : Icons.pause_rounded,
                      size: 24,
                      color: on,
                    ),
                  ),
                  if (palette != null && wide) Flexible(child: palette),
                  Flexible(
                    child: AmberPressable(
                      child: FilledButton.icon(
                        onPressed: () =>
                            unawaited(playOnDetails(context, item)),
                        style: FilledButton.styleFrom(
                          backgroundColor: on,
                          foregroundColor: AppColorScheme.background,
                          shape: const StadiumBorder(),
                          minimumSize: const Size(120, 52),
                          textStyle: text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        icon: const Icon(Icons.play_arrow_rounded, size: 26),
                        label: Text(
                          l10n.play,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  ListenableBuilder(
                    listenable: userDataSync,
                    builder: (context, _) {
                      final saved = userDataSync.apply(item).isFavorite;
                      return _Round(
                        label: l10n.favorite,
                        onTap: () => unawaited(
                          toggleFavorite(context, userDataSync.apply(item)),
                        ),
                        child: AmberMark(
                          kind: AmberMarkKind.list,
                          active: saved,
                          size: 26,
                          color: saved ? AppColorScheme.accent : on,
                        ),
                      );
                    },
                  ),
                  _Round(
                    label: l10n.orbitPickForMe,
                    onTap: _choosing ? null : _choose,
                    child: _SpinningIcon(running: _choosing),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Draws every poster where it is this frame, from the back to the front.
class _SkyPainter extends CustomPainter {
  _SkyPainter({
    required this.state,
    required this.size,
    required this.glow,
    required this.ground,
  }) : super(repaint: state._frame);

  final _AmberOrbitState state;
  final Size size;
  final Color glow;
  final Color ground;

  static const _whole = Rect.fromLTWH(
    0,
    0,
    _AmberOrbitState._artWidth,
    _AmberOrbitState._artWidth * 1.5,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final sky = OrbitSky(size: size, among: state._among);
    canvas
      ..clipRect(all)
      ..drawRect(
        all,
        Paint()
          ..shader = ui.Gradient.radial(sky.middle, size.shortestSide * 0.85, [
            glow.withValues(alpha: 0.5),
            glow.withValues(alpha: 0),
          ]),
      );
    final stars = state._stars;
    final paint = Paint()..filterQuality = FilterQuality.medium;
    for (final index in state._fromBack) {
      final star = stars[index];
      final spot = sky.spot(
        star.slot,
        state._spin,
        state._tilt,
        presence: star.presence,
      );
      if (!spot.rect.inflate(spot.rect.width / 2).overlaps(all)) continue;
      // Far ones are dark rather than see-through, which costs a layer each.
      final light = (255 * spot.light).round();
      paint.colorFilter = ui.ColorFilter.mode(
        Color.fromARGB(255, light, light, light),
        BlendMode.modulate,
      );
      canvas
        ..save()
        ..translate(spot.rect.center.dx, spot.rect.center.dy)
        ..rotate(spot.turn)
        ..drawImageRect(
          star.art!,
          _whole,
          Rect.fromCenter(
            center: Offset.zero,
            width: spot.rect.width,
            height: spot.rect.height,
          ),
          paint,
        )
        ..restore();
    }
    // Dark under the words.
    canvas.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          [
            ground.withValues(alpha: 0.94),
            ground.withValues(alpha: 0),
            ground.withValues(alpha: 0),
            ground.withValues(alpha: 0.88),
            ground,
          ],
          const [0.02, 0.24, 0.52, 0.72, 0.9],
        ),
    );
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.glow != glow || old.size != size;
}

/// Orbit's own sign: two rings in its colors, each with its star.
class OrbitMark extends StatelessWidget {
  final double size;

  const OrbitMark({super.key, this.size = 30});

  /// Once round the colors, ending on the first.
  static final colors = [
    for (final tone in OrbitTone.values)
      if (tone.hue != null) tone.color,
    OrbitTone.values.first.color,
  ];

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: const _RingsPainter());
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.center(Offset.zero);
    final rings = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width / 15
      ..shader = SweepGradient(colors: OrbitMark.colors)
          .createShader(Offset.zero & size);
    final star = Paint()..color = AppColors.white;
    final far = size.width * 0.42;
    canvas
      ..drawCircle(middle, far, rings)
      ..drawCircle(middle, far * 0.52, rings)
      ..drawCircle(middle, size.width / 15, star)
      ..drawCircle(middle + Offset(0, -far), size.width / 12, star)
      ..drawCircle(middle + Offset(far * 0.52, 0), size.width / 14, star);
  }

  @override
  bool shouldRepaint(_RingsPainter old) => false;
}

/// The colors there are posters of, after one that brings them all back.
class _Palette extends StatelessWidget {
  final List<OrbitTone> tones;
  final OrbitTone? picked;
  final ValueChanged<OrbitTone?> onPick;

  const _Palette({
    required this.tones,
    required this.picked,
    required this.onPick,
  });

  static String _name(OrbitTone? tone, AppLocalizations l10n) => switch (tone) {
    null => l10n.orbitEveryColor,
    OrbitTone.red => l10n.orbitColorRed,
    OrbitTone.amber => l10n.orbitColorAmber,
    OrbitTone.green => l10n.orbitColorGreen,
    OrbitTone.blue => l10n.orbitColorBlue,
    OrbitTone.violet => l10n.orbitColorViolet,
    OrbitTone.grey => l10n.orbitColorGrey,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final tone in [null, ...tones])
          Semantics(
            button: true,
            selected: tone == picked,
            label: _name(tone, l10n),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onPick(tone),
              child: SizedBox.square(
                dimension: 42,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    width: tone == picked ? 32 : 24,
                    height: tone == picked ? 32 : 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tone?.color,
                      gradient: tone != null
                          ? null
                          : SweepGradient(colors: [...OrbitMark.colors]),
                      border: Border.all(
                        color: tone == picked
                            ? AppColors.white
                            : AppColors.white.withValues(alpha: 0),
                        width: 2.5,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A round button of dark glass.
class _Round extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final Widget child;

  const _Round({required this.label, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) => AmberPressable(
    child: Tooltip(
      message: label,
      child: Material(
        color: AppColorScheme.onBackground.withValues(alpha: 0.14),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(dimension: 52, child: Center(child: child)),
        ),
      ),
    ),
  );
}

/// The die that turns while a title is being picked.
class _SpinningIcon extends StatelessWidget {
  final bool running;

  const _SpinningIcon({required this.running});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(begin: 0.0, end: running ? 6.0 : 0.0),
    duration: Duration(milliseconds: running ? 2600 : 0),
    curve: Curves.easeOutCubic,
    builder: (context, turns, child) =>
        Transform.rotate(angle: turns * math.pi, child: child),
    child: Icon(
      Icons.casino_rounded,
      size: 26,
      color: running ? AppColorScheme.accent : AppColorScheme.onBackground,
    ),
  );
}
