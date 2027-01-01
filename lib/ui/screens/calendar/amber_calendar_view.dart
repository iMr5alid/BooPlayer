import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show MediaServerClient;

import '../../../auth/repositories/user_repository.dart';
import '../../../booplayer/personal_marks.dart';
import '../../../booplayer/show_calendar.dart';
import '../../../l10n/app_localizations.dart';
import '../../../preference/user_preferences.dart';
import '../../navigation/destinations.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_surface.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/bottom_nav/bottom_navbar.dart';
import '../../widgets/focus/request_initial_focus.dart';
import '../../widgets/offline_aware_image.dart';

/// This app's own calendar: when the next episodes of the shows a viewer
/// follows come out. A line of days along the top, and what's on them below.
class AmberCalendarView extends StatefulWidget {
  /// For tests. Made here from the active server without one.
  final ShowCalendar? calendar;

  const AmberCalendarView({super.key, this.calendar});

  @override
  State<AmberCalendarView> createState() => _AmberCalendarViewState();
}

class _AmberCalendarViewState extends State<AmberCalendarView> {
  late final ShowCalendar _calendar;

  /// Null for every day.
  DateTime? _picked;

  static const double _dayWidth = 54;
  late final _days = ScrollController(
    // Starts three days before today, so today isn't against the edge.
    initialScrollOffset: _dayWidth * (ShowCalendar.daysBack - 2),
  );

  /// Where a television's remote starts.
  final _today = FocusNode(debugLabel: 'CalendarToday');

  @override
  void initState() {
    super.initState();
    _calendar =
        widget.calendar ?? ShowCalendar(GetIt.instance<MediaServerClient>());
    unawaited(_load());
  }

  Future<void> _load() async {
    if (GetIt.instance.isRegistered<UserRepository>()) {
      await PersonalMarks.instance.open(
        GetIt.instance<UserRepository>().currentUser?.id,
      );
    }
    if (mounted) await _calendar.load();
  }

  @override
  void dispose() {
    if (widget.calendar == null) _calendar.dispose();
    _days.dispose();
    _today.dispose();
    super.dispose();
  }

  void _pick(DateTime? day) {
    HapticFeedback.selectionClick();
    setState(() => _picked = day == _picked ? null : day);
  }

  @override
  Widget build(BuildContext context) => amberTv
      ? RequestInitialFocus(targetNode: _today, child: _page(context))
      : _page(context);

