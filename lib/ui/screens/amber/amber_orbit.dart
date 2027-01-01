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

import '../../../booplayer/genre_names.dart';
import '../../../booplayer/orbit_sky.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../data/services/amber_catalog.dart';
import '../../../data/services/user_data_sync.dart';
import '../../../l10n/app_localizations.dart';
import '../../navigation/destinations.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_marks.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/focus/context_action.dart';
import '../../widgets/offline_aware_image.dart';

/// The library as posters winding around the picked one. A drag turns them, a
/// tap brings one to the middle, and a color keeps the posters that have it.
class AmberOrbit extends StatefulWidget {
  /// For tests. Read from the active server without them.
  final Future<List<AggregatedItem>> Function(int count)? load;
  final ImageApi? imageApi;
  final Future<ui.Image?> Function(String url)? picture;

  const AmberOrbit({super.key, this.load, this.imageApi, this.picture});

  @override
  State<AmberOrbit> createState() => _AmberOrbitState();
}

/// One title and what's known of its poster.
class _Star {
  _Star(this.item);

  final AggregatedItem item;

  /// The poster with its round corners and its edge, ready to paint.
  ui.Image? art;
  PosterTone? tone;

  /// Fades the poster in once it's here.
  double shown = 0;

  void drop() {
    art?.dispose();
    art = null;
    shown = 0;
  }
}

