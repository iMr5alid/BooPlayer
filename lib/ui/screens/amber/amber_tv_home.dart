import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi, MediaServerClient;

import '../../../auth/repositories/user_repository.dart';
import '../../../booplayer/artwork_choices.dart';
import '../../../booplayer/boo_icons.dart';
import '../../../booplayer/home_layout.dart';
import '../../../booplayer/personal_marks.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../data/models/home_row.dart';
import '../../../data/services/user_data_sync.dart';
import '../../../data/viewmodels/amber_home_view_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../../preference/preference_constants.dart';
import '../../../preference/user_preferences.dart';
import '../../../util/focus/dpad_keys.dart';
import '../../../util/focus/key_event_utils.dart';
import '../../../util/game_library.dart';
import '../../../util/media_source_summary.dart';
import '../../../util/tv_ui_scale.dart';
import '../../util/home_row_title_localizer.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_marks.dart';
import '../../widgets/amber/amber_quality.dart';
import '../../widgets/amber/tv_rows.dart';
import '../../widgets/app_brand.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/focus/context_action.dart';
import '../../widgets/focus/context_menu_sheet.dart';
import '../../widgets/logo_view.dart';
import '../../widgets/navigation_layout.dart';
import '../../widgets/offline_aware_image.dart';
import '../detail/item_detail_screen.dart'
    show resolutionFromStreams, selectedMediaSourceForItem;
import '../home/home_row_source.dart';
import '../home/home_screen.dart';
import 'amber_home.dart';
import 'amber_list_screen.dart';

/// This app's own Home for a TV: a title people are watching over the whole
/// screen, and the viewer's rows coming up from under it.
class AmberTvHome extends StatefulWidget {
  final HomeRowSource source;
  final UserPreferences prefs;

  /// For tests. Made here from the active server without one.
  final AmberHomeViewModel? viewModel;

  const AmberTvHome({
    super.key,
    required this.source,
    required this.prefs,
    this.viewModel,
  });

  @override
  State<AmberTvHome> createState() => AmberTvHomeState();
}

class AmberTvHomeState extends State<AmberTvHome> with WidgetsBindingObserver {
  final _page = GlobalKey<TvRowsPageState>();
  final _heroFocus = FocusNode(debugLabel: 'AmberTvHero');
  final _shown = ValueNotifier(0);
  late final AmberHomeViewModel _own;
  late final Listenable _changes = Listenable.merge([
    widget.source,
    _own,
    HomeLayout.instance,
  ]);

  @override
  void initState() {
    super.initState();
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
    _heroFocus.dispose();
    _shown.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _own.refreshIfNewDay();
  }

  void returnToTop() => _page.currentState?.returnToTop();

  // --- The rows ----------------------------------------------------------

  List<TvRow> _rows(List<HomeRow> rows) {
    final latest = rows.where(homeRowIsLatest).toList();
    return [
      for (final section in HomeLayout.instance.visible)
        ...switch (section) {
          HomeSection.resume => rows.where(homeRowIsResume).map(_resumeRow),
          HomeSection.libraries =>
            rows.where(homeRowIsLibraries).map(_librariesRow),
          HomeSection.libraryRows =>
            rows
                .where(
                  (row) => !homeRowIsResume(row) && !homeRowIsLibraries(row),
                )
                .map(_serverRow),
          HomeSection.added => [?_addedRow(latest)],
          _ => switch (_own.shelf(section)) {
            final shelf? => [_ownRow(shelf)],
            null => const <TvRow>[],
          },
        },
    ];
  }

  String _titleOf(HomeRow row) => localizeHomeRowTitle(
    row: row,
    l10n: AppLocalizations.of(context),
    mergeContinueWatchingAndNextUp:
        widget.prefs.effectiveMergeContinueWatchingNextUp,
  );

  ImageApi _apiOf(AggregatedItem item) =>
      widget.source.imageApiForServer(item.serverId);

