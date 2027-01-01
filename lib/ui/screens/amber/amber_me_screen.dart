import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi, MediaServerClient;

import '../../../booplayer/genre_names.dart';
import '../../../auth/repositories/user_repository.dart';
import '../../../booplayer/artwork_choices.dart';
import '../../../booplayer/boo_icons.dart';
import '../../../booplayer/personal_marks.dart';
import '../../../booplayer/watch_summary.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../data/viewmodels/amber_me_view_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../navigation/destinations.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_marks.dart';
import '../../widgets/amber/amber_surface.dart';
import '../../widgets/amber/amber_tv_page.dart';
import '../../widgets/amber/gold_button.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/bottom_nav/bottom_nav_controller.dart';
import '../../widgets/bottom_nav/bottom_nav_tab.dart';
import '../../widgets/bottom_nav/bottom_navbar.dart';
import '../../widgets/navigation_layout.dart';
import '../../widgets/offline_aware_image.dart';
import '../../widgets/server_messages_dialog.dart';
import '../../widgets/settings/settings_panel.dart';
import '../../widgets/shuffle_overlay.dart';
import '../../widgets/sliding_pill_tabs.dart';
import '../../widgets/unread_badge.dart';
import '../../widgets/user_menu_dialog.dart';
import '../downloads/downloads_panel.dart';
import '../settings/settings_side_panel.dart';
import 'amber_history.dart';
import 'amber_list_screen.dart';
import 'amber_year_story.dart';
import 'viewer_profile_screen.dart';

/// The viewer's own page: who they are and how much they've watched, then
/// what they like, what they saw and what they thought of it, a tab each.
class AmberMeScreen extends StatefulWidget {
  /// For tests. Made here from the active server without one.
  final AmberMeViewModel? viewModel;

  const AmberMeScreen({super.key, this.viewModel});

  @override
  State<AmberMeScreen> createState() => _AmberMeScreenState();
}

enum _Tab { profile, history, ratings }

class _AmberMeScreenState extends State<AmberMeScreen> {
  late final AmberMeViewModel _vm;
  late final _nav = BottomNavController();

  _Tab _tab = _Tab.profile;

  /// Whether a television's remote is on the viewer's face.
  bool _onFace = false;

  static const double _side = 20;

  /// How much of the history is on the page itself.
  static const _few = 12;

  @override
  void initState() {
    super.initState();
    _vm =
        widget.viewModel ??
        AmberMeViewModel(GetIt.instance<MediaServerClient>());
    unawaited(_load());
  }

  Future<void> _load() async {
    await PersonalMarks.instance.open(
      GetIt.instance<UserRepository>().currentUser?.id,
    );
    if (mounted) await _vm.load();
  }

  @override
  void dispose() {
    if (widget.viewModel == null) _vm.dispose();
    _nav.dispose();
    super.dispose();
  }

  ImageApi get _images => _vm.catalog.imageApi;