class _AmberOrbitState extends State<AmberOrbit>
    with SingleTickerProviderStateMixin {
  /// How many titles are read to begin with.
  static const _first = 90;

  /// A place for every poster there can be, turning and still. A color with
  /// fewer posters than this is looked for in more of the library, up to
  /// [_farthest] titles.
  static const _enough = 73;
  static const _farthest = 320;

  static const _ink = Color(0xFF08090B);

  late final AmberCatalog? _catalog = widget.load == null
      ? AmberCatalog(GetIt.instance<MediaServerClient>())
      : null;
  late final ImageApi _images = widget.imageApi ?? _catalog!.imageApi;

  /// Every title that was read, whether it's in the sky now or not.
  List<_Star> _stars = const [];
  bool _loading = true;
  bool _failed = false;

  /// The stars that belong here now, and which of them is in the middle.
  List<_Star> _deck = const [];
  int _place = 0;

  /// Who is in each place, counted from the middle outward. With fewer stars
  /// than places they come round again.
  List<_Star> _places = const [];

  /// Whether the ones in the sky are only there until one that fits is found.
  bool _waiting = true;

  OrbitTone? _tone;
  double? _hue;
  bool _onlyNew = false;
  bool _held = false;
  bool _still = false;

  // The turning. The painter listens to the frame alone, so a frame draws the
  // posters again and builds nothing.
  final _frame = ValueNotifier(0);
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  double _turn = OrbitSky.start;

  /// What's left of the push the last step gave.
  double _push = 0;
  Offset? _grab;
  double _grabbed = 0;
  double _wanted = 0;

  OrbitSky _sky = const OrbitSky(Rect.zero);
  ui.Image? _shadow;

  _Star get _focus => _deck[_place];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(
      _makeShadow().then((shadow) {
        if (!mounted) return shadow.dispose();
        setState(() => _shadow = shadow);
      }),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (!_ticker.isActive) unawaited(_ticker.start());
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    _shadow?.dispose();
    for (final star in _stars) {
      star.drop();
    }
    super.dispose();
  }

  // ---- reading the library ----

  Future<List<AggregatedItem>> _ask(int count) async =>
      await (widget.load?.call(count) ??
          _catalog!.ask(sortBy: 'Random', limit: count));

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final found = await _ask(_first);
      if (!mounted) return;
      final stars = [
        for (final item in found)
          if (_seen.add(item.id) && amberPosterUrl(item, _images) != null)
            _Star(item),
      ];
      setState(() {
        _stars = stars;
        _loading = false;
        _deal();
      });
      // A few at a time, the ones around the middle first: the server makes
      // each of these pictures when it's asked for.
      await (_reading = _dressAll(stars, (star) {
        if (star != null) _met(star);
        return mounted;
      }));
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

  /// The posters read to begin with, done once their colors are known.
  Future<void>? _reading;

  (OrbitTone?, double?, bool) get _pick => (_tone, _hue, _onlyNew);

  bool _fits(_Star star) {
    if (_onlyNew && userDataSync.apply(star.item).isPlayed) return false;
    final tone = star.tone;
    if (_hue case final hue?) {
      return tone?.hue != null && OrbitTone.hueGap(tone!.hue!, hue) < 20;
    }
    return _tone == null || tone?.tone == _tone;
  }

  /// Gathers the deck again and gives each place its star.
  void _deal() {
    final deck = [
      for (final star in _stars)
        if (_fits(star)) star,
    ];
    // Nothing yet: the old ones stay until the first one is found.
    _waiting = deck.isEmpty;
    if (_waiting) return;
    final now = _deck.isEmpty ? null : _focus;
    _deck = deck;
    _place = now == null ? 0 : math.max(0, deck.indexOf(now));
    // The middle one is a step behind the one beside it.
    _places = [
      for (var n = 1; n <= _enough; n++) deck[(_place + n) % deck.length],
    ];
    _tidy();
  }

  /// Takes a new star in without moving the others: it goes where one of them
  /// stands for the second time.
  void _welcome(_Star star) {
    if (_waiting) return _deal();
    _deck = [..._deck, star];
    final met = <_Star>{};
    final free = _places.indexWhere((each) => !met.add(each));
    if (free >= 0) _places = [..._places]..[free] = star;
  }

  /// Finds a place for [star] now that its color is known.
  void _met(_Star star) {
    if (!mounted) return star.drop();
    setState(() {
      if (_fits(star) && (_waiting || !_deck.contains(star))) {
        _welcome(star);
      }
      if (!_places.contains(star)) star.drop();
    });
  }

  /// Only what's in the sky keeps its picture; the rest are read again from
  /// the phone when they come back.
  void _tidy() {
    final here = _places.toSet();
    for (final star in _stars) {
      if (!here.contains(star)) star.drop();
    }
    unawaited(
      _dressAll([
        for (final star in here)
          if (star.art == null && star.tone != null) star,
      ], (_) => mounted),
    );
  }

  /// Changes what belongs here, and looks further when that leaves few.
  void _choose(VoidCallback change) {
    HapticFeedback.selectionClick();
    setState(() {
      change();
      _deal();
    });
    _give(4);
    unawaited(_findMore());
  }

  Future<void> _findMore() async {
    if (_searching) return;
    _searching = true;
    try {
      while (mounted &&
          _seen.length < _farthest &&
          (_tone != null || _hue != null || _onlyNew) &&
          _stars.where(_fits).length < _enough) {
        final sought = _pick;
        bool same() => mounted && sought == _pick;
        final fresh = [
          for (final item in await _ask(80))
            if (_seen.add(item.id) && amberPosterUrl(item, _images) != null)
              _Star(item),
        ];
        if (fresh.isEmpty) break;
        await _dressAll(fresh, (star) {
          if (star != null) {
            _stars = [..._stars, star];
            _met(star);
          }
          return same();
        });
        // Those that weren't reached before another color was picked can be
        // found again.
        for (final star in fresh) {
          if (!_stars.contains(star)) _seen.remove(star.item.id);
        }
      }
      final sought = _pick;
      await _reading;
      if (mounted && sought != _pick) {
        _searching = false;
        return await _findMore();
      }
      if (mounted && !_stars.any(_fits)) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).orbitNoColor)),
        );
        setState(() {
          _tone = _hue = null;
          _onlyNew = false;
          _deal();
        });
      }
    } catch (error) {
      debugPrint('[Orbit] Did not find more: $error');
    } finally {
      _searching = false;
    }
  }

  /// Reads the posters of [stars], six at a time, for as long as [onward] says
  /// so. It's asked before each one, with null, and told of each one read.
  Future<void> _dressAll(
    List<_Star> stars,
    bool Function(_Star? read) onward,
  ) async {
    final waiting = stars.iterator;
    await Future.wait([
      for (var i = 0; i < 6; i++)
        () async {
          while (onward(null) && waiting.moveNext()) {
            final star = waiting.current;
            await _dress(star);
            onward(star);
          }
        }(),
    ]);
  }

  /// Reads a star's poster, rounds its corners and finds its color.
  Future<void> _dress(_Star star) async {
    final url = amberPosterUrl(star.item, _images, width: 300);
    if (url == null) return;
    final image = await (widget.picture ?? _picture)(url);
    if (image == null) return;
    try {
      if (!mounted) return;
      final art = await _frameArt(image);
      final tone = await _readTone(image);
      if (!mounted) return art.dispose();
      setState(() {
        star.art?.dispose();
        star.art = art;
        star.tone = tone;
      });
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

  /// The middle of a picture that isn't two by three.
  static Rect _crop(ui.Image image) {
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

  static Future<ui.Image> _draw(
    double width,
    double height,
    void Function(Canvas canvas) draw,
  ) {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder, Rect.fromLTWH(0, 0, width, height)));
    final picture = recorder.endRecording();
    return picture
        .toImage(width.ceil(), height.ceil())
        .whenComplete(picture.dispose);
  }

  /// A poster's own size with the light line around it, and how finely it's
  /// kept.
  static final _framed = Rect.fromCenter(
    center: Offset.zero,
    width: OrbitSky.poster.width + 2,
    height: OrbitSky.poster.height + 2,
  );
  static const _fine = 2.2;

  static Future<ui.Image> _frameArt(ui.Image image) =>
      _draw(_framed.width * _fine, _framed.height * _fine, (canvas) {
        canvas
          ..scale(_fine)
          ..translate(-_framed.left, -_framed.top);
        final poster = RRect.fromRectAndRadius(
          _framed.deflate(1),
          const Radius.circular(8),
        );
        canvas
          ..save()
          ..clipRRect(poster)
          ..drawImageRect(
            image,
            _crop(image),
            poster.outerRect,
            Paint()..filterQuality = FilterQuality.medium,
          )
          ..restore()
          ..drawRRect(
            poster.inflate(0.5),
            Paint()
              ..style = PaintingStyle.stroke
              ..color = const Color(0x33FFFFFF),
          );
      });

  static Future<PosterTone?> _readTone(ui.Image image) async {
    final small = await _draw(
      20,
      30,
      (canvas) => canvas.drawImageRect(
        image,
        _crop(image),
        const Rect.fromLTWH(0, 0, 20, 30),
        Paint()..filterQuality = FilterQuality.medium,
      ),
    );
    final data = await small.toByteData();
    small.dispose();
    return data == null ? null : PosterTone.read(Uint8List.sublistView(data));
  }

  /// The shadow every poster throws, hollow where the poster itself is.
  static final _shade = _framed.inflate(40).translate(0, 10);

  static Future<ui.Image> _makeShadow() =>
      _draw(_shade.width, _shade.height, (canvas) {
        final poster = RRect.fromRectAndRadius(
          _framed.deflate(1),
          const Radius.circular(8),
        );
        canvas
          ..translate(-_shade.left, -_shade.top)
          ..drawRRect(
            poster.shift(const Offset(0, 10)),
            Paint()
              ..color = const Color(0x55000000)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
          )
          ..drawRRect(poster, Paint()..blendMode = BlendMode.clear);
      });

  // ---- turning ----

  void _onTick(Duration now) {
    final seconds = math.min(0.05, (now - _last).inMicroseconds / 1e6);
    _last = now;
    if (_deck.isEmpty) return;
    var moved = false;
    if (_grab != null) {
      final left = _wanted - _turn;
      if (left.abs() > 0.0002) {
        _turn += left * (1 - math.exp(-seconds / 0.07));
        moved = true;
      }
    } else {
      if (!_held && !_still) {
        _turn += OrbitSky.drift * seconds;
        moved = true;
      }
      if (_push != 0) {
        final now = _push.abs() < 0.0005 || _still
            ? _push
            : _push * (1 - math.exp(-seconds / OrbitSky.settle));
        _push -= now;
        _turn += now;
        moved = true;
      }
    }
    for (final star in _places) {
      if (star.art == null || star.shown == 1) continue;
      star.shown = math.min(1, star.shown + seconds * 3.5);
      moved = true;
    }
    if (moved) _frame.value++;
  }

  /// Turns it on by [steps], at most six.
  void _give(int steps) => _push += OrbitSky.step * steps.clamp(-6, 6);

  /// Moves [steps] titles on, or back.
  void _step(int steps) {
    if (_deck.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _place = (_place + steps) % _deck.length);
    _give(steps);
  }

  void _shuffle() {
    if (_deck.length < 2) return;
    HapticFeedback.mediumImpact();
    final far = 1 + math.Random().nextInt(_deck.length - 1);
    setState(() => _place = (_place + far) % _deck.length);
    _give(5);
  }

  void _onDragStart(DragStartDetails details) {
    _grab = details.globalPosition;
    _grabbed = _wanted = _turn;
    _push = 0;
  }

  void _onDrag(DragUpdateDetails details) {
    final far = details.globalPosition - _grab!;
    _wanted = _grabbed + far.dx * 0.0049 + far.dy * 0.0019;
  }

  void _onDragEnd(DragEndDetails details) {
    final far = details.globalPosition - _grab!;
    _grab = null;
    final sideways = far.dx.abs() >= far.dy.abs();
    final length = sideways ? far.dx : far.dy;
    if (length.abs() < 12) return;
    // The next one comes from the side the words run to.
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final on = length < 0 != (sideways && rtl);
    _step((on ? 1 : -1) * math.max(1, (length.abs() / 100).round()));
  }

  void _onTapUp(TapUpDetails details) {
    if (_deck.isEmpty) return;
    final n = _sky.at(details.localPosition, _turn);
    if (n == null) return;
    final place = _deck.indexOf(_places[n - 1]);
    if (place < 0 || place == _place) return;
    HapticFeedback.lightImpact();
    final far = place - _place;
    setState(() => _place = place);
    _give(far);
  }

  void _leave() =>
      context.canPop() ? context.pop() : context.go(Destinations.home);

  Future<void> _pickHue() async {
    HapticFeedback.selectionClick();
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: AppColorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _HueSheet(
        hue: _hue ?? _focus.tone?.hue ?? 38,
        onPick: (hue) => _choose(() {
          _hue = hue;
          _tone = null;
        }),
      ),
    );
  }

  // ---- drawing ----

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: _ink,
      body: _deck.isEmpty
          ? _nothing(l10n)
          : LayoutBuilder(
              builder: (context, constraints) =>
                  _page(l10n, constraints.biggest),
            ),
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
        PositionedDirectional(top: 12, end: 12, child: _close(l10n)),
      ],
    ),
  );

  Widget _close(AppLocalizations l10n) => _Dot(
    label: l10n.close,
    size: 38,
    onTap: _leave,
    child: const Icon(Icons.close_rounded, size: 20, color: AppColors.white),
  );

  Widget _page(AppLocalizations l10n, Size size) {
    // A phone's sky is about twice as high as it's wide, and reaches down to
    // the buttons. A tablet's is nearly square around the picked one.
    final safe = MediaQuery.paddingOf(context);
    final bottom = size.height - safe.bottom / 2;
    final room = bottom - safe.top;
    final wide = OrbitSky(Offset.zero & size).wide;
    final Rect page, world;
    if (wide) {
      page = Rect.fromLTRB(0, safe.top, size.width, bottom);
      final sky = Size(
        math.min(size.width, 1240),
        math.min(room, size.width * 1.05),
      );
      world = Rect.fromLTWH(
        (size.width - sky.width) / 2,
        safe.top + (room - sky.height) * 0.4,
        sky.width,
        sky.height,
      );
    } else {
      final height = math.min(room, size.width * 2.05);
      page = world = Rect.fromLTRB(0, bottom - height, size.width, bottom);
    }
    _sky = OrbitSky(world, wide: wide);
    final star = _focus;
    final light = star.tone?.light ?? AppColorScheme.accent;
    final cover = Rect.fromCenter(
      center: _sky.middle,
      width: _sky.cover.width,
      height: _sky.cover.height,
    );
    final arrow = _sky.wide ? 42.0 : 37.0;
    final gap = (world.width * 0.03).clamp(15.0, 46.0);
    Widget arrowTo(int by) => PositionedDirectional(
      start: by < 0 ? cover.left - gap - arrow - _Dot.reach(arrow) : null,
      end: by > 0
          ? size.width - cover.right - gap - arrow - _Dot.reach(arrow)
          : null,
      top: cover.center.dy - arrow / 2 - _Dot.reach(arrow),
      child: _Dot(
        label: by < 0 ? l10n.orbitPrevious : l10n.orbitNext,
        size: arrow,
        onTap: () => _step(by),
        // Both turn with the reading direction by themselves.
        child: Icon(
          by < 0 ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
          size: arrow * 0.6,
          color: AppColors.white,
        ),
      ),
    );
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: light),
      duration: const Duration(milliseconds: 500),
      builder: (context, color, posters) => Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: _GlowPainter(world, color ?? light)),
          posters!,
          Positioned.fromRect(
            rect: cover,
            child: _cover(l10n, star, color ?? light),
          ),
          arrowTo(-1),
          arrowTo(1),
          _header(l10n, math.max(page.top, safe.top)),
          _foot(l10n, page, size, star.item),
          if (wide)
            PositionedDirectional(
              start: 19,
              bottom: size.height - page.bottom + 19,
              child: _hold(l10n),
            ),
        ],
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: _onDragStart,
        onPanUpdate: _onDrag,
        onPanEnd: _onDragEnd,
        onPanCancel: () => _grab = null,
        onTapUp: _onTapUp,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                painter: _StillPainter(
                  sky: _sky,
                  art: [
                    for (var n = 0; n < OrbitSky.still; n++)
                      _places[_sky.count + n].art,
                  ],
                ),
              ),
            ),
            RepaintBoundary(
              child: CustomPaint(painter: _TurningPainter(this, _sky)),
            ),
            IgnorePointer(
              child: CustomPaint(
                painter: _ShadePainter(page, world, wide: wide),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The picked poster, over everything that turns around it.
  Widget _cover(AppLocalizations l10n, _Star star, Color light) {
    final url = amberPosterUrl(star.item, _images, width: 700);
    return Semantics(
      button: true,
      label: star.item.name,
      excludeSemantics: true,
      onTap: () => openAmberItem(context, star.item),
      child: GestureDetector(
        onTap: () => openAmberItem(context, star.item),
        onPanStart: _onDragStart,
        onPanUpdate: _onDrag,
        onPanEnd: _onDragEnd,
        onPanCancel: () => _grab = null,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFF060709),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(color: light.withValues(alpha: 0.38), blurRadius: 80),
              const BoxShadow(
                color: Color(0x88000000),
                blurRadius: 60,
                offset: Offset(0, 20),
              ),
              const BoxShadow(color: Color(0x66FFFFFF), spreadRadius: 1),
            ],
          ),
          child: AnimatedSwitcher(
            duration: Duration(milliseconds: _still ? 0 : 260),
            layoutBuilder: (current, previous) =>
                Stack(fit: StackFit.expand, children: [...previous, ?current]),
            child: ClipRRect(
              key: ValueKey(star.item.id),
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: Color(0xFF060709)),
                  // Without the line that's drawn around the small one.
                  if (star.art != null)
                    Transform.scale(
                      scale: 1.03,
                      child: RawImage(image: star.art, fit: BoxFit.fill),
                    ),
                  if (url != null)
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
    );
  }

  Widget _header(AppLocalizations l10n, double top) {
    final text = Theme.of(context).textTheme;
    final large = _sky.world.width >= 1000;
    return Positioned(
      left: 0,
      right: 0,
      top: top,
      child: Padding(
        padding: large
            ? const EdgeInsetsDirectional.fromSTEB(30, 18, 18, 0)
            : const EdgeInsetsDirectional.fromSTEB(18, 12, 12, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 11,
                    children: [
                      Row(
                        spacing: 9,
                        children: [
                          OrbitMark(
                            size: large ? 27 : 23,
                            color: AppColorScheme.accent,
                          ),
                          Flexible(
                            child: Text(
                              l10n.orbitTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.titleLarge?.copyWith(
                                color: AppColors.white,
                                fontSize: large ? 27 : 23,
                                fontWeight: FontWeight.w800,
                                height: 1.2,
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
                          color: const Color(0xFFC5C6CF),
                          fontSize: _sky.wide ? 13 : 12,
                          fontWeight: FontWeight.w600,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _Pill(
              label: l10n.orbitNotSeen,
              icon: Icons.play_circle_outline_rounded,
              on: _onlyNew,
              onTap: () => _choose(() => _onlyNew = !_onlyNew),
            ),
            _close(l10n),
          ],
        ),
      ),
    );
  }

  /// Holds the turning still, or lets it go on.
  Widget _hold(AppLocalizations l10n) => _Dot(
    label: _held ? l10n.orbitGo : l10n.orbitStop,
    size: _sky.wide ? 38 : 34,
    onTap: () => setState(() => _held = !_held),
    child: Icon(
      _held ? Icons.play_arrow_rounded : Icons.pause_rounded,
      size: 18,
      color: AppColors.white,
    ),
  );

  Widget _foot(
    AppLocalizations l10n,
    Rect page,
    Size size,
    AggregatedItem item,
  ) {
    final wide = _sky.wide;
    final large = _sky.world.width >= 1000;
    final gap = (page.height * 0.0216).clamp(10.0, 21.0);
    final choices = [
      _Dot(
        label: l10n.orbitOwnColor,
        size: wide ? 40 : 32,
        reachable: wide ? 46 : 38,
        filled: true,
        onTap: () => unawaited(_pickHue()),
        child: const _Rainbow(size: 20),
      ),
      _Dot(
        label: l10n.orbitShuffle,
        size: wide ? 36 : 32,
        reachable: wide ? 42 : 38,
        filled: true,
        onTap: _shuffle,
        child: const Icon(
          Icons.shuffle_rounded,
          size: 16,
          color: AppColors.white,
        ),
      ),
    ];
    final main = [
      ConstrainedBox(
        constraints: BoxConstraints(maxWidth: page.width - 193),
        child: _MainButton(
          label: l10n.details,
          onTap: () => openAmberItem(context, item),
        ),
      ),
      const SizedBox(width: 10),
      _save(l10n, item),
    ];
    return Positioned(
      left: 0,
      right: 0,
      bottom: size.height - page.bottom + page.height * (wide ? 0.04 : 0.05),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IgnorePointer(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: page.width * 0.05),
              child: Column(
                spacing: 5,
                children: [
                  BidiText(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: AppColors.white,
                      fontSize: (_sky.world.width * 0.03).clamp(22, 36),
                      fontWeight: FontWeight.w800,
                      height: 1.22,
                    ),
                  ),
                  _facts(l10n, item),
                ],
              ),
            ),
          ),
          SizedBox(height: large ? gap - 6 : gap + 14),
          _Palette(
            tone: _tone,
            // A hue of one's own lights none of these.
            none: _hue != null,
            size: large ? 33 : 28,
            onPick: (tone) => _choose(() {
              _tone = tone;
              _hue = null;
            }),
          ),
          SizedBox(height: gap - 6),
          SizedBox(
            height: 44,
            child: wide
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [...main, const SizedBox(width: 7), ...choices],
                  )
                : Row(
                    children: [
                      const SizedBox(width: 8),
                      _hold(l10n),
                      const Spacer(flex: 39),
                      ...main,
                      const Spacer(flex: 54),
                      ...choices,
                      const SizedBox(width: 3),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// Its year, kind, genre and rating, a dot between them.
  Widget _facts(AppLocalizations l10n, AggregatedItem item) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: const Color(0xFFC6C7CB),
      fontSize: 11,
      fontWeight: FontWeight.w600,
      height: 1.5,
    );
    final facts = [
      if (item.productionYear case final year?) Text('$year', style: style),
      Text(item.type == 'Series' ? l10n.orbitShow : l10n.movie, style: style),
      if (item.genres.firstOrNull case final genre?)
        Text(
          genreWords(genre, l10n.localeName),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      if (item.communityRating case final rating?)
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 3,
          children: [
            Icon(Icons.star_rounded, size: 14, color: style?.color),
            Text(rating.toStringAsFixed(1), style: style),
          ],
        ),
    ];
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final (i, fact) in facts.indexed) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11),
              child: Text('·', style: style),
            ),
          Flexible(child: fact),
        ],
      ],
    );
  }

  Widget _save(AppLocalizations l10n, AggregatedItem item) => ListenableBuilder(
    listenable: userDataSync,
    builder: (context, _) {
      final saved = userDataSync.apply(item).isFavorite;
      return _Dot(
        label: l10n.favorite,
        size: 44,
        onTap: () =>
            unawaited(toggleFavorite(context, userDataSync.apply(item))),
        child: AmberMark(
          kind: AmberMarkKind.list,
          active: saved,
          size: 22,
          color: saved ? AppColorScheme.accent : AppColors.white,
        ),
      );
    },
  );
}