  String? _artOf(Object item) => item is AggregatedItem
      ? amberBackdropUrl(item, _apiOf(item)) ??
            amberPosterUrl(item, _apiOf(item))
      : null;

  void _openItem(Object item) => openAmberItem(context, item as AggregatedItem);

  void _hold(Object item, {bool resume = false}) => unawaited(
    showContextMenu(
      context,
      item as AggregatedItem,
      onChanged: () => unawaited(widget.source.refresh()),
      isContinueWatchingOrNextUp: resume,
    ),
  );

  VoidCallback? _allOf(HomeRow row) =>
      !HomeScreen.showsSeeAll(row, widget.prefs)
      ? null
      : () async {
          final route = await HomeScreen.seeAllRoute(row);
          if (route != null && mounted) unawaited(context.push(route));
        };

  /// Asks the server for more of [row] as the remote nears its end.
  ValueChanged<int> _readsOn(HomeRow row) => (index) {
    if (row.items.length >= row.totalCount || index < row.items.length - 8) {
      return;
    }
    final at = widget.source.rows.indexWhere((other) => other.id == row.id);
    if (at >= 0) unawaited(widget.source.loadMoreForRow(at));
  };

  TvRow _resumeRow(HomeRow row) {
    final plays =
        widget.prefs.get(UserPreferences.continueWatchingDefaultAction) ==
        ContinueWatchingDefaultAction.play;
    return TvRow(
      id: row.id,
      title: _titleOf(row),
      cardWidth: TvRow.wideWidth,
      cardHeight: TvRow.wideWidth * 9 / 16,
      artHeight: TvRow.wideWidth * 9 / 16,
      entries: row.items,
      onAll: _allOf(row),
      art: _artOf,
      onReached: _readsOn(row),
      onOpen: (item) => plays
          ? unawaited(playOnDetails(context, item as AggregatedItem))
          : _openItem(item),
      onHold: (item) => _hold(item, resume: true),
      card: (_, item, _) => AmberTvResumeCard(
        item: item as AggregatedItem,
        imageApi: _apiOf(item),
      ),
    );
  }

  TvRow _posters({
    required Object id,
    required String title,
    required List<AggregatedItem> items,
    VoidCallback? onAll,
    ValueChanged<int>? onReached,
    bool ranked = false,
    bool square = false,
  }) => TvRow.posters(
    context,
    id: id,
    title: title,
    items: items,
    apiOf: _apiOf,
    onAll: onAll,
    onReached: onReached,
    onChanged: () => unawaited(widget.source.refresh()),
    ranked: ranked,
    square: square,
  );

  TvRow _serverRow(HomeRow row) => _posters(
    id: row.id,
    title: _titleOf(row),
    items: row.items,
    onAll: _allOf(row),
    onReached: _readsOn(row),
    square: row.isAudio,
  );

  TvRow? _addedRow(List<HomeRow> latest) {
    final items = amberAddedItems(latest);
    if (items.isEmpty) return null;
    final title = AppLocalizations.of(context).homeAdded;
    return _posters(
      id: HomeSection.added,
      title: title,
      items: items,
      onAll: () => _open(
        AmberListScreen.posters(
          title: title,
          imageApi: _own.catalog.imageApi,
          load: (start) => _own.catalog.ask(
            sortBy: 'DateCreated,SortName',
            start: start,
            limit: 60,
          ),
        ),
      ),
    );
  }

  TvRow _librariesRow(HomeRow row) {
    final api = _own.catalog.imageApi;
    final height = TvRow.wideWidth * 9 / 16;
    return TvRow(
      id: row.id,
      title: _titleOf(row),
      cardWidth: TvRow.wideWidth,
      cardHeight: height,
      artHeight: height,
      entries: row.items,
      onOpen: (item) {
        final library = item as AggregatedItem;
        unawaited(
          context.push(
            libraryRoute(
              library.id,
              library.rawData['CollectionType'] as String?,
              library.name,
              serverId: library.serverId,
            ),
          ),
        );
      },
      card: (_, item, _) => AmberTileCard(
        name: (item as AggregatedItem).name,
        note: null,
        face: item,
        imageApi: api,
        onTap: () {},
      ),
    );
  }

