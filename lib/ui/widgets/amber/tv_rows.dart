import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi;

import '../../../data/models/aggregated_item.dart';
import '../../../data/viewmodels/amber_home_view_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../../preference/user_preferences.dart';
import '../../../util/device_performance.dart';
import '../../../util/tv_ui_scale.dart';
import '../../navigation/route_lifecycle_observer.dart';
import '../bidi_text.dart';
import '../focus/context_menu_sheet.dart';
import '../focus/locked_focus_row.dart';
import '../left_sidebar.dart';
import '../navigation_layout.dart';
import '../overlay_sheet.dart';
import 'amber_cards.dart';
import 'amber_surface.dart';

/// One row of a page for a remote.
class TvRow {
  /// What it's known by while the page fills in around it.
  final Object id;
  final String title;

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
  });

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
    bool square = false,
  }) {
    final art = posterWidth * (square ? 1 : 1.5);
    return TvRow(
      id: id,
      title: title,
      note: note,
      cardWidth: posterWidth,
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
      card: (_, entry, index) => AmberPosterCard(
        item: entry as AggregatedItem,
        imageApi: apiOf(entry),
        square: square,
        rank: ranked ? index + 1 : null,
      ),
    );
  }

  static final double posterWidth = tvPx(178);
  static final double wideWidth = tvPx(376);

  /// What a card's two lines take under its picture.
  static double captionOf(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(AmberPosterCard.captionHeight) +
      amberTvCaptionGap -
      3;
}

/// The room the icon column takes on the left of every page.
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

class TvRowsPageState extends State<TvRowsPage> {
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

  static const _move = Duration(milliseconds: 260);

  bool get _hasHead => widget.head != null;
  int get _first => _hasHead ? -1 : 0;

  @override
  void initState() {
    super.initState();
    _at = _first;
    _onHead.value = _hasHead;
    widget.headFocus?.addListener(_onHeadFocus);
    HardwareKeyboard.instance.addHandler(_noteUse);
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
    _settleLater();
  }