/// The light the picked poster throws on the page.
class _GlowPainter extends CustomPainter {
  const _GlowPainter(this.world, this.light);

  final Rect world;
  final Color light;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(world.center.dx, world.top + world.height * 0.44)
      ..scale(world.width * 0.4596, world.height * 0.5148)
      ..drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = ui.Gradient.radial(Offset.zero, 1, [
            light.withValues(alpha: 0.38),
            light.withValues(alpha: 0),
          ]),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.light != light || old.world != world;
}

/// The posters that lie behind and never move, all of them faint.
class _StillPainter extends CustomPainter {
  const _StillPainter({required this.sky, required this.art});

  final OrbitSky sky;
  final List<ui.Image?> art;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.saveLayer(
      Offset.zero & size,
      Paint()..color = const Color.fromRGBO(0, 0, 0, 0.38),
    );
    for (final (n, image) in art.indexed) {
      _poster(canvas, sky.stillSpot(n), image, 1);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StillPainter old) =>
      old.sky.world != sky.world || !listEquals(old.art, art);
}

/// The posters that turn, from the one nearest to the middle outward.
class _TurningPainter extends CustomPainter {
  _TurningPainter(this.state, this.sky) : super(repaint: state._frame);

  final _AmberOrbitState state;
  final OrbitSky sky;

