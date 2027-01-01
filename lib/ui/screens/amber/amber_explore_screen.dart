import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show MediaServerClient;

import '../../../data/services/recent_searches_store.dart';
import '../../../data/viewmodels/amber_explore_view_model.dart';
import '../../../data/viewmodels/amber_home_view_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../navigation/destinations.dart';
import '../../widgets/amber/amber_awards.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_marks.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/bottom_nav/bottom_navbar.dart';
import '../../widgets/navigation_layout.dart';
import '../../widgets/skeleton/skeleton_shimmer.dart';
import 'amber_awards_screen.dart';
import 'amber_list_screen.dart';
import 'amber_orbit.dart';

/// This app's own page for finding something to watch: what people are
/// watching now, ready to go, and a search over the whole server.
class AmberExploreScreen extends StatefulWidget {
  /// Only given by tests.
  final AmberExploreViewModel? viewModel;

  /// Only the search, ready to type in, over what was looked for last.
  final bool searchOnly;

  const AmberExploreScreen({super.key, this.viewModel}) : searchOnly = false;

  const AmberExploreScreen.search({super.key, this.viewModel})
    : searchOnly = true;

  @override
  State<AmberExploreScreen> createState() => _AmberExploreScreenState();
}

class _AmberExploreScreenState extends State<AmberExploreScreen> {
  late final AmberExploreViewModel _vm;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  static const double _side = 20;
  static const double _gap = 12;

  @override
  void initState() {
    super.initState();
    _vm =
        widget.viewModel ??
        AmberExploreViewModel(GetIt.instance<MediaServerClient>());
    if (widget.searchOnly) {
      _recent = _recentStore.recent;
    } else {
      unawaited(_vm.load());
    }
  }

  List<String> _recent = const [];

  RecentSearchesStore get _recentStore => GetIt.instance<RecentSearchesStore>();

  /// Keeps what was typed, once it led somewhere.
  void _remember() {
    final query = _search.text.trim();
    if (!widget.searchOnly || query.isEmpty) return;
    unawaited(
      _recentStore.add(query).then((_) {
        if (mounted) setState(() => _recent = _recentStore.recent);
      }),
    );
  }

  void _searchAgain(String query) {
    _search.text = query;
    _searchFocus.unfocus();
    _vm.setQuery(query, now: true);
    _remember();
  }

