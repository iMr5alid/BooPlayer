import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi, MediaServerClient;

import '../../../auth/repositories/user_repository.dart';
import '../../../booplayer/personal_marks.dart';
import '../../../booplayer/watch_summary.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../data/viewmodels/amber_home_view_model.dart' show HomeTile;
import '../../../data/viewmodels/amber_me_view_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../navigation/destinations.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_marks.dart';
import '../../widgets/amber/amber_surface.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/bottom_nav/bottom_nav_controller.dart';
import '../../widgets/bottom_nav/bottom_nav_tab.dart';
import '../../widgets/bottom_nav/bottom_navbar.dart';
import '../../widgets/navigation_layout.dart';
import '../../widgets/offline_aware_image.dart';
import 'amber_list_screen.dart';
import 'amber_year_story.dart';

/// The viewer's own page: their year, how much they've watched and of what,
/// what's coming, what they saw last and what they liked.
class AmberMeScreen extends StatefulWidget {
  /// For tests. Made here from the active server without one.
  final AmberMeViewModel? viewModel;

  const AmberMeScreen({super.key, this.viewModel});

  @override
  State<AmberMeScreen> createState() => _AmberMeScreenState();
}

class _AmberMeScreenState extends State<AmberMeScreen> {
  late final AmberMeViewModel _vm;
  late final _nav = BottomNavController();

  static const double _side = 20;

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

  void _openList(String title, List<AggregatedItem> items) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AmberListScreen.posters(
          title: title,
          imageApi: _images,
          load: (start) async => start == 0 ? items : const [],
        ),
      ),
    ),
  );

  void _openGenre(String genre) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AmberListScreen.posters(
          title: genre,
          imageApi: _images,
          load: (start) => _vm.catalog.ask(
            sortBy: 'CommunityRating,SortName',
            genres: [HomeTile(name: genre, face: null, isGenre: true).name],
            start: start,
            limit: 60,
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColorScheme.background,
    body: NavigationLayout(
      child: ListenableBuilder(
        listenable: Listenable.merge([_vm, _nav, PersonalMarks.instance]),
        builder: (context, _) {
          final l10n = AppLocalizations.of(context);
          final all = _vm.all;
          final year = _vm.year;
          final soon = _vm.calendar.nextOfEach;
          final liked = PersonalMarks.instance.liked;
          return RefreshIndicator(
            color: AppColorScheme.accent,
            backgroundColor: AppColorScheme.surface,
            onRefresh: () => _vm.load(refresh: true),
            child: ListView(
              padding: EdgeInsets.zero,
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                _top(l10n),
                if (all == null && _vm.isLoading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (all == null)
                  Padding(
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
                  )
                else ...[
                  if (year != null && !year.isEmpty)
                    _YearCard(
                      year: _vm.yearNumber,
                      summary: year,
                      face: _vm.face,
                      imageApi: _images,
                    ),
                  _Totals(summary: all),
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
                  _title(
                    l10n.meRecent,
                    onTap: () => _openList(l10n.meRecent, _vm.recent),
                  ),
                  _posters(_vm.recent),
                ],
                _title(
                  l10n.meLiked,
                  onTap: liked.length > 3
                      ? () => _openList(l10n.meLiked, liked)
                      : null,
                ),
                if (liked.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: _side),
                    child: Row(
                      spacing: 14,
                      children: [
                        Icon(
                          Icons.thumb_up_alt_rounded,
                          color: AppColorScheme.accent,
                          size: 26,
                        ),
                        Expanded(
                          child: Text(
                            l10n.meLikedHint,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: AppColorScheme.onBackground.withValues(
                                    alpha: 0.65,
                                  ),
                                ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  _posters(liked),
                SizedBox(height: bottomNavContentPadding(context, 36)),
              ],
            ),
          );
        },
      ),
    ),
  );

  Widget _top(AppLocalizations l10n) => Padding(
    padding: EdgeInsets.fromLTRB(
      14,
      MediaQuery.paddingOf(context).top + 10,
      14,
      24,
    ),
    child: Column(
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AmberIconButton(
            // Turns with the reading direction by itself.
            icon: Icons.arrow_back_rounded,
            tooltip: l10n.back,
            onPressed: () => context.canPop()
                ? context.pop()
                : context.go(Destinations.home),
          ),
        ),
        BottomNavAvatar(
          imageUrl: _nav.userImageUrl,
          name: _nav.userName,
          size: 104,
          ring: AppColorScheme.accent,
          fallbackColor: AppColorScheme.accent,
        ),
        const SizedBox(height: 14),
        BidiText(
          _nav.userName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: AppColorScheme.onBackground,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );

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
                  AmberPressable(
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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Three numbers side by side.
class _Totals extends StatelessWidget {
  final WatchSummary summary;

  const _Totals({required this.summary});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    Widget number(String value, String label) => Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: text.headlineSmall?.copyWith(
                color: on,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: text.bodySmall?.copyWith(color: on.withValues(alpha: 0.6)),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          number(amberRuntime(l10n, summary.time), l10n.meTime),
          number('${summary.watched}', l10n.meWatched),
          number('${summary.titles}', l10n.meTitles),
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
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: BidiText(
                genre.name,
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
