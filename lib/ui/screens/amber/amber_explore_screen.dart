import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi, MediaServerClient;

import '../../../booplayer/artwork_choices.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../data/services/recent_searches_store.dart';
import '../../../data/viewmodels/amber_explore_view_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../navigation/destinations.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_marks.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/bottom_nav/bottom_navbar.dart';
import '../../widgets/logo_view.dart';
import '../../widgets/navigation_layout.dart';
import '../../widgets/offline_aware_image.dart';
import '../../widgets/skeleton/skeleton_shimmer.dart';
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
    final lead = _vm.lead;
    return [
      if (lead != null)
        SliverToBoxAdapter(
          child: _Lead(item: lead, imageApi: _vm.imageApi),
        ),
      for (final shelf in shelves)
        SliverToBoxAdapter(
          key: ValueKey(shelf.kind),
          child: _shelf(context, shelf),
        ),
    ];
  }

  /// About three posters and a bit across a phone.
  double get _posterWidth {
    final width = MediaQuery.sizeOf(context).width;
    return width >= 600 ? 150.0 : (width - _side - _gap * 2) / 3.2;
  }

  Widget _shelf(BuildContext context, ExploreShelf shelf) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final numbered = shelf.kind == ExploreShelfKind.trending;
    final poster = _posterWidth * (numbered ? 1.15 : 1);
    final caption =
        MediaQuery.textScalerOf(context).scale(AmberPosterCard.captionHeight) +
        4;
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: _side),
            child: BidiText(
              switch (shelf.kind) {
                ExploreShelfKind.trending => l10n.exploreTrending,
                ExploreShelfKind.movies => l10n.exploreMovies,
                ExploreShelfKind.series => l10n.exploreSeries,
                ExploreShelfKind.becauseYouWatched => l10n.exploreBecause(
                  shelf.subject?.name ?? '',
                ),
                ExploreShelfKind.best => l10n.exploreBest,
                ExploreShelfKind.newHere => l10n.exploreNewHere,
              },
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.titleLarge?.copyWith(
                color: on,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (numbered)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: _side),
              child: Text(
                l10n.exploreTrendingNote,
                style: text.bodySmall?.copyWith(
                  color: on.withValues(alpha: 0.55),
                ),
              ),
            ),
          const SizedBox(height: 12),
          SizedBox(
            height: poster * 1.5 + caption,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: _side),
              itemCount: shelf.items.length,
              separatorBuilder: (_, _) => const SizedBox(width: _gap),
              itemBuilder: (_, index) {
                final item = shelf.items[index];
                final card = SizedBox(
                  key: ValueKey(item.id),
                  width: poster,
                  child: AmberPosterCard(item: item, imageApi: _vm.imageApi),
                );
                return numbered
                    ? _Ranked(rank: index + 1, poster: poster, child: card)
                    : card;
              },
            ),
          ),
        ],
      ),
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

/// The most watched title, wide across the page and fading into it.
class _Lead extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;

  const _Lead({required this.item, required this.imageApi});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ArtworkChoices.instance,
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final width = MediaQuery.sizeOf(context).width;
    final backdrop = amberBackdropUrl(item, imageApi, width: 1280);
    final logo = amberLogoUrl(item, imageApi);
    final facts = [
      ...item.genres.take(2),
      if (item.productionYear != null) '${item.productionYear}',
    ].join(' · ');
    final name = BidiText(
      item.name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: text.headlineSmall?.copyWith(
        color: on,
        fontWeight: FontWeight.w700,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: SizedBox(
        height: math.min(width * 0.62, 380),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (backdrop != null)
              ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x00FFFFFF),
                    Color(0xE6FFFFFF),
                    Color(0xE6FFFFFF),
                    Color(0x00FFFFFF),
                  ],
                  stops: [0, 0.16, 0.5, 1],
                ).createShader(bounds),
                child: OfflineAwareImage(
                  imageUrl: backdrop,
                  fit: BoxFit.cover,
                  sourceAspectRatio: 16 / 9,
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            PositionedDirectional(
              start: 20,
              end: 20,
              bottom: 6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (logo != null)
                    LogoView(imageUrl: logo, maxWidth: 210, maxHeight: 78)
                  else
                    name,
                  if (facts.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      facts,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(
                        color: on.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: () => openAmberItem(context, item)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A poster standing in front of its place in the list.
class _Ranked extends StatelessWidget {
  final int rank;
  final double poster;
  final Widget child;

  const _Ranked({
    required this.rank,
    required this.poster,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final size = poster * 1.02;
    // Two digits need more of the number out in the open.
    final room = poster * (rank > 9 ? 0.72 : 0.4);
    TextStyle style({Color? color, Paint? paint}) => TextStyle(
      fontFamily: Theme.of(context).textTheme.titleLarge?.fontFamily,
      fontSize: size,
      height: 1,
      fontWeight: FontWeight.w700,
      letterSpacing: rank > 9 ? -size * 0.08 : 0,
      color: color,
      foreground: paint,
    );
    Text number(TextStyle style) =>
        Text('$rank', textScaler: TextScaler.noScaling, style: style);
    return SizedBox(
      width: room + poster,
      child: Stack(
        children: [
          PositionedDirectional(
            start: 0,
            top: poster * 1.5 - size * 1.02,
            child: ExcludeSemantics(
              child: Stack(
                children: [
                  number(
                    style(
                      paint: Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = 3
                        ..color = AppColorScheme.accent.withValues(alpha: 0.75),
                    ),
                  ),
                  number(style(color: AppColorScheme.background)),
                ],
              ),
            ),
          ),
          PositionedDirectional(top: 0, bottom: 0, end: 0, child: child),
        ],
      ),
    );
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
