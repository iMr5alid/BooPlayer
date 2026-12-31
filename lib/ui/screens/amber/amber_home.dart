import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show MediaServerClient;

import '../../../auth/repositories/user_repository.dart';
import '../../../booplayer/artwork_choices.dart';
import '../../../booplayer/home_layout.dart';
import '../../../booplayer/personal_marks.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../data/models/home_row.dart';
import '../../../data/services/amber_catalog.dart';
import '../../../data/services/user_data_sync.dart';
import '../../../data/viewmodels/amber_home_view_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../../preference/preference_constants.dart';
import '../../../preference/user_preferences.dart';
import '../../../util/game_library.dart';
import '../../util/home_row_title_localizer.dart';
import '../../navigation/destinations.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_marks.dart';
import '../../widgets/amber/amber_surface.dart';
import '../../widgets/app_brand.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/bottom_nav/bottom_nav_controller.dart';
import '../../widgets/bottom_nav/bottom_nav_tab.dart';
import '../../widgets/bottom_nav/bottom_navbar.dart';
import '../../widgets/focus/context_action.dart';
import '../../widgets/logo_view.dart';
import '../../widgets/offline_aware_image.dart';
import '../../widgets/skeleton/skeleton_shimmer.dart';
import '../home/home_row_source.dart';
import '../home/home_screen.dart';
import 'amber_list_screen.dart';
import 'home_layout_sheet.dart';

/// The titles the top of Home turns through: the newest of each library in
/// turn, so one busy library can't fill it. Only titles with a picture to
/// show count, and Continue Watching stands in for an empty library.
@visibleForTesting
List<AggregatedItem> amberHeroItems(List<HomeRow> rows, {int limit = 6}) {
  bool drawable(AggregatedItem item) =>
      const {'Movie', 'Series', 'Episode'}.contains(item.type) &&
      (item.backdropImageTags.isNotEmpty ||
          item.parentBackdropImageTags.isNotEmpty ||
          item.primaryImageTag != null);
  final latest = [
    for (final row in rows)
      if (row.rowType == HomeRowType.latestMedia ||
          row.rowType == HomeRowType.recentlyReleased)
        row.items.where(drawable).toList(),
  ];
  final sources = latest.any((items) => items.isNotEmpty)
      ? latest
      : [
          for (final row in rows)
            if (row.rowType == HomeRowType.resume)
              row.items.where(drawable).toList(),
        ];
  final longest = sources.fold(0, (most, items) => math.max(most, items.length));
  final seen = <String>{};
  final out = <AggregatedItem>[];
  for (var i = 0; i < longest; i++) {
    for (final items in sources) {
      if (i >= items.length) continue;
      final item = items[i];
      // Several new episodes of a show are one title here.
      if (!seen.add(item.seriesId ?? item.id)) continue;
      out.add(item);
      if (out.length == limit) return out;
    }
  }
  return out;
}

/// The newest titles of every library in one row, a title from each in turn.
@visibleForTesting
List<AggregatedItem> amberAddedItems(List<HomeRow> latest, {int limit = 20}) {
  final seen = <String>{};
  return takingTurns([
        for (final row in latest)
          if (!row.isAudio) row.items,
      ])
      .where((item) => seen.add(item.seriesId ?? item.id))
      .take(limit)
      .toList();
}

/// This app's own Home for phones and tablets: a few new titles to turn
/// through at the top, each melting into the page, and the viewer's rows
/// under them.
class AmberHome extends StatefulWidget {
  final HomeRowSource source;
  final UserPreferences prefs;
  final ValueNotifier<bool>? isScrolledToTop;

  /// For tests. Made here from the active server without one.
  final AmberHomeViewModel? viewModel;

  const AmberHome({
    super.key,
    required this.source,
    required this.prefs,
    this.isScrolledToTop,
    this.viewModel,
  });

  @override
  State<AmberHome> createState() => AmberHomeState();
}