  @override
  void dispose() {
    if (widget.viewModel == null) _vm.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// The full search also turns up people, episodes and every other server.
  void _searchEverything() {
    final query = _search.text.trim();
    if (query.isEmpty) return;
    _remember();
    unawaited(
      context.push(
        Uri(
          path: Destinations.search,
          queryParameters: {'query': query},
        ).toString(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColorScheme.background,
    body: NavigationLayout(
      activeRoute: widget.searchOnly ? Destinations.find : Destinations.search,
      child: ListenableBuilder(
        listenable: _vm,
        builder: (context, _) => RefreshIndicator(
          color: AppColorScheme.accent,
          backgroundColor: AppColorScheme.surface,
          edgeOffset: MediaQuery.paddingOf(context).top,
          onRefresh: widget.searchOnly ? () async {} : _vm.refresh,
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (notification) {
              final metrics = notification.metrics;
              if (_vm.query.isNotEmpty &&
                  metrics.axis == Axis.vertical &&
                  metrics.extentAfter < metrics.viewportDimension * 1.5) {
                unawaited(_vm.loadMore());
              }
              return false;
            },
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: _header(context)),
                if (_vm.query.isNotEmpty)
                  ..._results(context)
                else if (widget.searchOnly)
                  ..._recents(context)
                else
                  ..._shelves(context),
                SliverToBoxAdapter(
                  child: SizedBox(height: bottomNavContentPadding(context, 32)),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _header(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        _side,
        MediaQuery.paddingOf(context).top + 14,
        _side,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.searchOnly ? l10n.search : l10n.exploreTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    color: AppColorScheme.onBackground,
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (!widget.searchOnly)
                _OrbitButton(
                  onTap: () => unawaited(context.push(Destinations.orbit)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _SearchField(
            controller: _search,
            focusNode: _searchFocus,
            autofocus: widget.searchOnly,
            hint: l10n.searchYourLibrary,
            onChanged: _vm.setQuery,
            onSubmitted: (value) {
              _vm.setQuery(value, now: true);
              _remember();
            },
          ),
          if (_vm.query.isNotEmpty)
            TextButton.icon(
              onPressed: _searchEverything,
              icon: const Icon(Icons.travel_explore_rounded, size: 20),
              label: Text(l10n.exploreSearchEverything),
            ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }

  /// What was searched for last, each a tap away from being looked for again.
  List<Widget> _recents(BuildContext context) {
    if (_recent.isEmpty) return const [];
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsetsDirectional.only(
            start: _side,
            end: _side - 12,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.searchRecent,
                  style: text.titleMedium?.copyWith(
                    color: on,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  unawaited(_recentStore.clear());
                  setState(() => _recent = const []);
                },
                child: Text(l10n.clear),
              ),
            ],
          ),
        ),
      ),
      SliverList.builder(
        itemCount: _recent.length,
        itemBuilder: (context, index) => InkWell(
          onTap: () => _searchAgain(_recent[index]),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: _side,
              vertical: 13,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.history_rounded,
                  size: 20,
                  color: on.withValues(alpha: 0.5),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: BidiText(
                    _recent[index],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyLarge?.copyWith(color: on),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ];
  }

  List<Widget> _shelves(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final shelves = _vm.shelves;
    if (shelves.isEmpty && !_vm.isLoading) {
      return [
        SliverToBoxAdapter(
          child: _Nothing(
            icon: _vm.failed
                ? Icons.cloud_off_rounded
                : Icons.movie_filter_outlined,
            message: _vm.failed ? l10n.failedToLoad : l10n.noItemsFound,
            action: l10n.retry,
            onAction: () => unawaited(_vm.refresh()),
          ),
        ),
      ];
    }
    if (shelves.isEmpty) {
      return [
        for (var i = 0; i < 2; i++)
          SliverToBoxAdapter(child: _SkeletonShelf(width: _posterWidth)),
      ];
    }
    return [
      for (final shelf in shelves)
        SliverToBoxAdapter(
          key: ValueKey(shelf.kind),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 26),
            child: _shelf(context, shelf),
          ),
        ),
    ];
  }

  /// About three posters and a bit across a phone.
  double get _posterWidth {
    final width = MediaQuery.sizeOf(context).width;
    return width >= 600 ? 150.0 : (width - _side - _gap * 2) / 3.2;
  }

  /// One large card with the next one showing beside it.
  double get _bigWidth =>
      math.min(MediaQuery.sizeOf(context).width * 0.84, 460);

  Widget _shelf(BuildContext context, ExploreShelf shelf) {
    final l10n = AppLocalizations.of(context);
    final items = shelf.items;
    double caption(double height) =>
        MediaQuery.textScalerOf(context).scale(height) + 4;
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
    final poster = _posterWidth;
    final wide = poster * 1.75;
    final Widget body;
    if (shelf.kind == ExploreShelfKind.awards) {
      body = _awards(shelf);
    } else if (shelf.isGenre) {
      body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: _side),
        child: AmberGenreBlock(
          items: items,
          imageApi: _vm.imageApi,
          turned: shelf.kind == ExploreShelfKind.secondGenre,
          gap: _gap,
        ),
      );
    } else if (shelf.kind == ExploreShelfKind.genres) {
      body = _row(
        height: wide * 9 / 16,
        count: shelf.tiles.length,
        card: (index) {
          final tile = shelf.tiles[index];
          return SizedBox(
            key: ValueKey(tile.name),
            width: wide,
            child: AmberTileCard(
              name: tile.label(l10n.localeName),
              note: null,
              face: tile.face,
              imageApi: _vm.imageApi,
              onTap: () => _openGenre(tile),
            ),
          );
        },
      );
    } else if (shelf.kind == ExploreShelfKind.popular) {
      body = _row(
        height: _bigWidth * 9 / 16 + caption(AmberWideCard.captionHeight),
        count: items.length,
        card: (index) => SizedBox(
          key: ValueKey(items[index].id),
          width: _bigWidth,
          child: AmberWideCard(
            big: true,
            item: items[index],
            imageApi: _vm.imageApi,
          ),
        ),
      );
    } else {
      final numbered = shelf.isNumbered;
      final width = poster * (numbered ? 1.12 : 1);
      final best =
          shelf.kind == ExploreShelfKind.bestMovies ||
          shelf.kind == ExploreShelfKind.bestSeries;
      body = _row(
        height: width * 1.5 + caption(AmberPosterCard.captionHeight),
        count: items.length,
        card: (index) {
          final card = SizedBox(
            key: ValueKey(items[index].id),
            width: width,
            child: AmberPosterCard(
              item: items[index],
              imageApi: _vm.imageApi,
              rank: best ? index + 1 : null,
            ),
          );
          return numbered
              ? SizedBox(
                  key: ValueKey(items[index].id),
                  width: AmberNumbered.widthOf(index + 1, width),
                  child: AmberNumbered(rank: index + 1, child: card),
                )
              : card;
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          _heading(
            context,
            title,
            note: shelf.kind == ExploreShelfKind.popular
                ? l10n.homeEveryDay
                : null,
            onTap: shelf.genre == null ? null : () => _openGenre(shelf.genre!),
          ),
        body,
      ],
    );
  }

  Widget _heading(
    BuildContext context,
    String title, {
    String? note,
    VoidCallback? onTap,
  }) {
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final row = Padding(
      padding: const EdgeInsets.fromLTRB(_side, 0, _side, 12),
      child: Row(
        spacing: 9,
        children: [
          Flexible(
            child: BidiText(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.titleLarge?.copyWith(
                color: on,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (note != null)
            Text(
              note,
              style: text.bodySmall?.copyWith(color: on.withValues(alpha: 0.5)),
            ),
          if (onTap != null)
            // Turns with the reading direction by itself.
            Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: on.withValues(alpha: 0.6),
            ),
        ],
      ),
    );
    return onTap == null
        ? row
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: row,
          );
  }

  Widget _row({
    required double height,
    required int count,
    required Widget Function(int index) card,
  }) => SizedBox(
    height: height,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: _side),
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(width: _gap),
      itemBuilder: (_, index) => card(index),
    ),
  );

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

  /// The films that won and the shows, one over the other on a phone.
  Widget _awards(ExploreShelf shelf) {
    final cards = [
      for (final (movies, titles) in [
        (true, shelf.movies),
        (false, shelf.series),
      ])
        if (titles != null)
          AmberAwardsCard(
            movies: movies,
            titles: titles,
            imageApi: _vm.imageApi,
            onTap: () => AmberAwardsScreen.open(
              context,
              movies: movies,
              titles: titles,
              imageApi: _vm.imageApi,
            ),
          ),
    ];
    final beside = MediaQuery.sizeOf(context).width >= 680;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _side),
      child: beside
          ? Row(
              spacing: _gap,
              children: [
                for (final card in cards) Expanded(child: card),
                if (cards.length == 1) const Spacer(),
              ],
            )
          : Column(spacing: _gap, children: cards),
    );
  }

  List<Widget> _results(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final items = _vm.results;
    final width = MediaQuery.sizeOf(context).width;
    // Three across a phone, and as many as fit at a comfortable size on
    // anything wider.
    final columns = math.max(3, ((width - _side * 2) / 160).floor());
    final card = (width - _side * 2 - _gap * (columns - 1)) / columns;
    final caption =
        MediaQuery.textScalerOf(context).scale(AmberPosterCard.captionHeight) +
        2;
    return [
      if (items.isEmpty && !_vm.isSearching)
        SliverToBoxAdapter(
          child: _Nothing(
            icon: Icons.search_off_rounded,
            message: l10n.exploreNothingFound,
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: _side),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: _gap,
              mainAxisSpacing: 14,
              mainAxisExtent: card * 1.5 + caption,
            ),
            itemCount: items.length,
            itemBuilder: (_, index) => AmberPosterCard(
              key: ValueKey(items[index].id),
              item: items[index],
              imageApi: _vm.imageApi,
              onOpened: _remember,
            ),
          ),
        ),
      if (_vm.isSearching)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: SizedBox.square(
                dimension: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColorScheme.accent,
                ),
              ),
            ),
          ),
        ),
    ];
  }
}