  void _open(Widget screen) => unawaited(
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen)),
  );

  void _openTile(HomeTile tile) => _open(
    AmberListScreen.posters(
      title: tile.name,
      imageApi: _own.catalog.imageApi,
      load: _own.readerOf(tile),
    ),
  );

  TvRow _ownRow(HomeShelf shelf) {
    final l10n = AppLocalizations.of(context);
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
    final wide = TvRow.wideWidth;
    if (shelf.tiles.isNotEmpty) {
      return TvRow(
        id: section,
        title: title,
        cardWidth: wide,
        cardHeight: wide * 9 / 16,
        artHeight: wide * 9 / 16,
        entries: shelf.tiles,
        art: (tile) => switch ((tile as HomeTile).face) {
          final face? => amberBackdropUrl(face, api),
          null => null,
        },
        onOpen: (tile) => _openTile(tile as HomeTile),
        onAll: () => _open(
          AmberListScreen.tiles(
            title: title,
            imageApi: api,
            onOpen: (_, tile) => _openTile(tile),
            load: (start) async => start == 0 ? shelf.tiles : const [],
          ),
        ),
        card: (_, tile, _) => AmberTileCard(
          name: (tile as HomeTile).name,
          note: tile.count == null ? null : l10n.homeTitles(tile.count!),
          face: tile.face,
          imageApi: api,
          onTap: () {},
        ),
      );
    }
    final ranked =
        section == HomeSection.topMovies || section == HomeSection.topSeries;
    void all() => today != null
        ? _openTile(today)
        : _open(
            AmberListScreen.posters(
              title: title,
              imageApi: api,
              numbered: ranked,
              load: (start) async => start == 0 ? shelf.items : const [],
            ),
          );
    if (ranked) {
      return _posters(
        id: section,
        title: title,
        items: shelf.items,
        onAll: all,
        ranked: true,
      );
    }
    return TvRow(
      id: section,
      title: title,
      note: section == HomeSection.forYou || today != null
          ? l10n.homeEveryDay
          : null,
      cardWidth: wide,
      cardHeight: wide * 9 / 16 + TvRow.captionOf(context),
      artHeight: wide * 9 / 16,
      entries: shelf.items,
      onAll: all,
      art: _artOf,
      onOpen: _openItem,
      onHold: _hold,
      card: (_, item, _) {
        final because = shelf.because[(item as AggregatedItem).id];
        return AmberWideCard(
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
      final server = [
        for (final row in source.rows)
          if (row.items.isNotEmpty) row,
      ];
      // The server's rows held back until they're near are wanted at once:
      // the newest titles of every library go in one row close to the top.
      if (source.hasDeferredSections) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) source.loadSectionsNear(server);
        });
      }
      final rows = _rows(server);
      // Until it's known what people are watching its place is held, and the
      // remote with it, or both would jump a moment later.
      final waiting = _own.hero == null;
      final hero = _own.hero ?? const <AggregatedItem>[];
      final l10n = AppLocalizations.of(context);
      return TvRowsPage(
        key: _page,
        rows: rows,
        loading: source.isLoading,
        backOpensMenu: true,
        title: hero.isEmpty && !waiting ? l10n.home : null,
        headFocus: _heroFocus,
        headHeight: MediaQuery.sizeOf(context).height - tvPx(316),
        head: waiting
            ? _HeroWaiting(
                focusNode: _heroFocus,
                onDown: () => _page.currentState?.goToRows(),
              )
            : hero.isEmpty
            ? null
            : _TvHero(
                items: hero,
                shown: _shown,
                focusNode: _heroFocus,
                imageApiOf: _apiOf,
                onDown: () => _page.currentState?.goToRows(),
              ),
        headArt: hero.isEmpty
            ? null
            : ValueListenableBuilder(
                valueListenable: _shown,
                builder: (context, shown, _) {
                  final item = hero[shown % hero.length];
                  return _HeroArt(item: item, imageApi: _apiOf(item));
                },
              ),
        empty: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 14,
          children: [
            Icon(
              Icons.video_library_outlined,
              size: 40,
              color: AppColorScheme.onBackground.withValues(alpha: 0.5),
            ),
            Text(
              l10n.noItemsFound,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      );
    },
  );
}