class AmberHomeState extends State<AmberHome> with WidgetsBindingObserver {
  final _scroll = ScrollController();
  final _atTop = ValueNotifier(true);
  late final AmberHomeViewModel _own;
  late final Listenable _changes = Listenable.merge([
    widget.source,
    _own,
    HomeLayout.instance,
  ]);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addObserver(this);
    _own =
        widget.viewModel ??
        AmberHomeViewModel(GetIt.instance<MediaServerClient>());
    unawaited(_load());
  }

  /// What was liked goes into today's picks, so it's read before them.
  Future<void> _load() async {
    if (GetIt.instance.isRegistered<UserRepository>()) {
      await PersonalMarks.instance.open(
        GetIt.instance<UserRepository>().currentUser?.id,
      );
    }
    if (mounted) await _own.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.viewModel == null) _own.dispose();
    _scroll.dispose();
    _atTop.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _own.refreshIfNewDay();
  }

  void _onScroll() {
    _atTop.value = _scroll.position.pixels < 24;
    widget.isScrolledToTop?.value = _atTop.value;
  }

  void returnToTop() {
    if (!_scroll.hasClients) return;
    unawaited(
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  static bool _isLatest(HomeRow row) =>
      row.rowType == HomeRowType.latestMedia ||
      row.rowType == HomeRowType.recentlyReleased;

  static bool _isLibraries(HomeRow row) =>
      row.rowType == HomeRowType.libraryTiles ||
      row.rowType == HomeRowType.libraryTilesSmall;

  static bool _isResume(HomeRow row) =>
      row.rowType == HomeRowType.resume || row.rowType == HomeRowType.nextUp;

  /// The parts of Home the viewer wants, in their order, each as the widgets
  /// it comes to.
  List<Widget> _parts(List<HomeRow> rows) {
    final l10n = AppLocalizations.of(context);
    Widget serverRow(HomeRow row) => _Row(
      key: ValueKey(row.id),
      row: row,
      source: widget.source,
      prefs: widget.prefs,
    );
    final parts = <Widget>[];
    for (final section in HomeLayout.instance.visible) {
      switch (section) {
        case HomeSection.resume:
          parts.addAll(rows.where(_isResume).map(serverRow));
        case HomeSection.libraries:
          parts.addAll(rows.where(_isLibraries).map(serverRow));
        case HomeSection.libraryRows:
          parts.addAll(
            rows
                .where((row) => !_isResume(row) && !_isLibraries(row))
                .map(serverRow),
          );
        case HomeSection.added:
          final latest = rows.where(_isLatest).toList();
          final items = amberAddedItems(latest);
          if (items.isNotEmpty) {
            parts.add(
              _Shelf(
                key: const ValueKey(HomeSection.added),
                title: l10n.homeAdded,
                height: _Shelf.posterHeight,
                width: _Shelf.posterWidth,
                count: items.length,
                onSeeAll: () => _open(
                  AmberListScreen.posters(
                    title: l10n.homeAdded,
                    imageApi: _own.catalog.imageApi,
                    load: (start) => _own.catalog.ask(
                      sortBy: 'DateCreated,SortName',
                      start: start,
                      limit: 60,
                    ),
                  ),
                ),
                card: (context, index) => AmberPosterCard(
                  key: ValueKey(items[index].id),
                  item: items[index],
                  imageApi: widget.source.imageApiForServer(
                    items[index].serverId,
                  ),
                ),
              ),
            );
          } else if (latest.any((row) => row.isLoading)) {
            parts.add(const _ShelfSkeleton(key: ValueKey('added')));
          }
        default:
          final shelf = _own.shelf(section);
          if (shelf != null) {
            parts.add(_ownShelf(shelf, l10n));
          } else if (_own.isPending(section)) {
            parts.add(
              _ShelfSkeleton(
                key: ValueKey(section),
                wide: !const {
                  HomeSection.topMovies,
                  HomeSection.topSeries,
                }.contains(section),
              ),
            );
          }
      }
    }
    return parts;
  }

  void _open(Widget screen) => unawaited(
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen)),
  );

  void _openTile(BuildContext context, HomeTile tile) {
    if (tile.collection case final set?) return openAmberItem(context, set);
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AmberListScreen.posters(
            title: tile.name,
            imageApi: _own.catalog.imageApi,
            load: (start) => _own.titlesOf(tile, start: start),
          ),
        ),
      ),
    );
  }

  Widget _ownShelf(HomeShelf shelf, AppLocalizations l10n) {
    final api = _own.catalog.imageApi;
    final section = shelf.section;
    final today = shelf.today;
    final title = switch (section) {
      HomeSection.forYou => l10n.homeForYou,
      HomeSection.topMovies => l10n.homeTopMovies,
      HomeSection.topSeries => l10n.homeTopSeries,
      HomeSection.platforms => l10n.homePlatforms,
      HomeSection.collections => l10n.homeCollections,
      HomeSection.genres => l10n.genres,
      _ => today?.name ?? '',
    };
    final ranked =
        section == HomeSection.topMovies || section == HomeSection.topSeries;
    final daily = section == HomeSection.forYou || today != null;

    if (shelf.tiles.isNotEmpty) {
      return _Shelf(
        key: ValueKey(section),
        title: title,
        width: _Shelf.wideWidth,
        height: _Shelf.tileHeight,
        count: shelf.tiles.length,
        onSeeAll: () => _open(
          AmberListScreen.tiles(
            title: title,
            imageApi: api,
            onOpen: _openTile,
            load: section == HomeSection.collections
                ? (start) => _own.collections(start: start)
                : (start) async => start == 0 ? shelf.tiles : const [],
          ),
        ),
        card: (context, index) {
          final tile = shelf.tiles[index];
          return AmberTileCard(
            key: ValueKey(tile.name),
            name: tile.name,
            note: tile.count == null ? null : l10n.homeTitles(tile.count!),
            face: tile.face,
            imageApi: api,
            onTap: () => _openTile(context, tile),
          );
        },
      );
    }

    return _Shelf(
      key: ValueKey(section),
      title: title,
      note: daily ? l10n.homeEveryDay : null,
      width: ranked
          ? _Shelf.posterWidth
          : section == HomeSection.forYou
          ? _Shelf.widestWidth
          : _Shelf.wideWidth,
      height: ranked ? _Shelf.posterHeight : _Shelf.wideHeight,
      count: shelf.items.length,
      onSeeAll: today != null
          ? () => _openTile(context, today)
          : () => _open(
              AmberListScreen.posters(
                title: title,
                imageApi: api,
                numbered: ranked,
                load: (start) async => start == 0 ? shelf.items : const [],
              ),
            ),
      card: (context, index) {
        final item = shelf.items[index];
        if (ranked) {
          return AmberPosterCard(
            key: ValueKey(item.id),
            item: item,
            imageApi: api,
            rank: index + 1,
          );
        }
        final because = shelf.because[item.id];
        return AmberWideCard(
          key: ValueKey(item.id),
          item: item,
          imageApi: api,
          note: because == null ? null : l10n.homeLike(because),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) {
      final source = widget.source;
      final rows = [
        for (final row in source.rows)
          if (row.items.isNotEmpty || row.isLoading) row,
      ];
      final hero = amberHeroItems(rows);
      final parts = _parts(rows);
      // The server's rows held back until they're near are wanted at once:
      // the newest titles of every library go in one row close to the top.
      if (source.hasDeferredSections) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) source.loadSectionsNear(rows);
        });
      }
      return Stack(
        children: [
          RefreshIndicator(
            color: AppColorScheme.accent,
            backgroundColor: AppColorScheme.surface,
            edgeOffset: MediaQuery.paddingOf(context).top + _HomeHeader.height,
            onRefresh: () => Future.wait([
              source.refresh(newMediaBar: true),
              _own.load(refresh: true),
            ]),
            child: CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (hero.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _Hero(items: hero, source: source),
                  )
                else
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height:
                          MediaQuery.paddingOf(context).top +
                          _HomeHeader.height,
                    ),
                  ),
                if (rows.isEmpty && source.isLoading)
                  const SliverToBoxAdapter(child: _HomeSkeleton())
                else if (parts.isEmpty)
                  const SliverToBoxAdapter(child: _EmptyHome())
                else
                  SliverList.builder(
                    itemCount: parts.length,
                    itemBuilder: (_, index) => parts[index],
                  ),
                SliverToBoxAdapter(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 30),
                      child: TextButton.icon(
                        onPressed: () => unawaited(showHomeLayoutSheet(context)),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColorScheme.onBackground,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                        ),
                        icon: const Icon(Icons.tune_rounded, size: 20),
                        label: Text(AppLocalizations.of(context).homeCustomize),
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(height: bottomNavContentPadding(context, 32)),
                ),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _HomeHeader(atTop: _atTop, onHome: returnToTop),
          ),
        ],
      );
    },
  );
}