class _SkeletonShelf extends StatelessWidget {
  final double width;

  const _SkeletonShelf({required this.width});

  @override
  Widget build(BuildContext context) => SkeletonShimmer(
    child: Padding(
      padding: const EdgeInsetsDirectional.only(start: 20, bottom: 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SkeletonBox(width: 150, height: 20),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            child: Row(
              spacing: 12,
              children: [
                for (var i = 0; i < 6; i++)
                  SkeletonBox(
                    width: width,
                    height: width * 1.5,
                    borderRadius: ThemeRegistry.active.borders.cardRadius,
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autofocus;
  final String hint;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  const _SearchField({
    required this.controller,
    required this.focusNode,
    this.autofocus = false,
    required this.hint,
    required this.onChanged,
    required this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final style = Theme.of(context).textTheme.bodyLarge?.copyWith(color: on);
    UnderlineInputBorder line(Color color) =>
        UnderlineInputBorder(borderSide: BorderSide(color: color));
    final idle = line(on.withValues(alpha: 0.18));
    return TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: TextInputAction.search,
      autocorrect: false,
      style: style,
      cursorColor: AppColorScheme.accent,
      decoration: InputDecoration(
        filled: false,
        border: idle,
        enabledBorder: idle,
        focusedBorder: line(AppColorScheme.accent),
        contentPadding: const EdgeInsets.symmetric(vertical: 13),
        hintText: hint,
        hintStyle: style?.copyWith(color: on.withValues(alpha: 0.5)),
        prefixIcon: Padding(
          padding: const EdgeInsetsDirectional.only(end: 10),
          child: Icon(Icons.search_rounded, color: on.withValues(alpha: 0.6)),
        ),
        prefixIconConstraints: const BoxConstraints(minHeight: 48),
        suffixIcon: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) => value.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: AppLocalizations.of(context).clear,
                  icon: Icon(
                    Icons.close_rounded,
                    color: on.withValues(alpha: 0.6),
                  ),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
        ),
      ),
    );
  }
}

class _Nothing extends StatelessWidget {
  final IconData icon;
  final String message;
  final String? action;
  final VoidCallback? onAction;

  const _Nothing({
    required this.icon,
    required this.message,
    this.action,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(32, 72, 32, 0),
    child: Column(
      spacing: 14,
      children: [
        Icon(
          icon,
          size: 46,
          color: AppColorScheme.onBackground.withValues(alpha: 0.4),
        ),
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: AppColorScheme.onBackground.withValues(alpha: 0.7),
          ),
        ),
        if (action case final label?)
          TextButton(onPressed: onAction, child: Text(label)),
      ],
    ),
  );
}

/// The way into Orbit: its rings, slowly turning, beside its name.
class _OrbitButton extends StatefulWidget {
  final VoidCallback onTap;

  const _OrbitButton({required this.onTap});

  @override
  State<_OrbitButton> createState() => _OrbitButtonState();
}

class _OrbitButtonState extends State<_OrbitButton>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _turn.stop();
    } else if (!_turn.isAnimating) {
      unawaited(_turn.repeat());
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AmberPressable(
    child: InkWell(
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(999),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            RepaintBoundary(
              child: RotationTransition(turns: _turn, child: const OrbitMark()),
            ),
            Text(
              AppLocalizations.of(context).orbitTitle,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColorScheme.onBackground,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