  @override
  void paint(Canvas canvas, Size size) {
    final page = (Offset.zero & size).inflate(sky.world.width * 0.3);
    canvas.clipRect(Offset.zero & size);
    for (var n = 1; n <= sky.count; n++) {
      final spot = sky.spot(n, state._turn);
      if (!page.contains(spot.center)) continue;
      final star = state._places[n - 1];
      _poster(canvas, spot, star.art, star.shown, shadow: state._shadow);
    }
  }

  @override
  bool shouldRepaint(_TurningPainter old) => true;
}

/// Draws one poster in its place, over a dark card while it's on its way.
void _poster(
  Canvas canvas,
  OrbitSpot spot,
  ui.Image? art,
  double shown, {
  ui.Image? shadow,
}) {
  Paint faint(double by) => Paint()
    ..color = Color.fromRGBO(255, 255, 255, spot.light * by)
    ..filterQuality = FilterQuality.medium;
  final here = art == null ? 0.0 : shown;
  canvas
    ..save()
    ..transform(spot.transform.storage);
  if (shadow != null) {
    canvas.drawImage(shadow, _AmberOrbitState._shade.topLeft, faint(1));
  }
  if (here < 1) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        _AmberOrbitState._framed.deflate(1),
        const Radius.circular(8),
      ),
      Paint()
        ..color = const Color(0xFF14161A)
            .withValues(alpha: spot.light * (1 - here)),
    );
  }
  if (art != null && here > 0) {
    canvas.drawImageRect(
      art,
      Rect.fromLTWH(0, 0, art.width.toDouble(), art.height.toDouble()),
      _AmberOrbitState._framed,
      faint(here),
    );
  }
  canvas.restore();
}