/// The pages at the top of Home.
class _Hero extends StatefulWidget {
  final List<AggregatedItem> items;
  final HomeRowSource source;

  const _Hero({required this.items, required this.source});

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> {
  final _pages = PageController();
  int _page = 0;

  @override
  void didUpdateWidget(_Hero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_page >= widget.items.length) _page = 0;
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width > size.height || size.width >= 600;
    final height = wide
        ? (size.height * 0.68).clamp(320.0, 640.0)
        : math.min(size.width * 1.4, size.height * 0.68);
    final on = AppColorScheme.onBackground;
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          PageView.builder(
            controller: _pages,
            itemCount: widget.items.length,
            onPageChanged: (page) => setState(() => _page = page),
            itemBuilder: (context, index) {
              final item = widget.items[index];
              return _HeroPage(
                item: item,
                wide: wide,
                source: widget.source,
              );
            },
          ),
          if (widget.items.length > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 4,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 6,
                children: [
                  for (var i = 0; i < widget.items.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      width: i == _page ? 20 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == _page
                            ? AppColorScheme.accent
                            : on.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _HeroPage extends StatelessWidget {
  final AggregatedItem item;
  final bool wide;
  final HomeRowSource source;

  const _HeroPage({
    required this.item,
    required this.wide,
    required this.source,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ArtworkChoices.instance,
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final api = source.imageApiForServer(item.serverId);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final base = AppColorScheme.background;
    final episode = item.type == 'Episode';
    final title = episode ? item.seriesName ?? item.name : item.name;
    final logo = amberLogoUrl(item, api, width: 800);
    final backdrop = amberBackdropUrl(item, api, width: 1920);
    // A poster has the name printed on it, which a logo over it would repeat,
    // so the plain backdrop goes under one.
    final poster = amberPosterUrl(item, api, width: 1080);
    final art = wide || logo != null
        ? backdrop ?? poster
        : poster ?? backdrop;
    final facts = [
      if (episode) ?item.seasonEpisodeLabel(l10n),
      ...item.genres.take(2),
      if (item.productionYear != null) '${item.productionYear}',
    ].join(' · ');
    final cross = wide ? CrossAxisAlignment.start : CrossAxisAlignment.center;

    return GestureDetector(
      onTap: () => openAmberItem(context, item),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (art != null)
            ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFFFFFFF),
                  Color(0xFFFFFFFF),
                  Color(0x99FFFFFF),
                  Color(0x00FFFFFF),
                ],
                stops: [0, 0.5, 0.74, 1],
              ).createShader(bounds),
              child: OfflineAwareImage(
                imageUrl: art,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                sourceAspectRatio: identical(art, backdrop) ? 16 / 9 : 2 / 3,
                priority: ImageFetchPriority.high,
                errorWidget: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          if (wide)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.centerStart,
                  end: AlignmentDirectional.centerEnd,
                  colors: [
                    base.withValues(alpha: 0.75),
                    base.withValues(alpha: 0),
                  ],
                  stops: const [0, 0.6],
                ),
              ),
            ),
          Align(
            alignment: wide
                ? AlignmentDirectional.bottomStart
                : Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.fromLTRB(wide ? 32 : 24, 0, wide ? 32 : 24, 26),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: cross,
                  children: [
                    if (logo != null)
                      SizedBox(
                        height: 84,
                        child: Align(
                          alignment: wide
                              ? AlignmentDirectional.bottomStart
                              : Alignment.bottomCenter,
                          child: LogoView(
                            imageUrl: logo,
                            maxWidth: 280,
                            maxHeight: 84,
                          ),
                        ),
                      )
                    else
                      BidiText(
                        title,
                        textAlign: wide ? TextAlign.start : TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.headlineMedium?.copyWith(
                          color: on,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                    if (facts.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        facts,
                        textAlign: wide ? TextAlign.start : TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyMedium?.copyWith(
                          color: on.withValues(alpha: 0.75),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 10,
                        children: [
                          _HeroPill(
                            label: amberProgress(item) == null
                                ? l10n.play
                                : l10n.continueWatchingAction,
                            icon: Icons.play_arrow_rounded,
                            filled: true,
                            onTap: () => unawaited(playOnDetails(context, item)),
                          ),
                          _HeroPill(
                            label: l10n.details,
                            icon: Icons.info_outline_rounded,
                            filled: false,
                            onTap: () => openAmberItem(context, item),
                          ),
                          _ListButton(item: item),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The two worded buttons under a title at the top of Home.
class _HeroPill extends StatelessWidget {
  final String label;
  final IconData icon;

  /// White, for the one that's pressed the most. The other is dark glass.
  final bool filled;
  final VoidCallback onTap;

  const _HeroPill({
    required this.label,
    required this.icon,
    required this.filled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final ink = filled ? AppColorScheme.background : on;
    return AmberPressable(
      child: Material(
        color: filled ? on : on.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 18, end: 22),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Icon(icon, color: ink, size: filled ? 26 : 22),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Puts a title on the viewer's list: a plus that turns into a tick.
class _ListButton extends StatelessWidget {
  final AggregatedItem item;

  const _ListButton({required this.item});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: userDataSync,
    builder: (context, _) {
      final saved = userDataSync.apply(item).isFavorite;
      final on = AppColorScheme.onBackground;
      return AmberPressable(
        child: Tooltip(
          message: AppLocalizations.of(context).favorite,
          child: Material(
            color: on.withValues(alpha: 0.12),
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => unawaited(
                toggleFavorite(context, userDataSync.apply(item)),
              ),
              child: SizedBox.square(
                dimension: 48,
                child: Center(
                  child: AmberMark(
                    kind: AmberMarkKind.list,
                    active: saved,
                    size: 26,
                    color: saved ? AppColorScheme.accent : on,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// What stays at the top of Home: the logo, which opens the list of
/// libraries, and the way to the viewer's own pages.
class _HomeHeader extends StatefulWidget {
  final ValueNotifier<bool> atTop;
  final VoidCallback onHome;

  const _HomeHeader({required this.atTop, required this.onHome});

  static const double height = 60;

  @override
  State<_HomeHeader> createState() => _HomeHeaderState();
}

class _HomeHeaderState extends State<_HomeHeader> {
  // Knows the libraries the viewer may see and their picture.
  late final _nav = BottomNavController();

  @override
  void dispose() {
    _nav.dispose();
    super.dispose();
  }

  Future<void> _pickLibrary(BuildContext logo) async {
    final box = logo.findRenderObject()! as RenderBox;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final corner = box.localToGlobal(
      box.size.bottomLeft(const Offset(0, 6)),
      ancestor: overlay,
    );
    final l10n = AppLocalizations.of(context);
    final on = AppColorScheme.onBackground;
    final style = Theme.of(
      context,
    ).textTheme.bodyLarge?.copyWith(color: on, fontWeight: FontWeight.w600);
    PopupMenuItem<int> entry(int value, IconData icon, String name) =>
        PopupMenuItem(
          value: value,
          child: Row(
            spacing: 14,
            children: [
              Icon(
                icon,
                size: 22,
                color: value < 0 ? AppColorScheme.accent : on,
              ),
              Flexible(
                child: Text(name, overflow: TextOverflow.ellipsis, style: style),
              ),
            ],
          ),
        );
    final libraries = _nav.navLibraries;
    final picked = await showMenu<int>(
      context: context,
      position: RelativeRect.fromRect(
        corner & box.size,
        Offset.zero & overlay.size,
      ),
      color: AppColorScheme.surface,
      elevation: 12,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      items: [
        entry(-1, Icons.home_rounded, l10n.home),
        for (final (index, library) in libraries.indexed)
          entry(index, _Row.libraryIcon(library.collectionType), library.name),
      ],
    );
    if (picked == null || !mounted) return;
    if (picked < 0) return widget.onHome();
    final library = libraries[picked];
    context.navigateTopLevel(
      libraryRoute(
        library.id,
        library.collectionType,
        library.name,
        serverId: library.serverId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final on = AppColorScheme.onBackground;
    final base = AppColorScheme.background;
    return ValueListenableBuilder(
      valueListenable: widget.atTop,
      builder: (context, atTop, child) => AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              base.withValues(alpha: atTop ? 0.55 : 0.97),
              base.withValues(alpha: atTop ? 0 : 0.92),
            ],
          ),
        ),
        child: child,
      ),
      child: ListenableBuilder(
        listenable: _nav,
        builder: (context, _) => SizedBox(
          height: MediaQuery.paddingOf(context).top + _HomeHeader.height,
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              12,
              MediaQuery.paddingOf(context).top,
              16,
              0,
            ),
            child: Row(
              spacing: 10,
              children: [
                Builder(
                  builder: (logo) => Tooltip(
                    message: l10n.homeSwitch,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => unawaited(_pickLibrary(logo)),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 4,
                          children: [
                            const AppBrand(height: 26),
                            Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 22,
                              color: on.withValues(alpha: 0.8),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                AmberIconButton(
                  icon: Icons.calendar_month_rounded,
                  tooltip: l10n.calendar,
                  size: 40,
                  overArt: true,
                  onPressed: () => unawaited(context.push(Destinations.calendar)),
                ),
                AmberIconButton(
                  icon: Icons.bookmark_rounded,
                  tooltip: l10n.homeMyList,
                  size: 40,
                  overArt: true,
                  onPressed: () =>
                      unawaited(context.push(Destinations.allFavorites)),
                ),
                Semantics(
                  button: true,
                  label: l10n.navYou,
                  excludeSemantics: true,
                  child: InkResponse(
                    radius: 26,
                    onTap: () => unawaited(context.push(Destinations.me)),
                    child: BottomNavAvatar(
                      imageUrl: _nav.userImageUrl,
                      name: _nav.userName,
                      size: 40,
                      ring: AppColorScheme.accent.withValues(alpha: 0.7),
                      fallbackColor: AppColorScheme.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A title over a line of cards that runs off the side.
class _Shelf extends StatelessWidget {
  final String title;

  /// Said quietly beside the title.
  final String? note;
  final double Function(BuildContext) width;
  final double Function(BuildContext, double width) height;
  final int count;
  final VoidCallback onSeeAll;
  final Widget Function(BuildContext context, int index) card;

  const _Shelf({
    super.key,
    required this.title,
    this.note,
    required this.width,
    required this.height,
    required this.count,
    required this.onSeeAll,
    required this.card,
  });

  /// About three posters and a bit across a phone.
  static double posterWidth(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return width >= 600 ? 150 : (width - _Row._side - _Row._gap * 2) / 3.2;
  }

  /// One card and most of another.
  static double wideWidth(BuildContext context) =>
      math.min(MediaQuery.sizeOf(context).width * 0.57, 280);

  static double widestWidth(BuildContext context) =>
      math.min(MediaQuery.sizeOf(context).width * 0.76, 340);

  static double posterHeight(BuildContext context, double width) =>
      width * 1.5 + _caption(context, AmberPosterCard.captionHeight);

  static double wideHeight(BuildContext context, double width) =>
      width * 9 / 16 + _caption(context, AmberWideCard.captionHeight);

  static double tileHeight(BuildContext context, double width) =>
      width * 9 / 16;

  static double _caption(BuildContext context, double height) =>
      MediaQuery.textScalerOf(context).scale(height) + 4;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final width = this.width(context);
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: _Row._side),
            child: InkWell(
              onTap: onSeeAll,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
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
                    if (note case final note?) ...[
                      const SizedBox(width: 9),
                      Text(
                        note,
                        style: text.bodySmall?.copyWith(
                          color: on.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                    const SizedBox(width: 4),
                    // Turns with the reading direction by itself.
                    Icon(
                      Icons.chevron_right_rounded,
                      color: on.withValues(alpha: 0.5),
                      semanticLabel: AppLocalizations.of(context).seeAll,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: height(context, width),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: _Row._side),
              itemCount: count,
              separatorBuilder: (_, _) => const SizedBox(width: _Row._gap),
              itemBuilder: (context, index) =>
                  SizedBox(width: width, child: card(context, index)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Holds the place of a row that's still on its way.
class _ShelfSkeleton extends StatelessWidget {
  final bool wide;

  const _ShelfSkeleton({super.key, this.wide = false});

  @override
  Widget build(BuildContext context) {
    final width = wide
        ? _Shelf.wideWidth(context)
        : _Shelf.posterWidth(context);
    return SkeletonShimmer(
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: _Row._side, top: 34),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SkeletonBox(width: 130, height: 18),
            const SizedBox(height: 18),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              child: Row(
                spacing: _Row._gap,
                children: [
                  for (var i = 0; i < 5; i++)
                    SkeletonBox(
                      width: width,
                      height: width * (wide ? 9 / 16 : 1.5),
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
}

/// One of Home's rows.
class _Row extends StatelessWidget {
  final HomeRow row;
  final HomeRowSource source;
  final UserPreferences prefs;

  const _Row({
    super.key,
    required this.row,
    required this.source,
    required this.prefs,
  });

  static const double _side = 20;
  static const double _gap = 12;

  bool get _resume =>
      row.rowType == HomeRowType.resume || row.rowType == HomeRowType.nextUp;

  bool get _libraries =>
      row.rowType == HomeRowType.libraryTiles ||
      row.rowType == HomeRowType.libraryTilesSmall;

  static IconData libraryIcon(String? type) => switch (type) {
    'movies' => Icons.movie_outlined,
    'tvshows' => Icons.live_tv_rounded,
    'music' => Icons.music_note_rounded,
    'photos' => Icons.photo_outlined,
    'homevideos' => Icons.videocam_outlined,
    'playlists' => Icons.playlist_play_rounded,
    'boxsets' => Icons.collections_bookmark_outlined,
    _ => Icons.folder_outlined,
  };

  void _onScroll(ScrollMetrics metrics) {
    if (row.items.length >= row.totalCount) return;
    if (metrics.extentAfter > metrics.viewportDimension) return;
    final index = source.rows.indexWhere((r) => r.id == row.id);
    if (index >= 0) unawaited(source.loadMoreForRow(index));
  }

  Future<void> _seeAll(BuildContext context) async {
    final route = await HomeScreen.seeAllRoute(row);
    if (route != null && context.mounted) unawaited(context.push(route));
  }

  @override
  Widget build(BuildContext context) {
    if (row.items.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final width = MediaQuery.sizeOf(context).width;

    if (_libraries) return _libraryPills(context);

    // About three posters and a bit across a phone, and one card and a bit
    // where there's something to carry on with.
    final tablet = width >= 600;
    final posterWidth = tablet ? 150.0 : ((width - _side - _gap * 2) / 3.2);
    final wideWidth = tablet ? 300.0 : width * 0.72;
    final cardWidth = _resume ? wideWidth : posterWidth;
    final scaler = MediaQuery.textScalerOf(context);
    final art = _resume
        ? cardWidth * 9 / 16
        : cardWidth * (row.isAudio ? 1 : 1.5);
    final caption = scaler.scale(AmberPosterCard.captionHeight) + 4;
    final seeAll = HomeScreen.showsSeeAll(row, prefs);

    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: _side),
            child: InkWell(
              onTap: seeAll ? () => unawaited(_seeAll(context)) : null,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Flexible(
                      child: BidiText(
                        localizeHomeRowTitle(
                          row: row,
                          l10n: l10n,
                          mergeContinueWatchingAndNextUp:
                              prefs.effectiveMergeContinueWatchingNextUp,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleLarge?.copyWith(
                          color: on,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (seeAll) ...[
                      const SizedBox(width: 4),
                      // Turns with the reading direction by itself.
                      Icon(
                        Icons.chevron_right_rounded,
                        color: on.withValues(alpha: 0.5),
                        semanticLabel: l10n.seeAll,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: art + caption,
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: (notification) {
                _onScroll(notification.metrics);
                return true;
              },
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: _side),
                itemCount: row.items.length,
                separatorBuilder: (_, _) => const SizedBox(width: _gap),
                itemBuilder: (context, index) {
                  final item = row.items[index];
                  final api = source.imageApiForServer(item.serverId);
                  return SizedBox(
                    key: ValueKey('${item.serverId}:${item.id}'),
                    width: cardWidth,
                    child: _resume
                        ? AmberResumeCard(
                            item: item,
                            imageApi: api,
                            onTap: _playsOnSelect
                                ? () => unawaited(playOnDetails(context, item))
                                : null,
                            onChanged: () => unawaited(source.refresh()),
                          )
                        : AmberPosterCard(
                            item: item,
                            imageApi: api,
                            square: row.isAudio,
                          ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool get _playsOnSelect =>
      prefs.get(UserPreferences.continueWatchingDefaultAction) ==
      ContinueWatchingDefaultAction.play;

  Widget _libraryPills(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: SizedBox(
      height: AmberChip.height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: _side - AmberChip.sidePadding,
        ),
        itemCount: row.items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final library = row.items[index];
          final type = library.rawData['CollectionType'] as String?;
          return AmberChip(
            label: library.name,
            icon: libraryIcon(type),
            iconColor: AppColorScheme.accent,
            prominent: true,
            selected: false,
            onTap: () => unawaited(
              context.push(
                libraryRoute(
                  library.id,
                  type,
                  library.name,
                  serverId: library.serverId,
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) => SkeletonShimmer(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(
            width: double.infinity,
            height: MediaQuery.sizeOf(context).height * 0.42,
            borderRadius: BorderRadius.circular(18),
          ),
          const SizedBox(height: 28),
          for (var row = 0; row < 2; row++) ...[
            const SkeletonBox(width: 140, height: 18),
            const SizedBox(height: 14),
            Row(
              spacing: 12,
              children: [
                for (var i = 0; i < 3; i++)
                  Expanded(
                    child: AspectRatio(
                      aspectRatio: 2 / 3,
                      child: SkeletonBox(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 28),
          ],
        ],
      ),
    ),
  );
}

class _EmptyHome extends StatelessWidget {
  const _EmptyHome();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(32, 120, 32, 0),
    child: Column(
      children: [
        Icon(
          Icons.video_library_outlined,
          size: 48,
          color: AppColorScheme.onBackground.withValues(alpha: 0.4),
        ),
        const SizedBox(height: 14),
        Text(
          AppLocalizations.of(context).noItemsFound,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: AppColorScheme.onBackground.withValues(alpha: 0.7),
          ),
        ),
      ],
    ),
  );
}