  Widget _page(BuildContext context) => ListenableBuilder(
    listenable: _calendar,
    builder: (context, _) {
      final l10n = AppLocalizations.of(context);
      final text = Theme.of(context).textTheme;
      final on = AppColorScheme.onBackground;
      return RefreshIndicator(
        color: AppColorScheme.accent,
        backgroundColor: AppColorScheme.surface,
        edgeOffset: MediaQuery.paddingOf(context).top,
        onRefresh: () => _calendar.load(refresh: true),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  14,
                  MediaQuery.paddingOf(context).top + 10,
                  14,
                  10,
                ),
                child: Row(
                  children: [
                    // A remote has its own.
                    if (amberTv)
                      const SizedBox(width: 44)
                    else
                      AmberIconButton(
                        // Turns with the reading direction by itself.
                        icon: Icons.arrow_back_rounded,
                        tooltip: l10n.back,
                        onPressed: () => context.canPop()
                            ? context.pop()
                            : context.go(Destinations.home),
                      ),
                    Expanded(
                      child: Text(
                        l10n.calendar,
                        textAlign: TextAlign.center,
                        style: text.titleLarge?.copyWith(
                          color: on,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 44),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(child: _dayLine(context)),
            const SliverToBoxAdapter(child: SizedBox(height: 14)),
            ..._body(context, l10n),
            SliverToBoxAdapter(
              child: SizedBox(height: bottomNavContentPadding(context, 32)),
            ),
          ],
        ),
      );
    },
  );

  Widget _dayLine(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final today = _calendar.today;
    final weekday = DateFormat.E(locale);
    return SizedBox(
      height: 78,
      child: ListView.builder(
        controller: _days,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        itemExtent: _dayWidth,
        itemCount: ShowCalendar.daysBack + 60,
        itemBuilder: (context, index) {
          final day = CalendarDays.addDays(
            today,
            index - ShowCalendar.daysBack,
          );
          final isToday = CalendarDays.isSameDate(day, today);
          final picked =
              _picked != null && CalendarDays.isSameDate(day, _picked!);
          final busy = _calendar.on(day).isNotEmpty;
          return Semantics(
            button: true,
            selected: picked,
            label: DateFormat.MMMMEEEEd(locale).format(day),
            excludeSemantics: true,
            onTap: () => _pick(day),
            child: InkWell(
              focusNode: isToday ? _today : null,
              borderRadius: BorderRadius.circular(16),
              onTap: () => _pick(day),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    weekday.format(day),
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: text.bodySmall?.copyWith(
                      fontSize: 11,
                      color: isToday
                          ? AppColorScheme.accent
                          : on.withValues(alpha: 0.5),
                    ),
                  ),
                  const SizedBox(height: 3),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOut,
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: picked
                          ? AppColorScheme.accent
                          : AppColorScheme.accent.withValues(alpha: 0),
                    ),
                    child: Text(
                      '${day.day}',
                      textScaler: TextScaler.noScaling,
                      style: text.titleMedium?.copyWith(
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: picked
                            ? AppColorScheme.onAccent
                            : isToday
                            ? AppColorScheme.accent
                            : on.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  AnimatedOpacity(
                    opacity: busy ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColorScheme.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _body(BuildContext context, AppLocalizations l10n) {
    final picked = _picked;
    if (picked != null) {
      final dates = _calendar.on(picked);
      if (dates.isEmpty && !_calendar.isLoading) {
        return [
          _message(
            icon: Icons.event_busy_rounded,
            words: l10n.calendarNothingThatDay,
            action: l10n.calendarAllDays,
            onAction: () => _pick(null),
          ),
        ];
      }
      return [_group(_dayName(context, picked), dates)];
    }

    final waiting = _calendar.waiting;
    final upcoming = _calendar.upcoming;
    final coming = _calendar.comingSeasons;
    if (waiting.isEmpty && upcoming.isEmpty) {
      if (_calendar.isLoading) {
        return [
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: 90),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        ];
      }
      return [
        if (_calendar.failed)
          _message(
            icon: Icons.cloud_off_rounded,
            words: l10n.failedToLoad,
            action: l10n.retry,
            onAction: () => unawaited(_calendar.load(refresh: true)),
          )
        else
          _message(
            icon: Icons.task_alt_rounded,
            words: _calendar.followed == 0
                ? l10n.calendarFollowNothing
                : l10n.calendarCaughtUp,
            action: l10n.calendarFindShow,
            onAction: () => unawaited(context.push(Destinations.search)),
          ),
        if (coming.isNotEmpty) _seasons(l10n, coming),
      ];
    }

    final byDay = <DateTime, List<EpisodeDate>>{};
    for (final date in upcoming) {
      byDay.putIfAbsent(date.day, () => []).add(date);
    }
    return [
      if (waiting.isNotEmpty) _group(l10n.calendarOutNow, waiting, out: true),
      for (final MapEntry(key: day, value: dates) in byDay.entries)
        _group(_dayName(context, day), dates),
      if (coming.isNotEmpty) _seasons(l10n, coming),
    ];
  }

  String _dayName(BuildContext context, DateTime day) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final date = '${day.day} ${DateFormat.MMMM(locale).format(day)}';
    final today = _calendar.today;
    final name = CalendarDays.isSameDate(day, today)
        ? l10n.calendarToday
        : CalendarDays.isSameDate(day, CalendarDays.addDays(today, 1))
        ? l10n.calendarTomorrow
        : DateFormat.EEEE(locale).format(day);
    return '$name · $date';
  }

  Widget _group(String title, List<EpisodeDate> dates, {bool out = false}) =>
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
        sliver: SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(child: _Title(title)),
            SliverList.builder(
              itemCount: dates.length,
              itemBuilder: (_, index) =>
                  _DateRow(date: dates[index], calendar: _calendar, out: out),
            ),
          ],
        ),
      );

  Widget _seasons(AppLocalizations l10n, List<ComingSeason> seasons) {
    final width = MediaQuery.sizeOf(context).width >= 600 ? 140.0 : 112.0;
    final caption = MediaQuery.textScalerOf(context).scale(46) + 4;
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(top: 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _Title(l10n.calendarComingSeasons),
            ),
            SizedBox(
              height: width * 1.5 + caption,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: seasons.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final (:show, :season) = seasons[index];
                  return SizedBox(
                    width: width,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AmberTvRing(
                          radius: 12,
                          child: InkWell(
                            onTap: () => openAmberItem(context, show),
                            child: AmberPosterArt(
                              item: show,
                              imageApi: _calendar.imageApi,
                            ),
                          ),
                        ),
                        const SizedBox(height: 7),
                        BidiText(
                          show.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium?.copyWith(
                            color: on,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                          ),
                        ),
                        Text(
                          '${l10n.seasonNumber(season)} · ${l10n.calendarNoDate}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(
                            color: on.withValues(alpha: 0.55),
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _message({
    required IconData icon,
    required String words,
    required String action,
    required VoidCallback onAction,
  }) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(32, 64, 32, 10),
      child: Column(
        children: [
          Icon(icon, size: 72, color: AppColorScheme.accent),
          const SizedBox(height: 18),
          Text(
            words,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColorScheme.onBackground,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          AmberTvRing(
            child: FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                backgroundColor: AppColorScheme.accent,
                foregroundColor: AppColorScheme.onAccent,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 26,
                  vertical: 12,
                ),
              ),
              child: Text(action),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Title extends StatelessWidget {
  final String title;

  const _Title(this.title);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: AppColorScheme.onBackground,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// One episode on its day: the show's picture, which episode and when.
class _DateRow extends StatelessWidget {
  final EpisodeDate date;
  final ShowCalendar calendar;

  /// It's out already, so the day it came out goes where the time would.
  final bool out;

  const _DateRow({
    required this.date,
    required this.calendar,
    required this.out,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final locale = Localizations.localeOf(context).toString();
    final airs = date.airs;
    final when = out
        ? '${airs.day} ${DateFormat.MMMM(locale).format(airs)}'
        : date.hasHour
        ? (GetIt.instance<UserPreferences>().get(UserPreferences.use24HourClock)
                    ? DateFormat.Hm(locale)
                    : DateFormat.jm(locale)
                ..useNativeDigits = false)
              .format(airs)
        : null;
    final here = date.here;
    final image = amberBackdropUrl(date.show, calendar.imageApi, width: 400);
    final quiet = text.bodySmall?.copyWith(
      color: on.withValues(alpha: 0.6),
      height: 1.4,
    );
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => openAmberItem(context, here ?? date.show),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 116,
                height: 66,
                child: ColoredBox(
                  color: AppColorScheme.surfaceVariant,
                  child: image == null
                      ? Icon(
                          Icons.tv_rounded,
                          color: on.withValues(alpha: 0.35),
                        )
                      : OfflineAwareImage(
                          imageUrl: image,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => const SizedBox.shrink(),
                          errorWidget: (_, _, _) => const SizedBox.shrink(),
                        ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BidiText(
                    date.show.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyLarge?.copyWith(
                      color: on,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                  Text(
                    [
                      l10n.seasonEpisodeLabel(date.season, date.episode),
                      ?when,
                    ].join(' · '),
                    style: quiet,
                  ),
                  if (date.startsSeason || out)
                    Text(
                      [
                        if (date.startsSeason) l10n.calendarNewSeason,
                        if (out)
                          here != null
                              ? l10n.calendarReady
                              : l10n.calendarNotHere,
                      ].join(' · '),
                      style: quiet?.copyWith(
                        color: here != null || date.startsSeason
                            ? AppColorScheme.accent
                            : null,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            if (here != null)
              Icon(
                Icons.play_circle_fill_rounded,
                size: 34,
                color: AppColorScheme.accent,
              )
            else
              // Turns with the reading direction by itself.
              Icon(
                Icons.chevron_right_rounded,
                color: on.withValues(alpha: 0.35),
              ),
          ],
        ),
      ),
    );
  }
}