  void _openGenre(String genre) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AmberListScreen.posters(
          title: genreWords(genre, AppLocalizations.of(context).localeName),
          imageApi: _images,
          load: _vm.catalog.reader(genre: genre),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColorScheme.background,
    body: NavigationLayout(
      child: AmberTvPage(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            _vm,
            _nav,
            PersonalMarks.instance,
            ArtworkChoices.instance,
          ]),
          builder: (context, _) {
            final l10n = AppLocalizations.of(context);
            return RefreshIndicator(
              color: AppColorScheme.accent,
              backgroundColor: AppColorScheme.surface,
              onRefresh: () => _vm.load(refresh: true),
              child: ListView(
                padding: EdgeInsets.zero,
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  _top(l10n),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(_side, 26, _side, 0),
                    child: Center(
                      child: SlidingPillTabs(
                        labels: [l10n.meProfile, l10n.meHistory, l10n.ratings],
                        selectedIndex: _tab.index,
                        onChanged: (index) => _show(_Tab.values[index]),
                        alignment: Alignment.center,
                        overFlatColor: true,
                      ),
                    ),
                  ),
                  ...switch (_tab) {
                    _Tab.profile => _profile(l10n),
                    _Tab.history => _history(l10n),
                    _Tab.ratings => _ratings(l10n),
                  },
                  SizedBox(height: bottomNavContentPadding(context, 36)),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );

  void _show(_Tab tab) => setState(() => _tab = tab);

  /// What stands in for the watching while there's none to show.
  Widget _waiting(AppLocalizations l10n) => _vm.isLoading
      ? const Padding(
          padding: EdgeInsets.all(48),
          child: Center(child: CircularProgressIndicator()),
        )
      : Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              Text(l10n.failedToLoad),
              TextButton(
                onPressed: () => unawaited(_vm.load()),
                child: Text(l10n.retry),
              ),
            ],
          ),
        );

  List<Widget> _profile(AppLocalizations l10n) {
    final all = _vm.all;
    final year = _vm.year;
    final soon = _vm.calendar.nextOfEach;
    return [
      if (all == null)
        _waiting(l10n)
      else ...[
        if (year != null && !year.isEmpty && _vm.isYearEnd)
          Padding(
            padding: const EdgeInsets.only(top: 26),
            child: _YearCard(
              year: _vm.yearNumber,
              summary: year,
              face: _vm.face,
              imageApi: _images,
            ),
          ),
        if (all.genres.isNotEmpty) ...[
          _title(l10n.meTaste),
          for (final genre in all.genres.take(5))
            _GenreLine(
              genre: genre,
              most: all.genres.first.share,
              onTap: () => _openGenre(genre.name),
            ),
        ],
      ],
      if (soon.isNotEmpty) ...[
        _title(
          l10n.meComing,
          onTap: () => unawaited(context.push(Destinations.calendar)),
        ),
        _posters(
          [for (final date in soon) date.show],
          note: (index) {
            final airs = soon[index].airs;
            final month = DateFormat.MMMM(
              Localizations.localeOf(context).toString(),
            ).format(airs);
            return '${airs.day} $month · ${l10n.seasonEpisodeLabel(soon[index].season, soon[index].episode)}';
          },
        ),
      ],
      if (_vm.recent.isNotEmpty) ...[
        _title(l10n.meRecent, onTap: () => _show(_Tab.history)),
        _posters(_vm.recent),
      ],
    ];
  }

  List<Widget> _history(AppLocalizations l10n) {
    final history = _vm.history;
    if (_vm.all == null) return [_waiting(l10n)];
    if (history.isEmpty) {
      return [
        _Empty(
          icon: BooIcons.history,
          title: l10n.meNoHistory,
          action: l10n.searchYourLibrary,
          onAction: _search,
        ),
      ];
    }
    return [
      const SizedBox(height: 16),
      for (final stretch in history.take(_few))
        HistoryLine(stretch: stretch, imageApi: _images),
      if (history.length > _few)
        Center(
          child: TextButton(
            onPressed: () => unawaited(
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      AmberHistoryScreen(history: history, imageApi: _images),
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.meFullHistory),
                const Icon(Icons.chevron_right_rounded, size: 20),
              ],
            ),
          ),
        ),
    ];
  }

  List<Widget> _ratings(AppLocalizations l10n) {
    final marks = PersonalMarks.instance;
    final marked = marks.marked;
    if (marked.isEmpty) {
      return [
        _Empty(
          icon: BooIcons.like,
          title: l10n.meNoRatings,
          note: l10n.meNoRatingsHint,
          action: l10n.searchYourLibrary,
          onAction: _search,
        ),
      ];
    }
    return [
      const SizedBox(height: 16),
      for (final item in marked)
        AmberTitleLine(
          item: item,
          imageApi: _images,
          under: Row(
            spacing: 10,
            children: [
              if (marks.isLiked(item))
                BooIcon(
                  BooIcons.likeFill,
                  size: 18,
                  color: AppColorScheme.accent,
                ),
              if (marks.starsOf(item) case final stars?)
                AmberStars(
                  stars: stars,
                  onRate: null,
                  label: l10n.ratings,
                  size: 18,
                ),
            ],
          ),
        ),
    ];
  }

  void _search() => unawaited(context.push(Destinations.find));

  Widget _top(AppLocalizations l10n) {
    final all = _vm.all;
    final on = AppColorScheme.onBackground;
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(gradient: _glow()),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          14,
          MediaQuery.paddingOf(context).top + 10,
          14,
          0,
        ),
        child: Column(
          children: [
            // On a TV the remote goes back, and the settings are beside it.
            if (amberTv)
              const SizedBox(height: 20)
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  AmberIconButton(
                    // Turns with the reading direction by itself.
                    icon: Icons.arrow_back_rounded,
                    tooltip: l10n.back,
                    onPressed: () => context.canPop()
                        ? context.pop()
                        : context.go(Destinations.home),
                  ),
                  AmberIconButton(
                    asset: BooIcons.settings,
                    tooltip: l10n.settings,
                    onPressed: () => unawaited(
                      SettingsPanel.open(context, const SettingsSidePanel()),
                    ),
                  ),
                ],
              ),
            Semantics(
              button: true,
              label: l10n.viewerEdit,
              excludeSemantics: true,
              child: InkWell(
                customBorder: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(28)),
                ),
                highlightColor: Colors.transparent,
                splashColor: Colors.transparent,
                // The ring around the face says it instead of a box.
                focusColor: Colors.transparent,
                onFocusChange: (on) {
                  if (amberTv) setState(() => _onFace = on);
                },
                onTap: () => unawaited(editViewerProfile(context)),
                child: Column(
                  children: [
                    AnimatedScale(
                      scale: _onFace ? 1.08 : 1,
                      duration: const Duration(milliseconds: 160),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          BottomNavAvatar(
                            imageUrl: _nav.userImageUrl,
                            name: _nav.userName,
                            avatar: _nav.avatar,
                            size: 112,
                            ring: amberTv && !_onFace
                                ? on.withValues(alpha: 0.2)
                                : AppColorScheme.accent,
                            fallbackColor: AppColorScheme.accent,
                          ),
                          PositionedDirectional(
                            end: 0,
                            bottom: 0,
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppColorScheme.accent,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColorScheme.background,
                                  width: 3,
                                ),
                              ),
                              child: Icon(
                                Icons.edit_rounded,
                                size: 16,
                                color: AppColorScheme.onAccent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    BidiText(
                      _nav.userName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.headlineSmall?.copyWith(
                        color: on,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_nav.accountName case final account?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: AccountNameLine(
                  account,
                  style: TextStyle(
                    color: on.withValues(alpha: 0.7),
                    fontSize: 14,
                  ),
                ),
              ),
            if (all != null && !all.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  [
                    if (all.time.inHours case final hours && > 0)
                      l10n.meHours(hours)
                    else
                      amberRuntime(l10n, all.time),
                    l10n.meViews(all.watched),
                    l10n.homeTitles(all.titles),
                  ].join(' · '),
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(
                    color: on.withValues(alpha: 0.8),
                  ),
                ),
              ),
            const SizedBox(height: 22),
            _places(l10n),
          ],
        ),
      ),
    );
  }

  /// Gold behind the avatar. On a TV the page stops short of the icons, where
  /// a glow as wide as the page would show its edges.
  Gradient _glow() {
    final colors = [
      Color.alphaBlend(
        AppColorScheme.accent.withValues(alpha: 0.34),
        AppColorScheme.background,
      ),
      AppColorScheme.background,
    ];
    return amberTv
        ? RadialGradient(
            center: const Alignment(0, -0.55),
            radius: 0.75,
            colors: colors,
          )
        : LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          );
  }

  /// Where the viewer can go from here, a round button each.
  Widget _places(AppLocalizations l10n) {
    final places = [
      (
        icon: BooIcons.calendar,
        label: l10n.calendar,
        badge: 0,
        open: () => unawaited(context.push(Destinations.calendar)),
      ),
      if (_nav.savedVisible)
        (
          icon: BooIcons.download,
          label: l10n.savedMedia,
          badge: 0,
          open: () => showDownloadsDialog(context),
        ),
      (
        icon: BooIcons.shuffle,
        label: l10n.shufflePickSurprise,
        badge: 0,
        open: () => unawaited(showShuffleOverlay(context)),
      ),
      if (_nav.messagesVisible)
        (
          icon: BooIcons.messages,
          label: l10n.serverMessages,
          badge: _nav.unreadMessages,
          open: () => unawaited(showServerMessagesDialog(context)),
        ),
      (
        icon: BooIcons.accounts,
        label: l10n.meAccounts,
        badge: 0,
        open: () => showUserMenu(context),
      ),
    ];
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final place in places)
          Flexible(
            child: SizedBox(
              width: 88,
              child: _Place(
                icon: place.icon,
                label: place.label,
                badge: place.badge,
                onTap: place.open,
              ),
            ),
          ),
      ],
    );
  }

  Widget _title(String title, {VoidCallback? onTap}) => Padding(
    padding: const EdgeInsets.fromLTRB(_side, 30, _side, 10),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Row(
        children: [
          Flexible(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColorScheme.onBackground,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              color: AppColorScheme.onBackground.withValues(alpha: 0.5),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _posters(
    List<AggregatedItem> items, {
    String Function(int index)? note,
  }) {
    final screen = MediaQuery.sizeOf(context).width;
    final width = screen >= 600 ? 150.0 : (screen - _side - 24) / 3.2;
    final caption =
        MediaQuery.textScalerOf(context).scale(AmberPosterCard.captionHeight) +
        4;
    return SizedBox(
      height: width * 1.5 + caption,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: _side),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, index) => SizedBox(
          width: width,
          child: AmberPosterCard(
            key: ValueKey(items[index].id),
            item: items[index],
            imageApi: _images,
            note: note?.call(index),
          ),
        ),
      ),
    );
  }
}

