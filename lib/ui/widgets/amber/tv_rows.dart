import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi;

import '../../../data/models/aggregated_item.dart';
import '../../../data/services/amber_catalog.dart';
import '../../../data/viewmodels/amber_home_view_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../../util/focus/dpad_keys.dart';
import '../../../util/tv_ui_scale.dart';
import '../../navigation/route_lifecycle_observer.dart';
import '../bidi_text.dart';
import '../focus/context_action.dart';
import '../focus/context_menu_sheet.dart';
import '../focus/locked_focus_row.dart';
import '../left_sidebar.dart';
import '../navigation_layout.dart';
import '../overlay_sheet.dart';
import 'amber_cards.dart';
import 'amber_surface.dart';
import 'tv_banner.dart';
import 'tv_growing_question.dart';
import 'tv_growth.dart';
import 'tv_row_motion.dart';
import 'tv_soft_edge.dart';

/// One card of a row that isn't one after the other: where it stands, and what
/// it does.
class TvSpot {
  /// Measured from the side the page reads from.
  final Rect at;
  final Object entry;
  final Widget child;
  final VoidCallback onOpen;
  final VoidCallback? onHold;

  const TvSpot({
    required this.at,
    required this.entry,
    required this.child,
    required this.onOpen,
    this.onHold,
  });
}

/// One row of a page for a remote.
class TvRow {
  /// What it's known by while the page fills in around it.
  final Object id;

  /// None for a row that says what it is by itself.
  final String? title;

  /// Said quietly beside the title.
  final String? note;
  final double cardWidth;

  /// The whole of a card, with the words under it.
  final double cardHeight;

  /// How much of [cardHeight] is the picture, for the arrow at the end to
  /// stand in the middle of.
  final double artHeight;
  final List<Object> entries;
  final Widget Function(BuildContext context, Object entry, int index) card;
  final void Function(Object entry) onOpen;

  /// A long press.
  final void Function(Object entry)? onHold;

  /// Opens the whole list, from the arrow at the end of the row.
  final VoidCallback? onAll;

  /// The picture that colors the page while the remote is on [entry].
  final String? Function(Object entry)? art;

  /// Told which card the remote is on, for a list that reads on.
  final ValueChanged<int>? onReached;

  /// How many times as large the row is while the remote is on it.
  final double most;

  /// Whether the cards are numbered, which takes room before each of them.
  final bool numbered;

  /// Says all there is about a title, for cards that open beside their picture
  /// on the first press and go to its page on the second.
  final TvOpens? opens;

  /// The corners of its pictures, when they aren't the ones every card has.
  final BorderRadius? radius;

  /// The cards of a row that isn't one after the other, in place of [entries].
  final List<TvSpot>? spots;

  const TvRow({
    required this.id,
    required this.title,
    this.note,
    required this.cardWidth,
    required this.cardHeight,
    required this.artHeight,
    required this.entries,
    required this.card,
    required this.onOpen,
    this.onHold,
    this.onAll,
    this.art,
    this.onReached,
    this.most = 1,
    this.numbered = false,
    this.opens,
    this.radius,
  }) : spots = null;

  /// A row [height] tall with its cards at [spots].
  TvRow.spots({
    required this.id,
    this.title,
    required double height,
    required List<TvSpot> this.spots,
    this.art,
  }) : note = null,
       cardWidth = 0,
       cardHeight = height,
       artHeight = height,
       entries = [for (final spot in spots) spot.entry],
       card = _nothing,
       onOpen = _ignored,
       onHold = null,
       onAll = null,
       onReached = null,
       most = 1,
       numbered = false,
       opens = null,
       radius = null;

  static Widget _nothing(BuildContext _, Object _, int _) => const SizedBox();
  static void _ignored(Object _) {}

  /// How much larger each kind of card gets.
  static const double posterGrows = 1.91;
  static const double numberedGrows = 1.5;
  static const double wideGrows = 1.49;
  static const double tileGrows = 1.33;

  /// How wide the card at [index] is among the other rows.
  double widthOf(int index) =>
      numbered ? AmberNumbered.widthOf(index + 1, cardWidth) : cardWidth;

  /// The room before its picture, in pictures.
  double leadOf(int index) => numbered ? AmberNumbered.roomOf(index + 1) : 0;