/// Holds the place of the titles at the top while they're looked up.
class _HeroWaiting extends StatelessWidget {
  final FocusNode focusNode;
  final VoidCallback onDown;

  const _HeroWaiting({required this.focusNode, required this.onDown});

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: focusNode,
    onKeyEvent: dpadKeyHandler(
      onDown: onDown,
      onLeft: NavigationLayout.focusNavbar,
      onUp: () {},
    ),
    child: Stack(
      children: [
        Positioned(
          top: tvPx(50),
          right: tvSide,
          child: AppBrand(height: tvPx(58)),
        ),
      ],
    ),
  );
}

/// The picture behind the title at the top, sharp on the side away from the
/// words and dark under them and under the rows.
class _HeroArt extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;

  const _HeroArt({required this.item, required this.imageApi});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ArtworkChoices.instance,
    builder: (context, _) {
      final url = amberBackdropUrl(item, imageApi, width: 1920);
      final base = AppColorScheme.background;
      return Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: base),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 500),
            child: SizedBox.expand(
              key: ValueKey(url),
              child: url == null
                  ? null
                  : OfflineAwareImage(
                      imageUrl: url,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      sourceAspectRatio: 16 / 9,
                      priority: ImageFetchPriority.high,
                      errorWidget: (_, _, _) => const SizedBox.shrink(),
                    ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [
                  base.withValues(alpha: 0.84),
                  base.withValues(alpha: 0.4),
                  base.withValues(alpha: 0),
                ],
                stops: const [0, 0.42, 0.72],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  base,
                  base.withValues(alpha: 0.78),
                  base.withValues(alpha: 0),
                ],
                stops: const [0.1, 0.34, 0.66],
              ),
            ),
          ),
          // The icons stand bare on the picture.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  base.withValues(alpha: 0.6),
                  base.withValues(alpha: 0),
                ],
                stops: const [0, 0.14],
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// The words and the buttons of the titles at the top of Home. It keeps the
/// remote itself: left and right go along the buttons, and on past them to
/// the menu on one side and the next title on the other.
class _TvHero extends StatefulWidget {
  final List<AggregatedItem> items;
  final ValueNotifier<int> shown;
  final FocusNode focusNode;
  final ImageApi Function(AggregatedItem item) imageApiOf;
  final VoidCallback onDown;

  const _TvHero({
    required this.items,
    required this.shown,
    required this.focusNode,
    required this.imageApiOf,
    required this.onDown,
  });

  @override
  State<_TvHero> createState() => _TvHeroState();
}

class _TvHeroState extends State<_TvHero> {
  static const _stay = Duration(seconds: 9);
  static const _buttons = 3;

  int _button = 0;
  Timer? _turn;

  /// What each title's file is, by its id, once the server has said.
  final Map<String, List<String>> _quality = {};
  final Set<String> _asked = {};