/// The way into the year's summary, over the picture of its favorite show.
class _YearCard extends StatelessWidget {
  final int year;
  final WatchSummary summary;
  final AggregatedItem? face;
  final ImageApi imageApi;

  const _YearCard({
    required this.year,
    required this.summary,
    required this.face,
    required this.imageApi,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final image = face == null ? null : amberBackdropUrl(face!, imageApi);
    void open() => unawaited(
      showYearStory(
        context,
        year: year,
        summary: summary,
        face: face,
        imageApi: imageApi,
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            Positioned.fill(
              child: ColoredBox(
                color: AppColorScheme.surface,
                child: image == null
                    ? null
                    : OfflineAwareImage(
                        imageUrl: image,
                        fit: BoxFit.cover,
                        placeholder: (_, _) => const SizedBox.shrink(),
                        errorWidget: (_, _, _) => const SizedBox.shrink(),
                      ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.centerStart,
                    end: AlignmentDirectional.centerEnd,
                    colors: [
                      AppColorScheme.background.withValues(alpha: 0.92),
                      AppColorScheme.background.withValues(alpha: 0.35),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.meYear(year.toString()),
                    style: text.headlineMedium?.copyWith(
                      color: on,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    amberRuntime(l10n, summary.time),
                    style: text.titleMedium?.copyWith(
                      color: AppColorScheme.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 18),
                  AmberTvRing(
                    child: AmberPressable(
                      child: FilledButton.icon(
                        onPressed: open,
                        style: FilledButton.styleFrom(
                          backgroundColor: on,
                          foregroundColor: AppColorScheme.background,
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                        ),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(l10n.meWatchYear),
                      ),
                    ),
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

/// A round button with what it opens under it.
class _Place extends StatelessWidget {
  final String icon;
  final String label;
  final int badge;
  final VoidCallback onTap;

  const _Place({
    required this.icon,
    required this.label,
    required this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          spacing: 8,
          children: [
            UnreadBadge(
              count: badge,
              child: AmberIconButton(
                asset: icon,
                tooltip: label,
                size: 52,
                color: AppColorScheme.accent,
                onPressed: onTap,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: on.withValues(alpha: 0.85),
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A tab with nothing in it yet, and the way to change that.
class _Empty extends StatelessWidget {
  final String icon;
  final String title;
  final String? note;
  final String action;
  final VoidCallback onAction;

  const _Empty({
    required this.icon,
    required this.title,
    this.note,
    required this.action,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 44, 32, 0),
      child: Column(
        children: [
          Container(
            width: 84,
            height: 84,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on.withValues(alpha: 0.07),
              shape: BoxShape.circle,
            ),
            child: BooIcon(icon, size: 38, color: AppColorScheme.accent),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: text.titleLarge?.copyWith(
              color: on,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (note case final note?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                note,
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(
                  color: on.withValues(alpha: 0.65),
                ),
              ),
            ),
          const SizedBox(height: 24),
          GoldButton(label: action, onPressed: onAction),
        ],
      ),
    );
  }
}

/// A genre with how much of the watching it is.
class _GenreLine extends StatelessWidget {
  final GenreShare genre;

  /// The largest share, which fills the line.
  final double most;
  final VoidCallback onTap;

  const _GenreLine({
    required this.genre,
    required this.most,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: BidiText(
                genreWords(
                  genre.name,
                  AppLocalizations.of(context).localeName,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodyLarge?.copyWith(
                  color: on,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              flex: 6,
              child: TweenAnimationBuilder(
                tween: Tween(begin: 0.0, end: genre.share / most),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: value,
                    minHeight: 6,
                    color: AppColorScheme.accent,
                    backgroundColor: on.withValues(alpha: 0.1),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 52,
              child: Text(
                '${math.max(1, (genre.share * 100).round())}%',
                textAlign: TextAlign.end,
                style: text.bodyMedium?.copyWith(
                  color: on.withValues(alpha: 0.7),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