  /// A row of titles as posters.
  static TvRow posters(
    BuildContext context, {
    required Object id,
    required String title,
    String? note,
    required List<AggregatedItem> items,
    required ImageApi Function(AggregatedItem item) apiOf,
    VoidCallback? onAll,
    ValueChanged<int>? onReached,
    VoidCallback? onChanged,
    bool ranked = false,
    bool numbered = false,
    bool square = false,
    TvOpens? opens,
  }) {
    final width = numbered ? numberedWidth : posterWidth;
    final art = width * (square ? 1 : 1.5);
    return TvRow(
      id: id,
      title: title,
      note: note,
      most: numbered ? numberedGrows : posterGrows,
      numbered: numbered,
      opens: opens,
      cardWidth: width,
      cardHeight: art + captionOf(context),
      artHeight: art,
      entries: items,
      onAll: onAll,
      onReached: onReached,
      art: (entry) {
        final item = entry as AggregatedItem;
        return amberBackdropUrl(item, apiOf(item)) ??
            amberPosterUrl(item, apiOf(item));
      },
      onOpen: (entry) => openAmberItem(context, entry as AggregatedItem),
      onHold: (entry) => unawaited(
        showContextMenu(context, entry as AggregatedItem, onChanged: onChanged),
      ),
      card: (_, entry, index) {
        final poster = AmberPosterCard(
          item: entry as AggregatedItem,
          imageApi: apiOf(entry),
          square: square,
          rank: ranked ? index + 1 : null,
        );
        return numbered
            ? AmberNumbered(rank: index + 1, child: poster)
            : poster;
      },
    );
  }

  static final double posterWidth = tvPx(178);
  static final double numberedWidth = tvPx(200);
  static final double bigWidth = tvPx(760);
  static final double wideWidth = tvPx(376);

  /// What a card's two lines take under its picture.
  static double captionOf(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(AmberPosterCard.captionHeight) +
      amberTvCaptionGap -
      3;
}

/// What a card needs to open beside its picture.
typedef TvOpens = ({
  ImageApi Function(AggregatedItem item) apiOf,
  Future<WholeTitle> Function(AggregatedItem item) whole,
});

/// The room the icon column takes at the side every page reads from.
final double tvRailWidth = tvPx(124);

/// The room a page keeps at its other edge.
final double tvSide = tvPx(80);

/// The arrow at the end of a row.
class _All {
  const _All();
}

/// A page of rows for a remote: one card at a time holds the gold ring, the
/// row it's in moves to the top, and the page takes its color.
class TvRowsPage extends StatefulWidget {
  final List<TvRow> rows;

  /// What stands over the rows and fills most of the screen, if anything does.
  final Widget? head;
  final double headHeight;

  /// Takes the remote when it's on [head].
  final FocusNode? headFocus;

  /// The sharp picture behind [head]. It goes as the rows come up.
  final Widget? headArt;

  /// The name of a page that has no [head].
  final String? title;

  /// Shown in the place of rows that are still on their way.
  final bool loading;

  /// Said where there is nothing to show.
  final Widget? empty;

  /// Whether Back from the very start of the page opens the menu. A page that
  /// was opened over another one closes instead.
  final bool backOpensMenu;

  const TvRowsPage({
    super.key,
    required this.rows,
    this.head,
    this.headHeight = 0,
    this.headFocus,
    this.headArt,
    this.title,
    this.loading = false,
    this.empty,
    this.backOpensMenu = false,
  }) : assert(head == null || headFocus != null);

  @override
  State<TvRowsPage> createState() => TvRowsPageState();
}

class TvRowsPageState extends State<TvRowsPage>
    with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  final _page = FocusNode(
    debugLabel: 'TvRowsPage',
    canRequestFocus: false,
    skipTraversal: true,
  );
  final Map<Object, FocusNode> _nodes = {};
  final _art = ValueNotifier<String?>(null);
  final _onHead = ValueNotifier(true);
  Timer? _artTimer;

  /// Where the remote is: a row, or -1 for what stands over them.
  int _at = -1;

  /// Whether the viewer has pressed anything here yet. Until then the remote
  /// belongs at the top, whichever row came in first.
  bool _used = false;

  /// How long the cards beside an open one take to step back.
  static const _growing = Duration(milliseconds: 340);

  /// How long a remote that is kept down has to rest on a row for it to grow.
  static const _rest = Duration(milliseconds: 170);

  /// A frame that took long slows the page down rather than making it skip.
  static const _longestStep = 1 / 30;

  late final Ticker _run = createTicker(_step);
  Duration _ranTo = Duration.zero;
  final _heights = ValueNotifier(0);
  final Map<Object, TvRowMotion> _motions = {};
  final _place = TvGlide();
  bool _stepsOnce = false;

  /// Which rows get large under the remote, and whether the page is drawn with
  /// less.
  TvGrowing _growingRows = TvGrowth.instance.growing;
  bool _light = TvGrowth.instance.light;

  /// Whether a row has gone on under the icons.
  final _underIcons = ValueNotifier(false);

  /// The large row, and the card of it that stands open.
  Object? _large;
  int? _open;
  bool _rushing = false;
  Timer? _restTimer;
  Timer? _askTimer;

  /// The rows that are built. The ones that can be seen are at once, and the
  /// next ones over and under them one at a time while the remote rests, so
  /// that none has to be built while the page moves.
  final Set<Object> _made = {};
  Timer? _makeTimer;
  int _waited = 0;

  /// How many rows are kept built on either side of the remote.
  int get _around => _light ? 2 : 3;

  bool get _hasHead => widget.head != null;
  int get _first => _hasHead ? -1 : 0;