  AggregatedItem get _item =>
      widget.items[widget.shown.value % widget.items.length];

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocus);
    widget.shown.addListener(_onShown);
    _wait();
    unawaited(_askQuality());
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocus);
    widget.shown.removeListener(_onShown);
    _turn?.cancel();
    super.dispose();
  }

  void _onFocus() {
    setState(() {});
    _wait();
  }

  void _onShown() {
    setState(() {});
    _wait();
    unawaited(_askQuality());
  }

  /// The titles turn by themselves only while the remote rests on them.
  void _wait() {
    _turn?.cancel();
    _turn = null;
    if (!widget.focusNode.hasFocus || widget.items.length < 2) return;
    _turn = Timer(_stay, _next);
  }

  void _next() =>
      widget.shown.value = (widget.shown.value + 1) % widget.items.length;

  Future<void> _askQuality() async {
    final item = _item;
    if (item.type != 'Movie' || !_asked.add(item.id)) return;
    if (!GetIt.instance.isRegistered<MediaServerClient>()) return;
    try {
      final raw = await GetIt.instance<MediaServerClient>().itemsApi.getItem(
        item.id,
      );
      final full = AggregatedItem(
        id: item.id,
        serverId: item.serverId,
        rawData: raw,
      );
      final source = selectedMediaSourceForItem(full, null);
      if (source == null || !mounted) return;
      final streams = mediaSourceStreams(source);
      final audio = streams.where((s) => s['Type'] == 'Audio');
      setState(
        () => _quality[item.id] = amberQualityOf(
          resolution: resolutionFromStreams(streams),
          video: streams.where((s) => s['Type'] == 'Video').firstOrNull,
          audio:
              audio
                  .where((s) => s['Index'] == source['DefaultAudioStreamIndex'])
                  .firstOrNull ??
              audio.firstOrNull,
        ),
      );
    } catch (error) {
      debugPrint('[Home] The quality of a title did not load: $error');
    }
  }

  void _press(int button) {
    final item = _item;
    switch (button) {
      case 0:
        unawaited(playOnDetails(context, item));
      case 1:
        openAmberItem(context, item);
      default:
        unawaited(toggleFavorite(context, userDataSync.apply(item)));
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (handlePlayKey(context, _item, event)) return KeyEventResult.handled;
    final pressed = handleOneShotSelect(event, () => _press(_button));
    if (pressed != KeyEventResult.ignored) return pressed;
    if (!event.isActionable) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key.isDownKey) {
      widget.onDown();
      return KeyEventResult.handled;
    }
    if (key.isUpKey) return KeyEventResult.handled;
    if (!key.isLeftKey && !key.isRightKey) return KeyEventResult.ignored;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final to = _button + (key.isRightKey != rtl ? 1 : -1);
    if (to >= 0 && to < _buttons) {
      setState(() => _button = to);
      _wait();
    } else if (key.isLeftKey) {
      NavigationLayout.focusNavbar();
    } else if (event is KeyDownEvent) {
      _next();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final on = AppColorScheme.onBackground;
    final focused = widget.focusNode.hasFocus;
    return Focus(
      focusNode: widget.focusNode,
      onKeyEvent: _onKey,
      child: Stack(
        children: [
          Positioned(
            top: tvPx(50),
            right: tvSide,
            child: AppBrand(height: tvPx(58)),
          ),
          Positioned.fill(
            top: tvPx(120),
            bottom: tvPx(24),
            child: Align(
              alignment: AlignmentDirectional.bottomStart,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: tvSide),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: tvPx(900)),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 350),
                          layoutBuilder: (now, before) => Stack(
                            alignment: AlignmentDirectional.bottomStart,
                            children: [...before, ?now],
                          ),
                          child: KeyedSubtree(
                            key: ValueKey(_item.id),
                            child: ListenableBuilder(
                              listenable: ArtworkChoices.instance,
                              builder: (context, _) => _words(context, _item),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: tvPx(30)),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: tvPx(18),
                        children: [
                          _HeroButton(
                            label: amberProgress(_item) == null
                                ? l10n.play
                                : l10n.continueWatchingAction,
                            icon: (ink) =>
                                BooIcon(BooIcons.play, size: 19, color: ink),
                            lit: focused && _button == 0,
                            onTap: () => _press(0),
                          ),
                          _HeroButton(
                            label: l10n.details,
                            icon: (ink) =>
                                BooIcon(BooIcons.info, size: 20, color: ink),
                            lit: focused && _button == 1,
                            onTap: () => _press(1),
                          ),
                          ListenableBuilder(
                            listenable: userDataSync,
                            builder: (context, _) {
                              final saved = userDataSync
                                  .apply(_item)
                                  .isFavorite;
                              final lit = focused && _button == 2;
                              return _HeroButton(
                                semanticLabel: l10n.favorite,
                                icon: (ink) => AmberMark(
                                  kind: AmberMarkKind.list,
                                  active: saved,
                                  size: 22,
                                  color: saved && !lit
                                      ? AppColorScheme.accent
                                      : ink,
                                ),
                                lit: lit,
                                onTap: () => _press(2),
                              );
                            },
                          ),
                        ],
                      ),
                      SizedBox(height: tvPx(24)),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          for (var i = 0; i < widget.items.length; i++)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              width:
                                  i == widget.shown.value % widget.items.length
                                  ? 22
                                  : 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color:
                                    i ==
                                        widget.shown.value % widget.items.length
                                    ? AppColorScheme.accent
                                    : on.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _words(BuildContext context, AggregatedItem item) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final logo = amberLogoUrl(item, widget.imageApiOf(item), width: 800);
    final runtime = item.type == 'Series' ? null : item.runtime;
    final facts = [
      if (item.productionYear != null) '${item.productionYear}',
      ...item.genres.take(2),
      if (runtime != null && runtime > Duration.zero)
        amberRuntime(l10n, runtime),
      if (item.type == 'Series') l10n.homeKindSeries,
    ].join(' · ');
    final marks = _quality[item.id] ?? const [];
    final rating = item.communityRating;
    final overview = item.overview?.trim() ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (logo != null)
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: tvPx(190)),
              child: LogoView(
                imageUrl: logo,
                maxWidth: tvPx(640),
                maxHeight: tvPx(190),
              ),
            ),
          )
        else
          Flexible(
            child: BidiText(
              item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.displaySmall?.copyWith(
                color: on,
                fontSize: 50,
                height: 1.3,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        SizedBox(height: tvPx(18)),
        if (facts.isNotEmpty)
          Text(
            facts,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.titleMedium?.copyWith(
              color: on.withValues(alpha: 0.85),
              fontWeight: FontWeight.w500,
            ),
          ),
        if (marks.isNotEmpty || rating != null) ...[
          SizedBox(height: tvPx(16)),
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              if (marks.isNotEmpty) AmberQuality(marks: marks, centered: false),
              if (rating != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    BooIcon(
                      BooIcons.star,
                      size: 15,
                      color: AppColorScheme.accent,
                    ),
                    Text(
                      rating.toStringAsFixed(1),
                      style: text.titleSmall?.copyWith(
                        color: on,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
        if (overview.isNotEmpty) ...[
          SizedBox(height: tvPx(18)),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: tvPx(780)),
            child: BidiText(
              overview,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.bodyLarge?.copyWith(
                color: on.withValues(alpha: 0.85),
                height: 1.55,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A button under the title. The one the remote is on is gold.
class _HeroButton extends StatelessWidget {
  final String? label;
  final String? semanticLabel;
  final Widget Function(Color ink) icon;
  final bool lit;
  final VoidCallback onTap;

  const _HeroButton({
    this.label,
    this.semanticLabel,
    required this.icon,
    required this.lit,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final ink = lit ? AppColorScheme.onAccent : on;
    final height = tvPx(78);
    final label = this.label;
    return Semantics(
      button: true,
      focused: lit,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedScale(
          scale: lit ? 1.04 : 1,
          duration: const Duration(milliseconds: 160),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: height,
            constraints: BoxConstraints(minWidth: height),
            padding: EdgeInsets.symmetric(
              horizontal: label == null ? 0 : tvPx(38),
            ),
            decoration: BoxDecoration(
              color: lit ? AppColorScheme.accent : on.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(height),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 9,
              children: [
                icon(ink),
                if (label != null)
                  Text(
                    label,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: ink, fontWeight: FontWeight.w700),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
