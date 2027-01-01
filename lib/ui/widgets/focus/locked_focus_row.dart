import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../data/models/aggregated_item.dart';
import '../../../util/focus/dpad_keys.dart';
import '../../../util/focus/key_event_utils.dart';
import '../../../util/focus/scroll_utils.dart';
import '../staggered_build.dart';
import 'context_action.dart';
import 'hub_focus_memory.dart';
import 'lifted_list.dart';
import 'row_glide.dart';

const _kSelectLongPressDuration = Duration(milliseconds: 500);

typedef LockedFocusItemBuilder<T> = Widget Function(
  BuildContext context,
  T item,
  int index,
  bool isFocused,
);

typedef LockedFocusVerticalNav = bool Function(bool isUp);

/// What identifies an item across rebuilds. See [LockedFocusRow.itemKey].
typedef LockedFocusItemKey<T> = Object Function(T item, int index);

class LockedFocusRow<T> extends StatefulWidget {
  final List<T> items;
  final String hubKey;

  /// An identity for each item that survives the list being replaced.
  ///
  /// Paging appends to a row by handing it a longer list. Without an
  /// identity every card is keyed by position in a fresh list, so every
  /// element is thrown away and inflated again, and each image resolves
  /// again from the memory cache. On a low-memory box whose cache holds
  /// less than a row, the posters go back to placeholders. With an identity
  /// the cards that were there keep their elements and their images. Left
  /// null, position is the identity, which is right for a row whose items
  /// are only ever replaced wholesale.
  final LockedFocusItemKey<T>? itemKey;
  final double itemExtent;

  /// Each card's width when the cards differ, so scrolling lands on the
  /// right one. Left null, every card is [itemExtent] wide.
  final double Function(int index)? itemExtentOf;
  final double leadingPadding;
  final double itemSpacing;
  final ScrollController? controller;
  final FocusNode? focusNode;
  final LockedFocusItemBuilder<T> itemBuilder;
  final void Function(int index, T item)? onTap;
  final void Function(int index, T item)? onLongPress;
  final void Function(int index, T item)? onIndexChanged;
  final ValueChanged<bool>? onFocusChange;
  final LockedFocusVerticalNav? onVerticalNavigation;
  final VoidCallback? onBack;
  final VoidCallback? onLeftEdge;
  final VoidCallback? onRightEdge;
  final EdgeInsetsGeometry padding;
  final double height;
  final bool autofocus;
  final Clip clipBehavior;

  /// The title the remote's Play button starts, for a row whose items aren't
  /// library items themselves.
  final AggregatedItem? Function(T item)? playItemOf;

  /// When set, the row scrolls by following this glide rather than animating
  /// to each card, and the caller sizes its cards from it.
  final RowGlide? glide;

  /// Ticks while the answers of [itemExtentOf] and [heightOf] move. The cards
  /// are laid out again each time, and not built again.
  final Listenable? extents;

  /// The height of the row while [extents] moves it, in place of [height].
  final double Function()? heightOf;

  const LockedFocusRow({
    super.key,
    required this.items,
    required this.hubKey,
    required this.itemExtent,
    required this.itemBuilder,
    required this.height,
    this.leadingPadding = 0,
    this.itemSpacing = 0,
    this.controller,
    this.focusNode,
    this.onTap,
    this.onLongPress,
    this.onIndexChanged,
    this.onFocusChange,
    this.onVerticalNavigation,
    this.onBack,
    this.onLeftEdge,
    this.onRightEdge,
    this.padding = EdgeInsets.zero,
    this.autofocus = false,
    this.clipBehavior = Clip.hardEdge,
    this.itemKey,
    this.glide,
    this.itemExtentOf,
    this.extents,
    this.heightOf,
    this.playItemOf,
  }) : assert(extents == null || itemExtentOf != null);

  @override
  State<LockedFocusRow<T>> createState() => LockedFocusRowState<T>();
}

