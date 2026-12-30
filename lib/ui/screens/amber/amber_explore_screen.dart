import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show MediaServerClient;

import '../../../data/viewmodels/amber_explore_view_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../navigation/destinations.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_surface.dart';
import '../../widgets/bottom_nav/bottom_navbar.dart';
import '../../widgets/navigation_layout.dart';
import '../../widgets/overlay_sheet.dart';
import '../../widgets/skeleton/skeleton_shimmer.dart';
import 'amber_genre_look.dart';

/// This app's own page for finding something to watch: search, films or
/// shows, a genre, and a wall of posters.
class AmberExploreScreen extends StatefulWidget {
  const AmberExploreScreen({super.key});

  @override
  State<AmberExploreScreen> createState() => _AmberExploreScreenState();
}

class _AmberExploreScreenState extends State<AmberExploreScreen> {
  late final AmberExploreViewModel _vm;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  static const double _side = 20;

  @override
  void initState() {
    super.initState();
    _vm = AmberExploreViewModel(GetIt.instance<MediaServerClient>());
    unawaited(_vm.load());
  }

  @override
  void dispose() {
    _vm.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// The full search also turns up people, episodes and every other server.
  void _searchEverything() {
    final query = _search.text.trim();
    if (query.isEmpty) return;
    unawaited(
      context.push(
        Uri(
          path: Destinations.search,
          queryParameters: {'query': query},
        ).toString(),
      ),
    );
  }

  void _surpriseMe() {
    final items = _vm.items;
    if (items.isEmpty) return;
    openAmberItem(context, items[math.Random().nextInt(items.length)]);
  }

  static String _sortLabel(ExploreSort sort, AppLocalizations l10n) =>
      switch (sort) {
        ExploreSort.recentlyAdded => l10n.exploreSortRecentlyAdded,
        ExploreSort.name => l10n.exploreSortName,
        ExploreSort.releaseDate => l10n.exploreSortReleaseDate,
        ExploreSort.rating => l10n.exploreSortRating,
      };

  void _pickSort() {
    final l10n = AppLocalizations.of(context);
    unawaited(
      showFocusRestoringModalBottomSheet<void>(
        context: context,
        backgroundColor: AppColorScheme.surface,
        showDragHandle: true,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (sheet) => _Sheet(
          title: l10n.sortBy,
          children: [
            for (final sort in ExploreSort.values)
              _SheetTile(
                label: _sortLabel(sort, l10n),
                selected: sort == _vm.sort,
                onTap: () {
                  _vm.setSort(sort);
                  Navigator.of(sheet).pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  void _pickFilters() {
    final l10n = AppLocalizations.of(context);
    unawaited(
      showFocusRestoringModalBottomSheet<void>(
        context: context,
        backgroundColor: AppColorScheme.surface,
        showDragHandle: true,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (_) => ListenableBuilder(
          listenable: _vm,
          builder: (context, _) => _Sheet(
            title: l10n.filters,
            children: [
              _SheetTile(
                label: l10n.exploreUnwatchedOnly,
                selected: _vm.unwatchedOnly,
                onTap: () => _vm.setFilters(
                  unwatchedOnly: !_vm.unwatchedOnly,
                  favoritesOnly: _vm.favoritesOnly,
                ),
              ),
              _SheetTile(
                label: l10n.exploreFavoritesOnly,
                selected: _vm.favoritesOnly,
                onTap: () => _vm.setFilters(
                  unwatchedOnly: _vm.unwatchedOnly,
                  favoritesOnly: !_vm.favoritesOnly,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColorScheme.background,
    body: NavigationLayout(
      activeRoute: Destinations.search,
      child: ListenableBuilder(
        listenable: _vm,
        builder: (context, _) => RefreshIndicator(
          color: AppColorScheme.accent,
          backgroundColor: AppColorScheme.surface,
          edgeOffset: MediaQuery.paddingOf(context).top,
          onRefresh: _vm.refresh,
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (notification) {
              final metrics = notification.metrics;
              if (metrics.axis == Axis.vertical &&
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
                ..._results(context),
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
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final genres = _vm.genres;
    return Padding(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: _side),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.exploreTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.headlineLarge?.copyWith(
                      color: on,
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                AmberGlass(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ToolbarButton(
                        icon: Icons.tune_rounded,
                        tooltip: l10n.filters,
                        lit: _vm.filtered,
                        onPressed: _pickFilters,
                      ),
                      _ToolbarButton(
                        icon: Icons.swap_vert_rounded,
                        tooltip: l10n.sortBy,
                        lit: _vm.sort != ExploreSort.recentlyAdded,
                        onPressed: _pickSort,
                      ),
                      _ToolbarButton(
                        icon: Icons.shuffle_rounded,
                        tooltip: l10n.exploreSurpriseMe,
                        onPressed: _vm.items.isEmpty ? null : _surpriseMe,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: _side),
            child: _SearchField(
              controller: _search,
              focusNode: _searchFocus,
              hint: l10n.searchYourLibrary,
              onChanged: _vm.setQuery,
              onSubmitted: (value) => _vm.setQuery(value, now: true),
            ),
          ),
          const SizedBox(height: 16),
          _chips([
            for (final kind in ExploreKind.values)
              AmberChip(
                label: switch (kind) {
                  ExploreKind.movies => l10n.movies,
                  ExploreKind.series => l10n.series,
                },
                selected: kind == _vm.kind,
                onTap: () => _vm.setKind(kind),
              ),
          ]),
          if (genres.isNotEmpty) ...[
            const SizedBox(height: 12),
            _chips([
              AmberChip(
                label: l10n.exploreAll,
                icon: Icons.apps_rounded,
                selected: _vm.genre == null,
                onTap: () => _vm.setGenre(null),
              ),
              for (final genre in genres)
                AmberChip(
                  label: genre,
                  icon: genreLook(genre)?.icon,
                  iconColor: genreLook(genre)?.color,
                  selected: genre == _vm.genre,
                  onTap: () =>
                      _vm.setGenre(genre == _vm.genre ? null : genre),
                ),
            ]),
          ],
          if (_search.text.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(
                start: _side - 8,
                top: 8,
              ),
              child: TextButton.icon(
                onPressed: _searchEverything,
                icon: const Icon(Icons.travel_explore_rounded, size: 20),
                label: Text(l10n.exploreSearchEverything),
              ),
            ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }

  Widget _chips(List<Widget> chips) => SizedBox(
    height: AmberChip.height,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      // The selected chip's glow reaches past the row.
      clipBehavior: Clip.none,
      padding: const EdgeInsets.symmetric(horizontal: _side),
      itemCount: chips.length,
      separatorBuilder: (_, _) => const SizedBox(width: 10),
      itemBuilder: (_, index) => chips[index],
    ),
  );

  List<Widget> _results(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final items = _vm.items;
    final width = MediaQuery.sizeOf(context).width;
    // Three across a phone, and as many as fit at a comfortable size on
    // anything wider.
    final columns = math.max(3, ((width - _side * 2) / 160).floor());
    const gap = 12.0;
    final card = (width - _side * 2 - gap * (columns - 1)) / columns;
    final caption =
        MediaQuery.textScalerOf(context).scale(AmberPosterCard.captionHeight) +
        2;
    final grid = SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: columns,
      crossAxisSpacing: gap,
      mainAxisSpacing: 14,
      mainAxisExtent: card * 1.5 + caption,
    );

    if (items.isEmpty && !_vm.isLoading) {
      return [
        SliverToBoxAdapter(
          child: _Nothing(
            icon: _vm.failed
                ? Icons.cloud_off_rounded
                : Icons.search_off_rounded,
            message: _vm.failed ? l10n.failedToLoad : l10n.exploreEmpty,
            action: _vm.failed ? l10n.retry : null,
            onAction: () => unawaited(_vm.refresh()),
          ),
        ),
      ];
    }
    return [
      if (items.isEmpty)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: _side),
          sliver: SliverGrid.builder(
            gridDelegate: grid,
            itemCount: columns * 3,
            itemBuilder: (_, _) => SkeletonShimmer(
              child: Column(
                children: [
                  SkeletonBox(
                    width: card,
                    height: card * 1.5,
                    borderRadius: ThemeRegistry.active.borders.cardRadius,
                  ),
                ],
              ),
            ),
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: _side),
          sliver: SliverGrid.builder(
            gridDelegate: grid,
            itemCount: items.length,
            itemBuilder: (_, index) => AmberPosterCard(
              key: ValueKey(items[index].id),
              item: items[index],
              imageApi: _vm.imageApi,
            ),
          ),
        ),
      if (items.isNotEmpty && _vm.isLoading)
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

class _ToolbarButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool lit;
  final VoidCallback? onPressed;

  const _ToolbarButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.lit = false,
  });

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    iconSize: 22,
    constraints: const BoxConstraints.tightFor(width: 48, height: 48),
    color: lit ? AppColorScheme.accent : AppColorScheme.onBackground,
    disabledColor: AppColorScheme.onBackground.withValues(alpha: 0.35),
    icon: Icon(icon),
  );
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.onChanged,
    required this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final style = Theme.of(context).textTheme.bodyLarge?.copyWith(color: on);
    const none = OutlineInputBorder(borderSide: BorderSide.none);
    return AmberGlass(
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        textInputAction: TextInputAction.search,
        autocorrect: false,
        style: style,
        cursorColor: AppColorScheme.accent,
        decoration: InputDecoration(
          filled: false,
          border: none,
          enabledBorder: none,
          focusedBorder: none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          hintText: hint,
          hintStyle: style?.copyWith(color: on.withValues(alpha: 0.5)),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: on.withValues(alpha: 0.6),
          ),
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
      ),
    );
  }
}

class _Sheet extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _Sheet({required this.title, required this.children});

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ...children,
        ],
      ),
    ),
  );
}

class _SheetTile extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SheetTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      onTap: onTap,
      title: Text(
        label,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
          color: selected ? AppColorScheme.accent : AppColorScheme.onSurface,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      trailing: selected
          ? Icon(Icons.check_rounded, color: AppColorScheme.accent)
          : null,
    ),
  );
}

class _Nothing extends StatelessWidget {
  final IconData icon;
  final String message;
  final String? action;
  final VoidCallback onAction;

  const _Nothing({
    required this.icon,
    required this.message,
    required this.action,
    required this.onAction,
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
