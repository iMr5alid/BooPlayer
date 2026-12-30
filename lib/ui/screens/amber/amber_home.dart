import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../data/models/aggregated_item.dart';
import '../../../data/models/home_row.dart';
import '../../../l10n/app_localizations.dart';
import '../../../preference/preference_constants.dart';
import '../../../preference/user_preferences.dart';
import '../../../util/game_library.dart';
import '../../util/home_row_title_localizer.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_surface.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/bottom_nav/bottom_navbar.dart';
import '../../widgets/focus/context_action.dart';
import '../../widgets/logo_view.dart';
import '../../widgets/offline_aware_image.dart';
import '../../widgets/skeleton/skeleton_shimmer.dart';
import '../home/home_row_source.dart';
import '../home/home_screen.dart';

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

/// This app's own Home for phones and tablets: a few new titles to turn
/// through at the top, each melting into the page, and the viewer's rows
/// under them.
class AmberHome extends StatefulWidget {
  final HomeRowSource source;
  final UserPreferences prefs;
  final ValueNotifier<bool>? isScrolledToTop;

  const AmberHome({
    super.key,
    required this.source,
    required this.prefs,
    this.isScrolledToTop,
  });

  @override
  State<AmberHome> createState() => AmberHomeState();
}

class AmberHomeState extends State<AmberHome> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() =>
      widget.isScrolledToTop?.value = _scroll.position.pixels < 24;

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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.source,
      builder: (context, _) {
        final source = widget.source;
        final rows = [
          for (final row in source.rows)
            if (row.items.isNotEmpty || row.isLoading) row,
        ];
        final hero = amberHeroItems(rows);
        // The rows held back until they're near load as they're built.
        return RefreshIndicator(
          color: AppColorScheme.accent,
          backgroundColor: AppColorScheme.surface,
          edgeOffset: MediaQuery.paddingOf(context).top,
          onRefresh: () => source.refresh(newMediaBar: true),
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
                    height: MediaQuery.paddingOf(context).top + 20,
                  ),
                ),
              if (rows.isEmpty)
                SliverToBoxAdapter(
                  child: source.isLoading
                      ? const _HomeSkeleton()
                      : const _EmptyHome(),
                ),
              SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final row = rows[index];
                  if (source.hasDeferredSections) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) {
                        source.loadSectionsNear(
                          rows.skip(index).take(3),
                        );
                      }
                    });
                  }
                  return _Row(
                    key: ValueKey(row.id),
                    row: row,
                    source: source,
                    prefs: widget.prefs,
                  );
                },
              ),
              SliverToBoxAdapter(
                child: SizedBox(height: bottomNavContentPadding(context, 32)),
              ),
            ],
          ),
        );
      },
    );
  }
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
  Widget build(BuildContext context) {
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
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 10,
                      children: [
                        _PlayPill(
                          label: amberProgress(item) == null
                              ? l10n.play
                              : l10n.continueWatchingAction,
                          onTap: () => unawaited(playOnDetails(context, item)),
                        ),
                        AmberIconButton(
                          icon: Icons.info_outline_rounded,
                          tooltip: l10n.details,
                          size: 48,
                          onPressed: () => openAmberItem(context, item),
                        ),
                      ],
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

/// The white Play pill, as on a details page.
class _PlayPill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PlayPill({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final ink = AppColorScheme.background;
    return Material(
      color: AppColorScheme.onBackground,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 26),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                Icon(Icons.play_arrow_rounded, color: ink, size: 26),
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

  static IconData _libraryIcon(String? type) => switch (type) {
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
    padding: const EdgeInsets.only(top: 22),
    child: SizedBox(
      height: AmberChip.height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: _side),
        itemCount: row.items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final library = row.items[index];
          final type = library.rawData['CollectionType'] as String?;
          return AmberChip(
            label: library.name,
            icon: _libraryIcon(type),
            iconColor: AppColorScheme.accent,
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