class LockedFocusRowState<T> extends State<LockedFocusRow<T>>
    with TickerProviderStateMixin {
  late FocusNode _focusNode;
  bool _ownsFocusNode = false;
  late ScrollController _scrollController;
  bool _ownsScrollController = false;
  List<GlobalKey> _itemKeys = const [];
  Map<Object, GlobalKey> _keyByIdentity = const {};
  Map<Key, int> _indexByKey = const {};

  // Focus is broadcast rather than set with setState. A D-pad step used to
  // rebuild the whole row, every visible card through the caller's builder,
  // for a change that only two cards can see. Each card listens and rebuilds
  // itself when its own focused flag flips.
  final ValueNotifier<int> _focusedIndexNotifier = ValueNotifier<int>(0);
  final ValueNotifier<bool> _hasRowFocusNotifier = ValueNotifier<bool>(false);
  int get _focusedIndex => _focusedIndexNotifier.value;
  set _focusedIndex(int value) => _focusedIndexNotifier.value = value;
  bool get _hasRowFocus => _hasRowFocusNotifier.value;
  Timer? _selectHoldTimer;
  bool _selectLongPressFired = false;
  bool _selectDownSeen = false;
  Ticker? _glideTicker;
  Duration _glideLastTick = Duration.zero;

  /// Only the cards a row arrives with are staggered. One scrolled to later
  /// comes in alone and builds right away.
  bool _arriving = true;

  @override
  void initState() {
    super.initState();
    _focusNode = widget.focusNode ??
        FocusNode(debugLabel: 'LockedFocusRow:${widget.hubKey}');
    _ownsFocusNode = widget.focusNode == null;
    _scrollController = widget.controller ?? ScrollController();
    _ownsScrollController = widget.controller == null;
    _focusedIndex = HubFocusMemory.getForHub(widget.hubKey, widget.items.length);
    widget.glide?.reset(_focusedIndex);
    _syncItemKeys();
    _focusNode.addListener(_onRowFocusChange);
    widget.extents?.addListener(_keep);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _arriving = false;
      _built.clear();
    });
  }

  @override
  void didUpdateWidget(covariant LockedFocusRow<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      _focusNode.removeListener(_onRowFocusChange);
      if (_ownsFocusNode) {
        _focusNode.dispose();
      }
      _focusNode = widget.focusNode ??
          FocusNode(debugLabel: 'LockedFocusRow:${widget.hubKey}');
      _ownsFocusNode = widget.focusNode == null;
      _focusNode.addListener(_onRowFocusChange);
    }
    if (widget.items.length != oldWidget.items.length) {
      final clamped =
          _focusedIndex.clamp(0, widget.items.isEmpty ? 0 : widget.items.length - 1);
      if (clamped != _focusedIndex) widget.glide?.jumpTo(clamped);
      _focusedIndex = clamped;
    }
    if (widget.glide != oldWidget.glide) {
      widget.glide
        ?..reset(_focusedIndex)
        ..active = _hasRowFocus;
      _runGlide();
    }
    // Identities can move on a same-length refresh, so the keys follow the
    // list rather than its length.
    if (!identical(widget.items, oldWidget.items) ||
        widget.itemKey != oldWidget.itemKey) {
      _syncItemKeys();
    }
    _built.clear();
    if (widget.extents != oldWidget.extents) {
      oldWidget.extents?.removeListener(_keep);
      widget.extents?.addListener(_keep);
    }
    if (_hasRowFocus && widget.items.isNotEmpty && _focusedIndex < widget.items.length) {
      final oldItem = (oldWidget.items.length > _focusedIndex)
          ? oldWidget.items[_focusedIndex]
          : null;
      final newItem = widget.items[_focusedIndex];
      if (oldItem != newItem) {
        widget.onIndexChanged?.call(_focusedIndex, newItem);
      }
    }
  }

  @override
  void dispose() {
    _selectHoldTimer?.cancel();
    _glideTicker?.dispose();
    widget.extents?.removeListener(_keep);
    _going?.dispose();
    _focusNode.removeListener(_onRowFocusChange);
    if (_ownsFocusNode) _focusNode.dispose();
    if (_ownsScrollController) _scrollController.dispose();
    _focusedIndexNotifier.dispose();
    _hasRowFocusNotifier.dispose();
    super.dispose();
  }

  bool get hasFocusedItem => _hasRowFocus;
  int get focusedIndex => _focusedIndex;

  /// Whether the row has moved on from its first card.
  bool get hasScrolled =>
      _scrollController.hasClients && _scrollController.offset > 0.5;

  /// The selected card's layout, while keyboard focus remains on the row.
  BuildContext? get focusedItemContext =>
      _hasRowFocus && _focusedIndex >= 0 && _focusedIndex < _itemKeys.length
          ? _itemKeys[_focusedIndex].currentContext
          : null;

  /// Keeps the key of every item still present and allocates only for new
  /// ones, so appending a page leaves the existing elements alone.
  void _syncItemKeys() {
    final identityOf = widget.itemKey;
    final next = <Object, GlobalKey>{};
    final indexByKey = <Key, int>{};
    _itemKeys = List<GlobalKey>.generate(widget.items.length, (index) {
      var identity = identityOf?.call(widget.items[index], index) ?? index;
      // A hub can list one item twice and a GlobalKey may appear once, so
      // the second copy falls back to its position.
      if (next.containsKey(identity)) identity = (position: index);
      final key = _keyByIdentity[identity] ?? GlobalKey();
      next[identity] = key;
      indexByKey[key] = index;
      return key;
    });
    _keyByIdentity = next;
    _indexByKey = indexByKey;
  }

  /// The cards as they were built, for a row whose cards only change size.
  final Map<int, Widget> _built = {};

  /// Lets the list find a moved child by key instead of rebuilding it, which
  /// is what makes a prepend as cheap as an append.
  int? _itemIndexForKey(Key key) => _indexByKey[key];

  void requestFocusAt(int index) {
    if (widget.items.isEmpty) return;
    if (!_focusNode.canRequestFocus) return;
    final clamped = index.clamp(0, widget.items.length - 1);
    widget.glide?.jumpTo(clamped);
    _setFocusedIndex(clamped);
    _focusNode.requestFocus();
    _scrollToIndex(clamped);
  }

  /// Where the row scrolls to for the card the remote is on or was last on.
  /// Its length is the one [LockedFocusRow.itemExtentOf] gives now, which the
  /// list knows only once it's laid out.
  double _restingOffset() {
    final padding = widget.padding.resolve(Directionality.of(context));
    final length =
        _offsetOf(widget.items.length) -
        widget.itemSpacing +
        padding.horizontal;
    final room = length - _scrollController.position.viewportDimension;
    return (_offsetOf(_focusedIndex) + widget.leadingPadding).clamp(
      0.0,
      room < 0 ? 0.0 : room,
    );
  }

  /// Brings the card the remote went to where the row rests on it.
  AnimationController? _going;
  double _goingFrom = 0;
  bool _keepsOnce = false;

  /// Keeps to the card the remote is on while the cards change size around it.
  void _keep() {
    if (!mounted || !_scrollController.hasClients || widget.items.isEmpty) {
      return;
    }
    final position = _scrollController.position;
    if (!position.hasContentDimensions) return;
    final wanted =
        _restingOffset() +
        _goingFrom * (1 - Curves.easeOutCubic.transform(_going?.value ?? 1));
    final to = wanted.clamp(position.minScrollExtent, position.maxScrollExtent);
    if (to != position.pixels) position.jumpTo(to);
    // The list isn't as long yet as it's about to be.
    if (wanted - to < 0.5 || _keepsOnce) return;
    _keepsOnce = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _keepsOnce = false;
      _keep();
    });
  }

  /// Takes up and shows the card the row's memory holds without taking focus,
  /// since focus only scrolls the row once it arrives. A row with focus keeps
  /// its own place.
  void showFromMemory() {
    if (_hasRowFocus || widget.items.isEmpty) return;
    final idx = HubFocusMemory.getForHub(widget.hubKey, widget.items.length);
    widget.glide?.jumpTo(idx);
    _focusedIndex = idx;
    scrollListToOffset(
      _scrollController,
      _offsetOf(idx) + widget.leadingPadding,
      animate: false,
    );
  }

  void requestFocusFromMemory() {
    final idx = HubFocusMemory.getForHub(widget.hubKey, widget.items.length);
    requestFocusAt(idx);
  }

  void _onRowFocusChange() {
    if (!mounted) return;
    final has = _focusNode.hasFocus;
    if (has != _hasRowFocus) {
      _hasRowFocusNotifier.value = has;
      widget.onFocusChange?.call(has);
    }
    if (widget.glide != null) {
      // A hold that left the row ends somewhere else, so its key up never
      // comes back here.
      widget.glide!
        ..active = has
        ..held = false;
      _runGlide();
    }
    if (has) {
      _scrollToIndex(_focusedIndex);
      final idx = _focusedIndex;
      if (idx >= 0 && idx < widget.items.length) {
        widget.onIndexChanged?.call(idx, widget.items[idx]);
      }
    }
  }

  void _setFocusedIndex(int index) {
    if (widget.items.isEmpty) return;
    if (index == _focusedIndex) return;
    _focusedIndex = index;
    HubFocusMemory.set(widget.hubKey, index);
    if (index >= 0 && index < widget.items.length) {
      widget.onIndexChanged?.call(index, widget.items[index]);
    }
  }

  void _scrollToIndex(int index) {
    if (widget.glide != null) {
      widget.glide!.moveTo(index);
      _runGlide();
      return;
    }
    if (!_scrollController.hasClients) return;
    if (widget.extents != null) {
      _goingFrom = _scrollController.offset - _restingOffset();
      if (_goingFrom.abs() >= 1) {
        final going = _going ??= AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 260),
        )..addListener(_keep);
        unawaited(going.forward(from: 0));
      }
      return;
    }
    final drift = _layoutDrift();
    scrollListToOffset(
      _scrollController,
      _offsetOf(index) + widget.leadingPadding + drift,
    ).whenComplete(() {
      // The glide itself can leave a card behind mid-shrink, so check again
      // once it stops.
      if (mounted &&
          index == _focusedIndex &&
          (_layoutDrift() - drift).abs() > 1) {
        _scrollToIndex(index);
      }
    });
  }

  /// How far the built cards sit from where [LockedFocusRow.itemExtent] puts
  /// them. A card that grows on focus can scroll out of the list's cache
  /// before it has shrunk back, and the list keeps that in-between width for
  /// every card after it until the row scrolls back to its start.
  double _layoutDrift() {
    final direction = Directionality.of(context);
    final padding = widget.padding.resolve(direction);
    final leading = direction == TextDirection.rtl
        ? padding.right
        : padding.left;
    for (var i = 0; i < _itemKeys.length; i++) {
      final box = _itemKeys[i].currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final reveal = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0);
      return reveal.offset - leading - _offsetOf(i);
    }
    return 0;
  }

  double _offsetOf(int index) {
    final extentOf = widget.itemExtentOf;
    if (extentOf == null) return index * (widget.itemExtent + widget.itemSpacing);
    var offset = 0.0;
    for (var i = 0; i < index; i++) {
      offset += extentOf(i) + widget.itemSpacing;
    }
    return offset;
  }

  void _runGlide() {
    final glide = widget.glide;
    if (glide == null) return;
    final ticker = _glideTicker ??= createTicker(_onGlideTick);
    if (ticker.isActive) return;
    if (_scrollController.hasClients) {
      glide.catchUp(_scrollController.offset - _glideScrollOffset(glide));
    }
    _glideLastTick = Duration.zero;
    ticker.start();
  }

  void _onGlideTick(Duration elapsed) {
    final glide = widget.glide;
    if (glide == null) {
      _glideTicker?.stop();
      return;
    }
    final dt = (elapsed - _glideLastTick).inMicroseconds /
        Duration.microsecondsPerSecond;
    _glideLastTick = elapsed;
    final moving = glide.tick(dt.clamp(0.0, 0.05));
    if (_scrollController.hasClients) {
      final position = _scrollController.position;
      final offset = _glideScrollOffset(glide).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if (offset != position.pixels) _scrollController.jumpTo(offset);
    }
    if (!moving) _glideTicker?.stop();
  }

  double _glideScrollOffset(RowGlide glide) => glide.scrollOffset(
        leading: widget.leadingPadding + _layoutDrift(),
        stride: widget.itemExtent + widget.itemSpacing,
      );

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (widget.items.isEmpty) return KeyEventResult.ignored;

    final item = widget.items.elementAtOrNull(_focusedIndex);
    if (item != null) {
      final playItem = item is AggregatedItem
          ? item
          : widget.playItemOf?.call(item);
      if (handlePlayKey(context, playItem, event)) {
        return KeyEventResult.handled;
      }
    }

    if (event.logicalKey.isSelectKey) {
      if (widget.onLongPress != null) {
        if (event is KeyDownEvent) {
          _selectDownSeen = true;
          _selectLongPressFired = false;
          _selectHoldTimer?.cancel();
          _selectHoldTimer = Timer(_kSelectLongPressDuration, () {
            if (!mounted || !_focusNode.hasFocus) return;
            final idx = _focusedIndex;
            if (idx < 0 || idx >= widget.items.length) return;
            _selectLongPressFired = true;
            widget.onLongPress!(idx, widget.items[idx]);
          });
          return KeyEventResult.handled;
        }
        if (event is KeyRepeatEvent) {
          return KeyEventResult.handled;
        }
        if (event is KeyUpEvent) {
          if (!_selectDownSeen) return KeyEventResult.ignored;
          _selectDownSeen = false;
          _selectHoldTimer?.cancel();
          _selectHoldTimer = null;
          final fired = _selectLongPressFired;
          _selectLongPressFired = false;
          if (!fired) {
            final idx = _focusedIndex;
            if (idx >= 0 && idx < widget.items.length) {
              widget.onTap?.call(idx, widget.items[idx]);
            }
          }
          return KeyEventResult.handled;
        }
      } else {
        final select = handleOneShotSelect(event, () {
          final idx = _focusedIndex;
          if (idx >= 0 && idx < widget.items.length) {
            widget.onTap?.call(idx, widget.items[idx]);
          }
        });
        if (select != KeyEventResult.ignored) return select;
      }
    }

    if (widget.onBack != null) {
      final back = handleBackKeyAction(event, widget.onBack!);
      if (back != KeyEventResult.ignored) return back;
    }

    if (event is KeyUpEvent &&
        (event.logicalKey.isLeftKey || event.logicalKey.isRightKey)) {
      widget.glide?.held = false;
      _runGlide();
    }
    if (!event.isActionable) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key.isLeftKey || key.isRightKey) {
      final isRtl = Directionality.of(context) == TextDirection.rtl;
      final movesToNextIndex = key.isRightKey != isRtl;
      if (movesToNextIndex) {
        if (_focusedIndex < widget.items.length - 1) {
          widget.glide?.held = event is KeyRepeatEvent;
          _setFocusedIndex(_focusedIndex + 1);
          _scrollToIndex(_focusedIndex);
          return KeyEventResult.handled;
        }
        final edge = isRtl ? widget.onLeftEdge : widget.onRightEdge;
        if (edge != null) {
          edge();
          return KeyEventResult.handled;
        }
        return KeyEventResult.handled;
      } else {
        if (_focusedIndex > 0) {
          widget.glide?.held = event is KeyRepeatEvent;
          _setFocusedIndex(_focusedIndex - 1);
          _scrollToIndex(_focusedIndex);
          return KeyEventResult.handled;
        }
        final edge = isRtl ? widget.onRightEdge : widget.onLeftEdge;
        if (edge != null) {
          edge();
          return KeyEventResult.handled;
        }
        return KeyEventResult.handled;
      }
    }
    if (key.isUpKey) {
      final handled = widget.onVerticalNavigation?.call(true) ?? false;
      return handled ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    if (key.isDownKey) {
      final handled = widget.onVerticalNavigation?.call(false) ?? false;
      return handled ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    if (key.isContextMenuKey && widget.onLongPress != null) {
      final idx = _focusedIndex;
      if (idx >= 0 && idx < widget.items.length) {
        widget.onLongPress!(idx, widget.items[idx]);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  /// The list for cards that change size under the remote.
  Widget _movingList() {
    final direction = Directionality.of(context);
    Widget card(int index) => _built[index] ??= Padding(
      key: _itemKeys[index],
      padding: EdgeInsetsDirectional.only(
        end: index == widget.items.length - 1 ? 0 : widget.itemSpacing,
      ),
      child: _RowItem<T>(
        index: index,
        item: widget.items[index],
        focusedIndex: _focusedIndexNotifier,
        rowHasFocus: _hasRowFocusNotifier,
        stagger: _arriving,
        width: widget.itemExtentOf!(index),
        builder: widget.itemBuilder,
      ),
    );
    return ListenableBuilder(
      listenable: widget.extents!,
      builder: (context, _) => SizedBox(
        height: widget.heightOf?.call() ?? widget.height,
        child: CustomScrollView(
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          clipBehavior: widget.clipBehavior,
          slivers: [
            SliverPadding(
              padding: widget.padding.resolve(direction),
              sliver: SliverLiftedList(
                lifted: _focusedIndexNotifier,
                itemExtentBuilder: (index, _) => index >= widget.items.length
                    ? null
                    : widget.itemExtentOf!(index) +
                          (index == widget.items.length - 1
                              ? 0
                              : widget.itemSpacing),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => card(index),
                  childCount: widget.items.length,
                  findChildIndexCallback: _itemIndexForKey,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focusNode,
      autofocus: widget.autofocus,
      onKeyEvent: _onKeyEvent,
      child: widget.extents != null ? _movingList() : SizedBox(        height: widget.height,
        child: ListView.separated(
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          clipBehavior: widget.clipBehavior,
          padding: widget.padding,
          itemCount: widget.items.length,
          findItemIndexCallback: _itemIndexForKey,
          separatorBuilder: (_, _) => SizedBox(width: widget.itemSpacing),
          itemBuilder: (context, index) => _RowItem<T>(
            key: _itemKeys[index],
            index: index,
            item: widget.items[index],
            focusedIndex: _focusedIndexNotifier,
            rowHasFocus: _hasRowFocusNotifier,
            stagger: _arriving,
            width: widget.itemExtentOf?.call(index) ?? widget.itemExtent,
            builder: widget.itemBuilder,
          ),
        ),
      ),
    );
  }
}

/// One card of the row. Rebuilds when its own focused flag flips, and when
/// the row itself rebuilds, which hands it a fresh builder.
class _RowItem<T> extends StatefulWidget {
  const _RowItem({
    super.key,
    required this.index,
    required this.item,
    required this.focusedIndex,
    required this.rowHasFocus,
    required this.stagger,
    required this.width,
    required this.builder,
  });

  final int index;
  final T item;
  final ValueListenable<int> focusedIndex;
  final ValueListenable<bool> rowHasFocus;
  final bool stagger;

  /// The room the card takes while it waits its turn to build.
  final double width;
  final LockedFocusItemBuilder<T> builder;

  @override
  State<_RowItem<T>> createState() => _RowItemState<T>();
}

class _RowItemState<T> extends State<_RowItem<T>> {
  late bool _isFocused = _computeFocused();

  bool _computeFocused() =>
      widget.rowHasFocus.value && widget.focusedIndex.value == widget.index;

  @override
  void initState() {
    super.initState();
    widget.focusedIndex.addListener(_onFocusChanged);
    widget.rowHasFocus.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant _RowItem<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.focusedIndex, widget.focusedIndex) ||
        !identical(oldWidget.rowHasFocus, widget.rowHasFocus)) {
      oldWidget.focusedIndex.removeListener(_onFocusChanged);
      oldWidget.rowHasFocus.removeListener(_onFocusChanged);
      widget.focusedIndex.addListener(_onFocusChanged);
      widget.rowHasFocus.addListener(_onFocusChanged);
    }
    _isFocused = _computeFocused();
  }

  @override
  void dispose() {
    widget.focusedIndex.removeListener(_onFocusChanged);
    widget.rowHasFocus.removeListener(_onFocusChanged);
    super.dispose();
  }

  void _onFocusChanged() {
    final focused = _computeFocused();
    if (focused == _isFocused) return;
    setState(() => _isFocused = focused);
  }

  @override
  Widget build(BuildContext context) => StaggeredBuild(
    stagger: widget.stagger,
    placeholder: SizedBox(width: widget.width),
    builder: (context) =>
        widget.builder(context, widget.item, widget.index, _isFocused),
  );
}