  @override
  void dispose() {
    InlineBackInterceptor.remove(_onBack);
    HardwareKeyboard.instance.removeHandler(_noteUse);
    widget.headFocus?.removeListener(_onHeadFocus);
    _artTimer?.cancel();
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

  bool get _isCurrent => RouteListener.routeOf(context)?.isCurrent ?? true;

  bool _noteUse(KeyEvent event) {
    if (event is KeyDownEvent && _page.hasFocus) _used = true;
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
    // Too far up to be built. Get there first.
    if (_scroll.hasClients) _scroll.jumpTo(_offsetOf(to));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _at == to && node.context != null) node.requestFocus();
    });
    return true;
  }

  bool get _atStart {
    if (_at > _first) return false;
    return _hasHead ||
        widget.rows.isEmpty ||
        (_rowKeys[widget.rows.first.id]?.currentState?.focusedIndex ?? 0) == 0;
  }

  bool _wouldTakeBack() =>
      mounted &&
      _page.hasFocus &&
      _isCurrent &&
      (!_atStart || widget.backOpensMenu);

  bool _onBack() {
    if (!_wouldTakeBack()) return false;
    if (_atStart) return NavigationLayout.focusNavbar();
    if (_at <= _first && !_hasHead) {
      _rowKeys[widget.rows.first.id]?.currentState?.requestFocusAt(0);
    } else {
      returnToTop();
    }
    return true;
  }

  // --- Where things are --------------------------------------------------

  final Map<Object, GlobalKey<LockedFocusRowState<Object>>> _rowKeys = {};

  double get _rowGap => tvPx(28);
  double _titleHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(28) + tvPx(20);

  double _extentOf(TvRow row) =>
      _rowGap + _titleHeight(context) + row.cardHeight + tvPx(8);

  double get _topRoom => _hasHead
      ? widget.headHeight
      : tvPx(44) + MediaQuery.textScalerOf(context).scale(44);

  /// The scroll offset that brings row [index] to the top.
  double _offsetOf(int index) {
    if (index < 0 || (index == 0 && !_hasHead)) return 0;
    var offset = _topRoom;
    for (final row in widget.rows.take(index)) {
      offset += _extentOf(row);
    }
    // A little of the page stays over it.
    return math.max(0, offset - tvPx(22));
  }

  void _show(int index) {
    if (!mounted || !_scroll.hasClients) return;
    final to = math.min(_offsetOf(index), _scroll.position.maxScrollExtent);
    if ((to - _scroll.offset).abs() < 1) return;
    unawaited(
      _scroll.animateTo(to, duration: _move, curve: Curves.easeOutCubic),
    );
  }

  void _onCard(TvRow row, int index) {
    if (index < row.entries.length) {
      row.onReached?.call(index);
      final art = row.art?.call(row.entries[index]);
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

  // --- Drawing -----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Focus(
      focusNode: _page,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ValueListenableBuilder(
            valueListenable: _art,
            builder: (context, art, _) => AmberAmbient(imageUrl: art),
          ),
          ColoredBox(color: AppColorScheme.background.withValues(alpha: 0.42)),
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
          Positioned(
            left: tvRailWidth,
            top: 0,
            right: 0,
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
                : _softEdge(
                    ListView.builder(
                      controller: _scroll,
                      physics: const ClampingScrollPhysics(),
                      // The row over and under the remote is always there to
                      // take it.
                      scrollCacheExtent: ScrollCacheExtent.pixels(
                        size.height * 0.8,
                      ),
                      itemCount: widget.rows.length + 2,
                      itemExtentBuilder: (index, _) => index == 0
                          ? _topRoom
                          : index > widget.rows.length
                          ? tvPx(60)
                          : _extentOf(widget.rows[index - 1]),
                      itemBuilder: (context, index) {
                        if (index == 0) return widget.head ?? _title(context);
                        if (index > widget.rows.length) return const SizedBox();
                        return _row(context, widget.rows[index - 1], index - 1);
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  late final bool _soft =
      !GetIt.instance.isRegistered<UserPreferences>() ||
      GetIt.instance<UserPreferences>().resolveDevicePerformanceTier() !=
          DevicePerformanceTier.reduced;

  /// The rows go out under the icons rather than being cut off beside them. A
  /// weak device gets the plain edge.
  Widget _softEdge(Widget rows) => !_soft
      ? rows
      : ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) => LinearGradient(
            colors: const [Color(0x00FFFFFF), Color(0xFFFFFFFF)],
            stops: [0, tvPx(64) / math.max(1, bounds.width)],
          ).createShader(bounds),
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
    final end = row.onAll == null ? 0.0 : _arrowWidth;
    return Padding(
      key: ValueKey(row.id),
      padding: EdgeInsets.only(top: _rowGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: _titleHeight(context),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: tvSide),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: BidiText(
                      row.title,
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
          LockedFocusRow<Object>(
            key: _rowKeys[row.id] ??= GlobalKey(),
            hubKey: 'amberTv:${widget.title}:${row.id}',
            focusNode: _nodeOf(row),
            items: [...row.entries, if (row.onAll != null) const _All()],
            itemKey: (entry, _) => _identityOf(entry),
            height: row.cardHeight,
            itemExtent: row.cardWidth,
            itemExtentOf: (index) =>
                index < row.entries.length ? row.cardWidth : end,
            itemSpacing: tvPx(24),
            clipBehavior: Clip.none,
            padding: EdgeInsets.symmetric(horizontal: tvSide),
            onFocusChange: (has) {
              if (!has) return;
              _at = at;
              _onHead.value = false;
              _show(at);
            },
            onIndexChanged: (index, _) => _onCard(row, index),
            onTap: (index, entry) =>
                entry is _All ? row.onAll?.call() : row.onOpen(entry),
            onLongPress: row.onHold == null
                ? null
                : (_, entry) =>
                      entry is _All ? row.onAll?.call() : row.onHold!(entry),
            onLeftEdge: NavigationLayout.focusNavbar,
            onVerticalNavigation: (up) {
              _go(up ? at - 1 : at + 1);
              return true;
            },
            itemBuilder: (context, entry, index, focused) => entry is _All
                ? _arrow(context, row, focused)
                : SizedBox(
                    width: row.cardWidth,
                    child: ExcludeFocus(
                      child: AmberCardFocus(
                        lit: focused,
                        child: row.card(context, entry, index),
                      ),
                    ),
                  ),
          ),
        ],
      ),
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
          height: row.artHeight,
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