/// Darkens the top and the bottom, where the words are.
class _ShadePainter extends CustomPainter {
  const _ShadePainter(this.page, this.world, {required this.wide});

  final Rect page;
  final Rect world;
  final bool wide;

  @override
  void paint(Canvas canvas, Size size) {
    if (wide) {
      // A little around the picked one too, where there's room between it and
      // the nearest posters.
      canvas
        ..save()
        ..translate(world.center.dx, world.top + world.height * 0.47)
        ..scale(world.width * 0.7071, world.height * 0.7495)
        ..drawCircle(
          Offset.zero,
          0.44,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset.zero,
              0.44,
              const [Color(0xD108090B), Color(0x0008090B)],
              const [0.25, 1],
            ),
        )
        ..restore();
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          page.topCenter,
          page.bottomCenter,
          wide
              ? const [
                  Color(0xDE050608),
                  Color(0x00050608),
                  Color(0x00050608),
                  Color(0xDB050608),
                  Color(0xFF060609),
                ]
              : const [
                  Color(0xFA050609),
                  Color(0x00050609),
                  Color(0x00060709),
                  Color(0xDE060709),
                  Color(0xFF08080A),
                ],
          wide
              ? const [0, 0.2, 0.54, 0.76, 1]
              : const [0, 0.21, 0.5, 0.73, 0.95],
        ),
    );
  }

  @override
  bool shouldRepaint(_ShadePainter old) =>
      old.page != page || old.world != world || old.wide != wide;
}