  @override
  void initState() {
    super.initState();
    _at = _first;
    _onHead.value = _hasHead;
    widget.headFocus?.addListener(_onHeadFocus);
    HardwareKeyboard.instance.addHandler(_noteUse);
    TvGrowth.instance.addListener(_onGrowth);
    InlineBackInterceptor.push(_onBack, wouldHandle: _wouldTakeBack);
    _settleLater();
  }

  @override
  void didUpdateWidget(TvRowsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.headFocus != oldWidget.headFocus) {
      oldWidget.headFocus?.removeListener(_onHeadFocus);
      widget.headFocus?.addListener(_onHeadFocus);
    }
    // The remote stays on its row when others come in over it.
    if (_at >= 0 && _at < oldWidget.rows.length) {
      final id = oldWidget.rows[_at].id;
      final now = widget.rows.indexWhere((row) => row.id == id);
      if (now != _at) {
        _at = now >= 0 ? now : math.min(_at, widget.rows.length - 1);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _used || !_page.hasFocus ? _show(_at) : _go(_first);
        });
      }
    } else if (_at < 0 && !_hasHead) {
      _at = 0;
    }
    if (_at < 0) _onHead.value = _hasHead;
    if (_hasHead != (oldWidget.head != null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _show(_at));
    }
    final ids = {for (final row in widget.rows) row.id};
    _nodes.removeWhere((id, node) {
      if (ids.contains(id)) return false;
      WidgetsBinding.instance.addPostFrameCallback((_) => node.dispose());
      return true;
    });
    _made.retainAll(ids);
    _motions.removeWhere((id, motion) {
      if (ids.contains(id)) return false;
      if (_large == id) _large = _open = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => motion.dispose());
      return true;
    });
    _settleLater();
  }

  @override
  void dispose() {
    InlineBackInterceptor.remove(_onBack);
    HardwareKeyboard.instance.removeHandler(_noteUse);
    widget.headFocus?.removeListener(_onHeadFocus);
    _artTimer?.cancel();
    _restTimer?.cancel();
    _askTimer?.cancel();
    _makeTimer?.cancel();
    TvGrowth.instance
      ..removeListener(_onGrowth)
      ..end();
    _run.dispose();
    for (final motion in _motions.values) {
      motion.dispose();
    }
    _heights.dispose();
    _underIcons.dispose();
    _scroll.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    _page.dispose();
    _art.dispose();
    _onHead.dispose();
    super.dispose();
  }

  FocusNode _nodeOf(TvRow row) => _nodes.putIfAbsent(
    row.id,
    () => FocusNode(debugLabel: 'TvRow ${row.title}'),
  );

  /// What this TV can do has come out, or the viewer has chosen.
  void _onGrowth() {
    if (!mounted) return;
    final growing = TvGrowth.instance.growing;
    final light = TvGrowth.instance.light;
    if (TvGrowth.instance.asks && _isStill) _askSoon();
    if (growing == _growingRows && light == _light) return;
    final sized = growing != _growingRows;
    setState(() {
      _growingRows = growing;
      _light = light;
    });
    if (!sized) return;
    _heights.value++;
    WidgetsBinding.instance.addPostFrameCallback((_) => _show(_at));
  }

  /// Asks once the remote has come to rest on a page of rows, and nowhere else.
  void _askSoon() {
    _askTimer?.cancel();
    if (!TvGrowth.instance.asks) return;
    _askTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted || !_page.hasFocus || !_isCurrent || !_isStill) return;
      if (_open == null) unawaited(askAboutGrowing(context));
    });
  }

  bool get _isCurrent => RouteListener.routeOf(context)?.isCurrent ?? true;

  bool _noteUse(KeyEvent event) {
    if (event is KeyDownEvent && _page.hasFocus) _used = true;
    if (event is! KeyUpEvent) _rushing = event is KeyRepeatEvent;
    return false;
  }

  void _onHeadFocus() {
    if (widget.headFocus?.hasFocus != true) return;
    _at = -1;
    _artTimer?.cancel();
    _onHead.value = true;
    _show(-1);
  }

  // --- Where the remote goes --------------------------------------------

  void _settleLater() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _settle());

  /// Puts the remote on the page when nothing has it, as when the first rows
  /// come in or the one it was on went away.
  void _settle() {
    if (!mounted || _page.hasFocus || !_isCurrent) return;
    if (LeftSidebar.isFocusedNotifier.value) return;
    final primary = FocusManager.instance.primaryFocus;
    if (primary != null && primary is! FocusScopeNode) return;
    takeFocus();
  }

  /// Gives the remote to the place it was last on.
  void takeFocus() {
    if (widget.rows.isEmpty && !_hasHead) return;
    _go(_at.clamp(_first, widget.rows.length - 1));
  }

  /// From what stands over them down to the rows.
  void goToRows() => _go(0);

  /// Back to the very top, with the remote.
  void returnToTop() => _go(_first);

  bool _go(int to) {
    if (to < _first || to >= widget.rows.length) return false;
    final node = to < 0 ? widget.headFocus! : _nodeOf(widget.rows[to]);
    _at = to;
    if (node.context != null) {
      node.requestFocus();
      _show(to);
      return true;
    }
    // It isn't built yet, or it's so far off that the page goes there first.
    if (to >= 0 && _made.add(widget.rows[to].id)) _heights.value++;
    if (_scroll.hasClients) {
      final there = _offsetOf(to);
      final far = MediaQuery.sizeOf(context).height * 2;
      if ((there - _scroll.offset).abs() > far) _scroll.jumpTo(there);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _at == to && node.context != null) node.requestFocus();
    });
    return true;
  }

  bool get _atStart {
    if (_at > _first) return false;
    return _hasHead || widget.rows.isEmpty || _indexIn(widget.rows.first) == 0;
  }

  /// The card of [row] the remote is on, or was last on.
  int _indexIn(TvRow row) => row.spots != null
      ? _spotKeys[row.id]?.currentState?.at ?? 0
      : _rowKeys[row.id]?.currentState?.focusedIndex ?? 0;

  bool _wouldTakeBack() =>
      mounted &&
      _page.hasFocus &&
      _isCurrent &&
      (!_atStart || _open != null || widget.backOpensMenu);

  bool _onBack() {
    if (!_wouldTakeBack()) return false;
    if (_open != null) {
      _moveTo(large: _large);
      return true;
    }
    if (_atStart) return NavigationLayout.focusNavbar();
    if (_at <= _first && !_hasHead) {
      _rowKeys[widget.rows.first.id]?.currentState?.requestFocusAt(0);
      _spotKeys[widget.rows.first.id]?.currentState?.goTo(0);
    } else {
      returnToTop();
    }
    return true;
  }

  // --- Where things are --------------------------------------------------

  final Map<Object, GlobalKey<LockedFocusRowState<Object>>> _rowKeys = {};
  final Map<Object, GlobalKey<_TvSpotsState>> _spotKeys = {};

  TvRowMotion _motionOf(TvRow row) =>
      _motions.putIfAbsent(row.id, TvRowMotion.new);

  double get _rowGap => tvPx(28);
  double _titleHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(28) + tvPx(20);

  double _titleRoom(TvRow row) => row.title == null ? 0 : _titleHeight(context);

  /// How many times as large [row] gets.
  double _mostOf(TvRow row) => switch (_growingRows) {
    TvGrowing.all => row.most,
    TvGrowing.numbered => row.numbered ? row.most : 1,
    TvGrowing.none => 1,
  };

  /// How many times as large [row] is now.
  double _scaleOf(TvRow row) => _scaleAt(row, _motionOf(row).grown);

  double _scaleAt(TvRow row, double grown) => 1 + (_mostOf(row) - 1) * grown;

  double _heightOf(TvRow row) => _heightAt(row, _motionOf(row).grown);

  double _heightAt(TvRow row, double grown) {
    final words = row.cardHeight - row.artHeight;
    return row.artHeight * _scaleAt(row, grown) +
        words * (1 + (AmberLargeWords.by - 1) * grown);
  }

  double _extentOf(TvRow row) => _extentAt(row, _motionOf(row).grown);

  double _extentAt(TvRow row, double grown) =>
      _rowGap + _titleRoom(row) + _heightAt(row, grown) + tvPx(8);

  static final double _tucked = tvPx(30);

  /// How much wider a card of [row] is when it's open.
  double _moreOf(TvRow row) => tvPx(_mostOf(row) > 1 ? 760 : 710);

  double get _topRoom => _hasHead
      ? widget.headHeight
      : tvPx(44) + MediaQuery.textScalerOf(context).scale(44);

  /// The scroll offset that brings row [index] to the top, by the sizes the
  /// rows are going to have.
  double _offsetOf(int index) {
    if (index < 0 || (index == 0 && !_hasHead)) return 0;
    var offset = _topRoom;
    for (final row in widget.rows.take(index)) {
      offset += _extentAt(row, _motionOf(row).willBe);
    }
    // A little of the page stays over it.
    return math.max(0, offset - tvPx(22));
  }

  /// Where the page comes to rest with the remote where it is.
  double _restingOffset() {
    var length = _topRoom + _bottomRoom;
    for (final row in widget.rows) {
      length += _extentAt(row, _motionOf(row).willBe);
    }
    final most = length - _scroll.position.viewportDimension;
    return math.min(_offsetOf(_at), math.max(0, most));
  }

  /// Brings row [index] up. It becomes the large one too, unless the remote is
  /// only passing.
  void _show(int index) {
    _restTimer?.cancel();
    final to = index < 0 ? null : widget.rows.elementAtOrNull(index)?.id;
    if (!_rushing || index < 0) return _moveTo(large: to, open: _openIn(to));
    _moveTo(large: _large);
    _restTimer = Timer(_rest, () {
      if (mounted && _at == index) _moveTo(large: to);
    });
  }

  int? _openIn(Object? row) => row == _large ? _open : null;

  /// Sets everything off to where it belongs with [large] as the large row and
  /// the card at [open] of it open.
  void _moveTo({required Object? large, int? open}) {
    if (!mounted || !_scroll.hasClients) return;
    _askTimer?.cancel();
    if (large != _large) TvGrowth.instance.begin();
    _large = large;
    _open = open;
    for (final row in widget.rows) {
      _motionOf(row)
          .aim(grown: row.id == large, open: row.id == large ? open : null);
    }
    // Under a finger or a jump it isn't where it was left.
    if (!_run.isActive) _place.at = _scroll.offset;
    _place.to = _restingOffset();
    _makeTimer?.cancel();
    if (_makeSeen(_scroll.offset, _place.to)) _heights.value++;
    if (MediaQuery.disableAnimationsOf(context)) return _advance(10);
    if (_run.isActive || _isStill) return;
    _ranTo = Duration.zero;
    unawaited(_run.start());
  }

  bool get _isStill =>
      _place.isStill && _motions.values.every((motion) => motion.isStill);

  void _step(Duration now) {
    final seconds = (now - _ranTo).inMicroseconds / 1e6;
    _ranTo = now;
    if (seconds > 0) _advance(math.min(seconds, _longestStep));
    TvGrowth.instance.frame();
    if (!_isStill) return;
    _run.stop();
    TvGrowth.instance.end();
    _askSoon();
    _makeSoon();
    _underIcons.value = _rowKeys.values.any(
      (key) => key.currentState?.hasScrolled ?? false,
    );
  }

  void _advance(double seconds) {
    if (!mounted) return;
    var taller = false;
    for (final motion in _motions.values) {
      taller = motion.step(seconds) || taller;
    }
    _place.step(seconds, near: 0.2);
    if (taller) _heights.value++;
    _keep();
  }

  /// Puts the page where it has got to.
  void _keep() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    final wanted = _place.at;
    final to = wanted.clamp(position.minScrollExtent, position.maxScrollExtent);
    if (to != position.pixels) position.jumpTo(to);
    // The page isn't as long yet as it's about to be.
    if (wanted - to < 0.5 || _stepsOnce) return;
    _stepsOnce = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _stepsOnce = false;
      _keep();
    });
  }

  void _press(TvRow row, int index) {
    final entry = row.entries[index];
    if (row.opens == null ||
        entry is! AggregatedItem ||
        (_large == row.id && _open == index)) {
      return row.onOpen(entry);
    }
    _restTimer?.cancel();
    _moveTo(large: row.id, open: index);
  }

  void _onCard(TvRow row, int index) {
    if (_open != null && (_large != row.id || _open != index)) {
      // A row that is filled again says so while it's being built.
      SchedulerBinding.instance.schedulerPhase ==
              SchedulerPhase.persistentCallbacks
          ? WidgetsBinding.instance.addPostFrameCallback(
              (_) => _moveTo(large: _large),
            )
          : _moveTo(large: _large);
    }
    if (index > 0) _underIcons.value = true;
    if (index < row.entries.length) {
      row.onReached?.call(index);
      final art = _light ? null : row.art?.call(row.entries[index]);
      if (art != null) {
        // Only where the remote rests, not every card on the way there.
        _artTimer?.cancel();
        _artTimer = Timer(
          const Duration(milliseconds: 260),
          () => _art.value = art,
        );
      }
    }
  }

  // --- What is built -----------------------------------------------------

  /// Builds the rows that are on the screen with the page anywhere from [one]
  /// to [other]. Says whether there are any it hadn't.
  bool _makeSeen(double one, double other) {
    final size = MediaQuery.sizeOf(context).height;
    final from = math.min(one, other);
    final to = math.max(one, other) + size;
    var top = _topRoom;
    var found = false;
    for (final row in widget.rows) {
      // While it grows a row is as large as it has been or is going to be.
      final foot =
          top +
          math.max(_extentOf(row), _extentAt(row, _motionOf(row).willBe));
      if (foot >= from && top <= to) found = _made.add(row.id) || found;
      if (top > to) break;
      top += math.min(
        _extentOf(row),
        _extentAt(row, _motionOf(row).willBe),
      );
    }
    return found;
  }

  void _makeSoon() {
    _makeTimer?.cancel();
    _makeTimer = Timer(const Duration(milliseconds: 90), _makeNext);
  }

  /// Builds the nearest row that isn't yet, and lets go of those far away.
  void _makeNext() {
    if (!mounted || _rushing || !_isStill || !_isCurrent) return;
    // The pictures on the screen come first.
    if (PaintingBinding.instance.imageCache.pendingImageCount > 3 &&
        ++_waited < 8) {
      return _makeSoon();
    }
    _waited = 0;
    final at = math.max(0, _at);
    final near = [
      for (var i = 0; i <= _around; i++) ...[at + i, at - i],
    ].where((index) => index >= 0 && index < widget.rows.length);
    final next = near
        .map((index) => widget.rows[index].id)
        .where((id) => !_made.contains(id))
        .firstOrNull;
    if (next != null) {
      _made.add(next);
      _heights.value++;
      return _makeSoon();
    }
    final kept = {
      for (final index in near) widget.rows[index].id,
    };
    final before = _made.length;
    _made.removeWhere((id) => !kept.contains(id) && !_isSeen(id));
    if (_made.length != before) _heights.value++;
  }

  bool _isSeen(Object id) {
    final box = (_rowKeys[id] ?? _spotKeys[id])?.currentContext
        ?.findRenderObject();
    if (box is! RenderBox || !box.attached) return false;
    final top = box.localToGlobal(Offset.zero).dy;
    return top < MediaQuery.sizeOf(context).height && top + box.size.height > 0;
  }

  // --- Drawing -----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Focus(
      focusNode: _page,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // The page's color is the one thing on it that fills the screen, and
          // a TV that falls behind gains the most without it.
          if (_light)
            ColoredBox(color: AppColorScheme.background)
          else
            ValueListenableBuilder(
              valueListenable: _art,
              builder: (context, art, _) =>
                  AmberAmbient(imageUrl: art, veil: 0.42),
            ),
          if (widget.headArt case final art?)
            ValueListenableBuilder(
              valueListenable: _onHead,
              builder: (context, shown, child) => AnimatedOpacity(
                opacity: shown ? 1 : 0,
                duration: const Duration(milliseconds: 320),
                child: child,
              ),
              child: art,
            ),
          PositionedDirectional(
            start: tvRailWidth,
            top: 0,
            end: 0,
            bottom: 0,
            child: widget.rows.isEmpty && !_hasHead
                ? Center(
                    child: widget.loading
                        ? CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppColorScheme.accent,
                          )
                        : widget.empty,
                  )
                : _softEdge(_list(size)),
          ),
        ],
      ),
    );
  }

  static final double _bottomRoom = tvPx(60);

  Widget _list(Size size) {
    // Built once for this page, and only laid out again while rows grow.
    final built = <int, Widget>{};
    Widget build(BuildContext context, int index) => index == 0
        ? widget.head ?? _title(context)
        : _row(context, widget.rows[index - 1], index - 1);
    Widget at(BuildContext context, int index) {
      if (index > widget.rows.length) return const SizedBox();
      if (index > 0 && !_made.contains(widget.rows[index - 1].id)) {
        built.remove(index);
        return const SizedBox();
      }
      return built[index] ??= build(context, index);
    }

    _makeSeen(
      _scroll.hasClients ? _scroll.offset : 0,
      _scroll.hasClients ? _place.to : 0,
    );
    _makeSoon();
    return ValueListenableBuilder(
      valueListenable: _heights,
      builder: (context, _, _) => ListView.builder(
        controller: _scroll,
        physics: const ClampingScrollPhysics(),
        // Room for the rows that are built ahead. The others are empty.
        scrollCacheExtent: ScrollCacheExtent.pixels(size.height * 2.4),
        itemCount: widget.rows.length + 2,
        itemExtentBuilder: (index, _) => index == 0
            ? _topRoom
            : index > widget.rows.length
            ? _bottomRoom
            : _extentOf(widget.rows[index - 1]),
        itemBuilder: at,
      ),
    );
  }

  /// The rows go out under the icons rather than being cut off beside them. A
  /// weak device gets the plain edge.
  Widget _softEdge(Widget rows) => _light
      ? rows
      : ValueListenableBuilder(
          valueListenable: _underIcons,
          builder: (context, under, child) =>
              TvSoftEdge(soft: under, width: tvPx(64), child: child),
          child: rows,
        );

  Widget _title(BuildContext context) => Align(
    alignment: AlignmentDirectional.bottomStart,
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: tvSide),
      child: BidiText(
        widget.title ?? '',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
          color: AppColorScheme.onBackground,
          fontSize: 30,
          height: 1.4,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );

  Widget _row(BuildContext context, TvRow row, int at) {
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final motion = _motionOf(row);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    void menu() => NavigationLayout.focusNavbar();
    void onFocus(bool has) {
      if (!has) return;
      _at = at;
      _onHead.value = false;
      _show(at);
    }

    bool onVertical(bool up) {
      _go(up ? at - 1 : at + 1);
      return true;
    }

    return Padding(
      key: ValueKey(row.id),
      padding: EdgeInsets.only(top: _rowGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (row.title case final title?)
            SizedBox(
              height: _titleHeight(context),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: tvSide),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(
                      child: BidiText(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleLarge?.copyWith(
                          color: on,
                          fontSize: 20,
                          height: 1.4,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (row.note case final note?)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: 9,
                          top: 7,
                        ),
                        child: Text(
                          note,
                          style: text.bodySmall?.copyWith(
                            color: on.withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (row.spots case final spots?)
            _TvSpots(
              key: _spotKeys[row.id] ??= GlobalKey(),
              focusNode: _nodeOf(row),
              spots: spots,
              height: row.cardHeight,
              onFocusChange: onFocus,
              onReached: (index) => _onCard(row, index),
              onMenu: menu,
              onVertical: onVertical,
            )
          else
            LockedFocusRow<Object>(
              key: _rowKeys[row.id] ??= GlobalKey(),
              hubKey: 'amberTv:${widget.title}:${row.id}',
              focusNode: _nodeOf(row),
              items: [...row.entries, if (row.onAll != null) const _All()],
              itemKey: (entry, _) => _identityOf(entry),
              height: row.cardHeight,
              extents: motion,
              heightOf: () => _heightOf(row),
              itemExtent: row.cardWidth,
              itemExtentOf: (index) => index < row.entries.length
                  ? row.widthOf(index) * _scaleOf(row) +
                        _moreOf(row) * motion.openOf(index)
                  : _arrowWidth,
              itemSpacing: tvPx(24),
              clipBehavior: Clip.none,
              padding: EdgeInsets.symmetric(horizontal: tvSide),
              onFocusChange: onFocus,
              onIndexChanged: (index, _) => _onCard(row, index),
              onTap: (index, entry) =>
                  entry is _All ? row.onAll?.call() : _press(row, index),
              onLongPress: row.onHold == null
                  ? null
                  : (_, entry) =>
                        entry is _All ? row.onAll?.call() : row.onHold!(entry),
              // The menu is at the side the row reads from.
              onLeftEdge: rtl ? null : menu,
              onRightEdge: rtl ? menu : null,
              onVerticalNavigation: onVertical,
              itemBuilder: (context, entry, index, focused) => entry is _All
                  ? ListenableBuilder(
                      listenable: motion,
                      builder: (context, _) => _arrow(context, row, focused),
                    )
                  : _card(context, row, entry, index, focused),
            ),
        ],
      ),
    );
  }

  Widget _card(
    BuildContext context,
    TvRow row,
    Object entry,
    int index,
    bool focused,
  ) {
    final motion = _motionOf(row);
    // The same card however the row moves, so that it isn't built again.
    final card = ExcludeFocus(child: row.card(context, entry, index));
    Widget face({bool open = false}) => ValueListenableBuilder(
      valueListenable: motion.large,
      builder: (context, large, _) => AmberLargeWords(
        large: large,
        child: AmberCardSizes(
          width: row.cardWidth,
          most: _mostOf(row),
          child: AmberCardFocus(lit: focused, open: open, child: card),
        ),
      ),
    );
    final opens = row.opens;
    if (opens == null || entry is! AggregatedItem) return face();
    final corners = row.radius ?? ThemeRegistry.active.borders.cardRadius;
    return ListenableBuilder(
      listenable: Listenable.merge([motion.telling, motion.shown]),
      builder: (context, _) {
        final telling = motion.telling.value;
        final open = telling == index;
        Widget parts([
          Animation<double>? turn,
          Animation<double>? words,
          Animation<double>? shadow,
        ]) => CustomMultiChildLayout(
          delegate: TvOpenLayout(
            motion: motion,
            index: index,
            more: _moreOf(row),
            tucked: _tucked,
            lead: row.leadOf(index),
            aspectRatio: row.cardWidth / row.artHeight,
            rtl: Directionality.of(context) == TextDirection.rtl,
          ),
          children: [
            if (shadow != null)
              LayoutId(
                id: TvCardPart.shadow,
                child: TvCardShadow(shown: shadow, radius: corners),
              ),
            if (turn != null && words != null)
              LayoutId(
                id: TvCardPart.banner,
                child: TvBanner(
                  item: entry,
                  imageApi: opens.apiOf(entry),
                  whole: opens.whole,
                  turn: turn,
                  words: words,
                  radius: corners.topLeft,
                  tucked: _tucked,
                  low: row.numbered || _mostOf(row) == 1,
                ),
              ),
            LayoutId(
              id: TvCardPart.face,
              child: face(open: open),
            ),
          ],
        );
        return AnimatedOpacity(
          opacity: telling == null || open ? 1 : 0.4,
          duration: _growing,
          child: motion.shown.value == index
              ? TvUnfolding(
                  open: open,
                  builder: (_, turn, words, shadow) =>
                      parts(turn, words, shadow),
                )
              : parts(),
        );
      },
    );
  }

  static final double _arrowWidth = tvPx(66);

  Widget _arrow(BuildContext context, TvRow row, bool focused) {
    final on = AppColorScheme.onBackground;
    return SizedBox(
      width: _arrowWidth,
      child: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          height: row.artHeight * _scaleOf(row),
          child: Center(
            child: GestureDetector(
              onTap: row.onAll,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: _arrowWidth,
                height: _arrowWidth,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: focused
                      ? AppColorScheme.accent
                      : on.withValues(alpha: 0.12),
                ),
                // Turns with the reading direction by itself.
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 26,
                  color: focused ? AppColorScheme.onAccent : on,
                  semanticLabel: AppLocalizations.of(context).seeAll,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// What a card is, so it keeps its picture when the row is filled again.
  static Object _identityOf(Object entry) => switch (entry) {
    AggregatedItem(:final serverId, :final id) => '$serverId:$id',
    HomeTile(:final name) => name,
    _ => entry,
  };
}

/// Cards that stand around each other rather than in a line. It keeps the
/// remote itself and hands it to the card nearest in the way it's pressed.
class _TvSpots extends StatefulWidget {
  final FocusNode focusNode;
  final List<TvSpot> spots;
  final double height;
  final ValueChanged<bool> onFocusChange;
  final ValueChanged<int> onReached;

  /// Past the cards at the side the page reads from.
  final VoidCallback onMenu;
  final bool Function(bool up) onVertical;

  const _TvSpots({
    super.key,
    required this.focusNode,
    required this.spots,
    required this.height,
    required this.onFocusChange,
    required this.onReached,
    required this.onMenu,
    required this.onVertical,
  });

  @override
  State<_TvSpots> createState() => _TvSpotsState();
}

class _TvSpotsState extends State<_TvSpots> {
  int at = 0;
  Timer? _hold;
  bool _held = false;
  bool _down = false;

  @override
  void didUpdateWidget(_TvSpots old) {
    super.didUpdateWidget(old);
    at = math.min(at, widget.spots.length - 1);
  }

  @override
  void dispose() {
    _hold?.cancel();
    super.dispose();
  }

  void goTo(int index) {
    setState(() => at = index);
    widget.onReached(index);
  }

  /// The card nearest to the one the remote is on that lies [way] of it.
  int? _next(AxisDirection way) {
    final from = widget.spots[at].at;
    int? best;
    var least = double.infinity;
    for (final (index, spot) in widget.spots.indexed) {
      final to = spot.at;
      final (ahead, beside) = switch (way) {
        AxisDirection.right => (to.left - from.right, _apart(from, to, true)),
        AxisDirection.left => (from.left - to.right, _apart(from, to, true)),
        AxisDirection.down => (to.top - from.bottom, _apart(from, to, false)),
        AxisDirection.up => (from.top - to.bottom, _apart(from, to, false)),
      };
      if (index == at || ahead < 0 || beside > 0) continue;
      if (ahead >= least) continue;
      least = ahead;
      best = index;
    }
    return best;
  }

  /// How far two cards miss each other across the way the remote goes.
  static double _apart(Rect a, Rect b, bool sideways) => sideways
      ? math.max(a.top - b.bottom, b.top - a.bottom)
      : math.max(a.left - b.right, b.left - a.right);

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final spot = widget.spots[at];
    final key = event.logicalKey;
    final entry = spot.entry;
    if (entry is AggregatedItem && handlePlayKey(context, entry, event)) {
      return KeyEventResult.handled;
    }
    if (key.isSelectKey) {
      if (event is KeyDownEvent) {
        _down = true;
        _held = false;
        _hold?.cancel();
        _hold = Timer(const Duration(milliseconds: 500), () {
          if (!mounted || !widget.focusNode.hasFocus) return;
          _held = true;
          spot.onHold?.call();
        });
      } else if (event is KeyUpEvent) {
        if (!_down) return KeyEventResult.ignored;
        _down = false;
        _hold?.cancel();
        if (!_held || spot.onHold == null) spot.onOpen();
      }
      return KeyEventResult.handled;
    }
    if (!event.isActionable) return KeyEventResult.ignored;
    if (key.isContextMenuKey && spot.onHold != null) {
      spot.onHold!();
      return KeyEventResult.handled;
    }
    final rtl = Directionality.of(context) == TextDirection.rtl;
    if (key.isUpKey || key.isDownKey) {
      final to = _next(key.isUpKey ? AxisDirection.up : AxisDirection.down);
      if (to != null) {
        goTo(to);
      } else {
        widget.onVertical(key.isUpKey);
      }
    } else if (key.isLeftKey || key.isRightKey) {
      final on = key.isRightKey != rtl;
      final to = _next(on ? AxisDirection.right : AxisDirection.left);
      if (to != null) {
        goTo(to);
      } else if (!on) {
        widget.onMenu();
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: widget.focusNode,
    onKeyEvent: _onKey,
    onFocusChange: (has) {
      setState(() {});
      widget.onFocusChange(has);
      if (has) widget.onReached(at);
    },
    child: SizedBox(
      height: widget.height,
      child: Padding(
        padding: EdgeInsetsDirectional.only(start: tvSide),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final (index, spot) in widget.spots.indexed)
              PositionedDirectional(
                start: spot.at.left,
                top: spot.at.top,
                width: spot.at.width,
                height: spot.at.height,
                child: ExcludeFocus(
                  child: AmberCardFocus(
                    lit: widget.focusNode.hasFocus && index == at,
                    child: spot.child,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
