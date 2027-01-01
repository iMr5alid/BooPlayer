import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show MediaServerClient;

import '../../../data/viewmodels/amber_explore_view_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../navigation/destinations.dart';
import '../../widgets/amber/tv_rows.dart';
import '../../widgets/navigation_layout.dart';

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
            rows: [
              for (final shelf in _vm.shelves)
                TvRow.posters(
                  context,
                  id: shelf.kind,
                  title: switch (shelf.kind) {
                    ExploreShelfKind.trending => l10n.exploreTrending,
                    ExploreShelfKind.movies => l10n.exploreMovies,
                    ExploreShelfKind.series => l10n.exploreSeries,
                    ExploreShelfKind.becauseYouWatched => l10n.exploreBecause(
                      shelf.subject?.name ?? '',
                    ),
                    ExploreShelfKind.best => l10n.exploreBest,
                    ExploreShelfKind.newHere => l10n.exploreNewHere,
                  },
                  items: shelf.items,
                  apiOf: (_) => _vm.imageApi,
                  ranked: shelf.kind == ExploreShelfKind.trending,
                ),
            ],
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
}