/// A round button of dark glass, easier to hit than it looks.
class _Dot extends StatelessWidget {
  final String label;
  final double size;
  final double? reachable;
  final bool filled;
  final VoidCallback onTap;
  final Widget child;

  const _Dot({
    required this.label,
    required this.size,
    required this.onTap,
    required this.child,
    this.reachable,
    this.filled = false,
  });

  /// What's added around one of [size] for a finger.
  static double reach(double size) => math.max(0, (44 - size) / 2);

  @override
  Widget build(BuildContext context) => AmberPressable(
    child: Tooltip(
      message: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Semantics(
          button: true,
          child: SizedBox.square(
            dimension: math.max(size, reachable ?? 44),
            child: Center(
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: filled
                      ? const Color(0xFF15171C)
                      : const Color(0x9C15171C),
                  border: Border.all(color: const Color(0x36FFFFFF)),
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The pill at the top that leaves only what wasn't watched.
class _Pill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool on;
  final VoidCallback onTap;

  const _Pill({
    required this.label,
    required this.icon,
    required this.on,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ink = on ? AppColorScheme.accent : AppColors.white;
    return AmberPressable(
      child: Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            height: 44,
            child: Center(
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xAD141519),
                  borderRadius: BorderRadius.circular(100),
                  border: Border.all(
                    color: on
                        ? AppColorScheme.accent.withValues(alpha: 0.6)
                        : const Color(0x33FFFFFF),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Icon(icon, size: 17, color: ink),
                    Text(
                      label,
                      maxLines: 1,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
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
}

/// The one button that's filled.
class _MainButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _MainButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => AmberPressable(
    child: FilledButton.icon(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: AppColorScheme.accent,
        foregroundColor: AppColorScheme.onAccent,
        shape: const StadiumBorder(),
        minimumSize: const Size(94, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(fontSize: 14, fontWeight: FontWeight.w800),
      ),
      icon: const Icon(Icons.info_outline_rounded, size: 18),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
  );
}

/// The colors posters are kept by, after one that brings them all back.
class _Palette extends StatelessWidget {
  final OrbitTone? tone;
  final bool none;
  final double size;
  final ValueChanged<OrbitTone?> onPick;

  const _Palette({
    required this.tone,
    required this.none,
    required this.size,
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
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final each in [null, ...OrbitTone.values])
            Semantics(
              button: true,
              selected: !none && each == tone,
              label: _name(each, l10n),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onPick(each),
                child: SizedBox(
                  width: size + 11,
                  height: size + 12,
                  child: Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: size + 10,
                      height: size + 10,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          width: 2,
                          color: AppColors.white.withValues(
                            alpha: !none && each == tone ? 1 : 0,
                          ),
                        ),
                      ),
                      child: each == null
                          ? _Rainbow(size: size)
                          : Container(
                              width: size,
                              height: size,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: each.color,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Every color at once.
class _Rainbow extends StatelessWidget {
  final double size;

  const _Rainbow({required this.size});

  static const colors = [
    Color(0xFFEEA2AF),
    Color(0xFFF3D87C),
    Color(0xFF96FA7F),
    Color(0xFF3CEDC9),
    Color(0xFF7A99FB),
    Color(0xFFC977FE),
    Color(0xFFEEA2AF),
  ];

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: SweepGradient(
        colors: colors,
        transform: GradientRotation(-math.pi / 2),
      ),
    ),
  );
}

/// Picks any color there is.
class _HueSheet extends StatefulWidget {
  final double hue;
  final ValueChanged<double> onPick;

  const _HueSheet({required this.hue, required this.onPick});

  @override
  State<_HueSheet> createState() => _HueSheetState();
}

class _HueSheetState extends State<_HueSheet> {
  late double _hue = widget.hue;

  Color get _color => HSVColor.fromAHSV(1, _hue, 0.71, 0.93).toColor();

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 22,
        children: [
          Text(
            AppLocalizations.of(context).orbitOwnColor,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.centerStart,
                    end: AlignmentDirectional.centerEnd,
                    colors: [
                      for (var hue = 0; hue <= 360; hue += 30)
                        HSVColor.fromAHSV(1, hue % 360, 0.71, 0.93).toColor(),
                    ],
                  ),
                ),
              ),
              SliderTheme(
                data: SliderThemeData(
                  trackHeight: 16,
                  activeTrackColor: Colors.transparent,
                  inactiveTrackColor: Colors.transparent,
                  thumbColor: _color,
                  overlayColor: _color.withValues(alpha: 0.2),
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 14,
                  ),
                ),
                child: Slider(
                  value: _hue,
                  max: 359,
                  onChanged: (hue) => setState(() => _hue = hue),
                  onChangeEnd: widget.onPick,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Orbit's own sign: a small world and two moons on the way round it.
class OrbitMark extends StatelessWidget {
  final double size;

  /// One color for all of it. Without one it wears every color.
  final Color? color;

  const OrbitMark({super.key, this.size = 30, this.color});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _MarkPainter(color));
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.color);

  final Color? color;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.width / 12;
    if (color case final color?) {
      line.color = color;
    } else {
      line.shader = const SweepGradient(colors: _Rainbow.colors)
          .createShader(Offset.zero & size);
    }
    final middle = size.center(Offset.zero);
    final far = size.width * 0.415;
    Offset at(double angle) =>
        middle + Offset(math.cos(angle), math.sin(angle)) * far;
    // The way round stops short of each moon.
    const moon = -math.pi / 4, room = 0.38;
    final way = Rect.fromCircle(center: middle, radius: far);
    canvas
      ..drawCircle(middle, size.width * 0.125, line)
      ..drawCircle(at(moon), size.width * 0.083, line)
      ..drawCircle(at(moon + math.pi), size.width * 0.083, line)
      ..drawArc(way, moon + room, math.pi - room * 2, false, line)
      ..drawArc(way, moon + math.pi + room, math.pi - room * 2, false, line);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}
