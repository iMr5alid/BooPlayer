import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi;

import '../../../data/models/aggregated_item.dart';
import '../../../data/viewmodels/amber_home_view_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_surface.dart';
import '../../widgets/amber/amber_tv_page.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/bottom_nav/bottom_navbar.dart';
import '../../widgets/navigation_layout.dart';

/// The whole of one of Home's rows: a grid that reads on as it's scrolled.
class AmberListScreen<T> extends StatefulWidget {
  final String title;

  /// Reads on from [start]. An empty answer ends the list.
  final Future<List<T>> Function(int start) load;
  final Widget Function(BuildContext context, T entry, int index) card;

  /// Wide cards go two across a phone, and posters three.
  final bool wide;

  /// What a card needs under its picture, before the text is scaled.
  final double caption;

  /// What stands between the title and the grid.
  final WidgetBuilder? head;

  const AmberListScreen({
    super.key,
    required this.title,
    required this.load,
    required this.card,
    required this.wide,
    required this.caption,
    this.head,
  });

  /// Titles as posters.
  static Widget posters({
    required String title,
    required ImageApi imageApi,
    required Future<List<AggregatedItem>> Function(int start) load,
    bool numbered = false,
  }) => AmberListScreen<AggregatedItem>(
    title: title,
    load: load,
    wide: false,
    caption: AmberPosterCard.captionHeight,
    card: (context, item, index) => AmberPosterCard(
      key: ValueKey(item.id),
      item: item,
      imageApi: imageApi,
      rank: numbered ? index + 1 : null,
    ),
  );

  /// Platforms, genres or collections.
  static Widget tiles({
    required String title,
    required ImageApi imageApi,
    required Future<List<HomeTile>> Function(int start) load,
    required void Function(BuildContext context, HomeTile tile) onOpen,
  }) => AmberListScreen<HomeTile>(
    title: title,
    load: load,
    wide: true,
    caption: 0,
    card: (context, tile, _) => AmberTileCard(
      name: tile.label(AppLocalizations.of(context).localeName),
      note: tile.count == null
          ? null
          : AppLocalizations.of(context).homeTitles(tile.count!),
      face: tile.face,
      imageApi: imageApi,
      onTap: () => onOpen(context, tile),
    ),
  );

  @override
  State<AmberListScreen<T>> createState() => _AmberListScreenState<T>();
}

class _AmberListScreenState<T> extends State<AmberListScreen<T>> {
  final List<T> _entries = [];
  bool _loading = false;
  bool _ended = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_more());
  }

  Future<void> _more() async {
    if (_loading || _ended) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final found = await widget.load(_entries.length);
      if (!mounted) return;
      _entries.addAll(found);
      _ended = found.isEmpty;
    } catch (error) {
      debugPrint('[List] ${widget.title} did not load: $error');
      if (!mounted) return;
      _failed = true;
    }
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColorScheme.background,
      body: NavigationLayout(
        child: AmberTvPage(
          ready: _entries.isNotEmpty,
          child: Builder(builder: _list),
        ),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final width = MediaQuery.sizeOf(context).width - 40;
    final columns = widget.wide
        ? math.max(2, (width / 280).floor())
        : math.max(3, (width / (amberTv ? 120 : 160)).floor());
    final card = (width - 12 * (columns - 1)) / columns;
    final caption = widget.caption == 0
        ? 0.0
        : MediaQuery.textScalerOf(context).scale(widget.caption) + 2;
    return NotificationListener<ScrollUpdateNotification>(
      onNotification: (notification) {
        final metrics = notification.metrics;
        if (metrics.extentAfter < metrics.viewportDimension * 1.5 && !_failed) {
          unawaited(_more());
        }
        return false;
      },
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                14,
                MediaQuery.paddingOf(context).top + 10,
                20,
                16,
              ),
              child: Row(
                spacing: 12,
                children: [
                  // A remote has its own.
                  if (!amberTv)
                    AmberIconButton(
                      // Turns with the reading direction by itself.
                      icon: Icons.arrow_back_rounded,
                      tooltip: l10n.back,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  Expanded(
                    child: BidiText(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.headlineSmall?.copyWith(
                        color: on,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.head != null && _entries.isNotEmpty)
            SliverToBoxAdapter(child: Builder(builder: widget.head!)),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 12,
                mainAxisSpacing: widget.wide ? 12 : 14,
                mainAxisExtent: card * (widget.wide ? 9 / 16 : 1.5) + caption,
              ),
              itemCount: _entries.length,
              itemBuilder: (context, index) =>
                  widget.card(context, _entries[index], index),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: _loading
                    ? CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColorScheme.accent,
                      )
                    : _failed
                    ? Column(
                        children: [
                          Text(l10n.failedToLoad, style: text.bodyMedium),
                          TextButton(
                            onPressed: () => unawaited(_more()),
                            child: Text(l10n.retry),
                          ),
                        ],
                      )
                    : _entries.isEmpty
                    ? Text(l10n.noItemsFound, style: text.bodyLarge)
                    : null,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(height: bottomNavContentPadding(context, 12)),
          ),
        ],
      ),
    );
  }
}
