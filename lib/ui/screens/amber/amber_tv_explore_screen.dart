import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show MediaServerClient;

import '../../../data/models/aggregated_item.dart';
import '../../../data/viewmodels/amber_explore_view_model.dart';
import '../../../data/viewmodels/amber_home_view_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../../util/tv_ui_scale.dart';
import '../../navigation/destinations.dart';
import '../../widgets/amber/amber_awards.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/tv_rows.dart';
import '../../widgets/focus/context_menu_sheet.dart';
import '../../widgets/navigation_layout.dart';
import 'amber_awards_screen.dart';
import 'amber_list_screen.dart';

/// This app's own page for finding something to watch, on a TV: what people
/// are watching now, in rows for a remote. Searching is a page of its own.
class AmberTvExploreScreen extends StatefulWidget {
  /// Only given by tests.
  final AmberExploreViewModel? viewModel;

  const AmberTvExploreScreen({super.key, this.viewModel});

  @override
  State<AmberTvExploreScreen> createState() => _AmberTvExploreScreenState();
}

class _AmberTvExploreScreenState extends State<AmberTvExploreScreen> {
  late final AmberExploreViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm =
        widget.viewModel ??
        AmberExploreViewModel(GetIt.instance<MediaServerClient>());
    unawaited(_vm.load());
  }

  @override
  void dispose() {
    if (widget.viewModel == null) _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: AppColorScheme.background,
      body: NavigationLayout(
        activeRoute: Destinations.search,
        child: ListenableBuilder(
          listenable: _vm,
          builder: (context, _) => TvRowsPage(
            title: l10n.exploreTitle,
            loading: _vm.isLoading,
            rows: [for (final shelf in _vm.shelves) _row(context, shelf, l10n)],
            empty: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 14,
              children: [
                Text(
                  _vm.failed ? l10n.failedToLoad : l10n.noItemsFound,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                FilledButton(
                  autofocus: true,
                  onPressed: () => unawaited(_vm.refresh()),
                  child: Text(l10n.retry),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  TvRow _row(BuildContext context, ExploreShelf shelf, AppLocalizations l10n) {
    final title = switch (shelf.kind) {
      ExploreShelfKind.popular => l10n.exploreTrending,
      ExploreShelfKind.topMovies => l10n.exploreTopMovies,
      ExploreShelfKind.genres => l10n.genres,
      ExploreShelfKind.topSeries => l10n.exploreTopSeries,
      ExploreShelfKind.awards => null,
      ExploreShelfKind.bestMovies => l10n.exploreBestMovies,
      ExploreShelfKind.bestSeries => l10n.exploreBestSeries,
      ExploreShelfKind.becauseYouWatched => l10n.exploreBecause(
        shelf.subject?.name ?? '',
      ),
      ExploreShelfKind.newHere => l10n.exploreNewHere,
      ExploreShelfKind.firstGenre ||
      ExploreShelfKind.secondGenre => shelf.genre?.label(l10n.localeName),
    };
    final api = _vm.imageApi;
    final opens = (apiOf: (AggregatedItem _) => api, whole: _vm.whole);
    return switch (shelf.kind) {
      ExploreShelfKind.popular => TvRow(
        id: shelf.kind,
        title: title,
        note: l10n.homeEveryDay,
        cardWidth: TvRow.bigWidth,
        cardHeight: TvRow.bigWidth * 9 / 16 + TvRow.captionOf(context),
        artHeight: TvRow.bigWidth * 9 / 16,
        radius: AmberWideCard.bigRadius,
        opens: opens,
        entries: shelf.items,
        art: _artOf,
        onOpen: (item) => openAmberItem(context, item as AggregatedItem),
        onHold: (item) =>
            unawaited(showContextMenu(context, item as AggregatedItem)),
        card: (_, item, _) => AmberWideCard(
          big: true,
          item: item as AggregatedItem,
          imageApi: api,
        ),
      ),
      ExploreShelfKind.genres => TvRow(
        id: shelf.kind,
        title: title,
        cardWidth: TvRow.wideWidth,
        cardHeight: TvRow.wideWidth * 9 / 16,
        artHeight: TvRow.wideWidth * 9 / 16,
        most: TvRow.tileGrows,
        entries: shelf.tiles,
        art: (tile) => switch ((tile as HomeTile).face) {
          final face? => _artOf(face),
          null => null,
        },
        onOpen: (tile) => _openGenre(tile as HomeTile),
        card: (_, tile, _) => AmberTileCard(
          name: (tile as HomeTile).label(
            AppLocalizations.of(context).localeName,
          ),
          note: null,
          face: tile.face,
          imageApi: api,
          onTap: () {},
        ),
      ),
      ExploreShelfKind.firstGenre ||
      ExploreShelfKind.secondGenre => _block(context, shelf, title),
      ExploreShelfKind.awards => _awards(shelf),
      _ => TvRow.posters(
        context,
        id: shelf.kind,
        title: title ?? '',
        items: shelf.items,
        apiOf: (_) => api,
        numbered: shelf.isNumbered,
        ranked:
            shelf.kind == ExploreShelfKind.bestMovies ||
            shelf.kind == ExploreShelfKind.bestSeries,
        opens: opens,
      ),
    };
  }

  String? _artOf(Object item) =>
      amberBackdropUrl(item as AggregatedItem, _vm.imageApi) ??
      amberPosterUrl(item, _vm.imageApi);

  void _openGenre(HomeTile genre) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AmberListScreen.posters(
          title: genre.label(AppLocalizations.of(context).localeName),
          imageApi: _vm.imageApi,
          load: _vm.readerOf(genre),
        ),
      ),
    ),
  );

  static final double _gap = tvPx(24);

  /// A genre's titles around one to read about, which is at the far side every
  /// other time.
  TvRow _block(BuildContext context, ExploreShelf shelf, String? title) {
    final wide = tvPx(815), small = tvPx(386);
    final height = wide * 9 / 16, low = small * 9 / 16;
    final turned = shelf.kind == ExploreShelfKind.secondGenre;
    final beside = turned ? 0.0 : wide + _gap;
    Rect of(int index) => index == 0
        ? Rect.fromLTWH(turned ? small * 2 + _gap * 2 : 0, 0, wide, height)
        : Rect.fromLTWH(
            beside + (index.isOdd ? 0 : small + _gap),
            index < 3 ? 0 : height - low,
            small,
            low,
          );
    return TvRow.spots(
      id: shelf.kind,
      title: title,
      height: height,
      art: _artOf,
      spots: [
        for (final (index, item) in shelf.items.take(5).indexed)
          TvSpot(
            at: of(index),
            entry: item,
            onOpen: () => openAmberItem(context, item),
            onHold: () => unawaited(showContextMenu(context, item)),
            child: index == 0
                ? AmberLeadCard(item: item, imageApi: _vm.imageApi)
                : AmberSmallCard(item: item, imageApi: _vm.imageApi),
          ),
      ],
    );
  }

  TvRow _awards(ExploreShelf shelf) {
    final cards = [
      for (final (movies, titles) in [
        (true, shelf.movies),
        (false, shelf.series),
      ])
        if (titles != null) (movies: movies, titles: titles),
    ];
    final width = tvPx(806), height = tvPx(340);
    return TvRow.spots(
      id: shelf.kind,
      height: height,
      spots: [
        for (final (index, card) in cards.indexed)
          TvSpot(
            at: Rect.fromLTWH(index * (width + _gap), 0, width, height),
            entry: card.movies,
            onOpen: () => AmberAwardsScreen.open(
              context,
              movies: card.movies,
              titles: card.titles,
              imageApi: _vm.imageApi,
            ),
            child: AmberAwardsCard(
              movies: card.movies,
              titles: card.titles,
              imageApi: _vm.imageApi,
              onTap: () {},
            ),
          ),
      ],
    );
  }
}
