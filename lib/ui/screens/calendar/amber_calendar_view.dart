import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi, MediaServerClient;

import '../../../auth/repositories/user_repository.dart';
import '../../../booplayer/personal_marks.dart';
import '../../../booplayer/show_calendar.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../l10n/app_localizations.dart';
import '../../../preference/user_preferences.dart';
import '../../navigation/destinations.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_surface.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/bottom_nav/bottom_navbar.dart';
import '../../widgets/focus/request_initial_focus.dart';
import '../../widgets/offline_aware_image.dart';
import '../../widgets/overlay_sheet.dart';

/// This app's own calendar: when the next episodes of the shows a viewer
/// follows come out. A month at a time, with the posters on their days.
class AmberCalendarView extends StatefulWidget {
  /// For tests. Made here from the active server without one.
  final ShowCalendar? calendar;

  const AmberCalendarView({super.key, this.calendar});

  @override
  State<AmberCalendarView> createState() => _AmberCalendarViewState();
}

class _AmberCalendarViewState extends State<AmberCalendarView> {
  late final ShowCalendar _calendar;

  /// Months from this one: -1 for the last, 1 for the next.
  int _away = 0;

  /// Which way the last turn went, for the page to slide from.
  int _turned = 1;

  /// How many pages there are dates for, either way.
  static const _mostBack = 1;
  static const _mostAhead = 3;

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
    _today.dispose();
    super.dispose();
  }

  void _turn(int months) {
    final to = (_away + months).clamp(-_mostBack, _mostAhead);
    if (to == _away) return;
    HapticFeedback.selectionClick();
    setState(() {
      _turned = (to - _away).sign;
      _away = to;
    });
  }

  Future<void> _open(DateTime day) async {
    if (_calendar.on(day).isEmpty) return;
    HapticFeedback.selectionClick();
    final picked = await showFocusRestoringModalBottomSheet<AggregatedItem>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: AppColorScheme.surface,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      builder: (_) => _DaySheet(
        title: _dayName(context, day),
        dates: _calendar.on(day),
        calendar: _calendar,
      ),
    );
    if (picked != null && mounted) openAmberItem(context, picked);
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
      return RefreshIndicator(
        color: AppColorScheme.accent,
        backgroundColor: AppColorScheme.surface,
        edgeOffset: MediaQuery.paddingOf(context).top,
        onRefresh: () => _calendar.load(refresh: true),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // A remote has its own Back, and the month is title enough.
            if (!amberTv)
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
                            color: AppColorScheme.onBackground,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 44),
                    ],
                  ),
                ),
              ),
            SliverToBoxAdapter(child: _month(context, l10n)),
            ..._under(context, l10n),
            SliverToBoxAdapter(
              child: SizedBox(height: bottomNavContentPadding(context, 32)),
            ),
          ],
        ),
      );
    },
  );

  Widget _month(BuildContext context, AppLocalizations l10n) {
    final today = _calendar.today;
    final month = DateTime(today.year, today.month + _away);
    final size = MediaQuery.sizeOf(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(
          padding: EdgeInsets.fromLTRB(10, amberTv ? 18 : 0, 10, 0),
          child: Column(
            children: [
              _monthLine(context, l10n, month),
              const SizedBox(height: 8),
              _weekdays(context),
              const SizedBox(height: 4),
              GestureDetector(
                onHorizontalDragEnd: (drag) {
                  final speed = drag.primaryVelocity ?? 0;
                  if (speed.abs() < 250) return;
                  // The next month waits on the side reading goes to.
                  final rtl = Directionality.of(context) == TextDirection.rtl;
                  _turn((speed > 0) == rtl ? 1 : -1);
                },
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  alignment: Alignment.topCenter,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: const Threshold(0),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        textDirection: Directionality.of(context),
                        position: Tween(
                          begin: Offset(0.18 * _turned, 0),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: _Month(
                      key: ValueKey(month),
                      month: month,
                      calendar: _calendar,
                      todayNode: _today,
                      onOpen: _open,
                      // A television shows the whole month without a scroll.
                      fitHeight: amberTv ? size.height - 130 : null,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _monthLine(
    BuildContext context,
    AppLocalizations l10n,
    DateTime month,
  ) {
    final locale = Localizations.localeOf(context).toString();
    final words = MaterialLocalizations.of(context);
    Widget arrow(int way, IconData icon, String tooltip) {
      final more = way < 0 ? _away > -_mostBack : _away < _mostAhead;
      return AmberTvRing(
        gap: 0,
        child: IconButton(
          onPressed: more ? () => _turn(way) : null,
          tooltip: tooltip,
          iconSize: 28,
          color: AppColorScheme.accent,
          disabledColor: AppColorScheme.onBackground.withValues(alpha: 0.2),
          // Turns with the reading direction by itself.
          icon: Icon(icon),
        ),
      );
    }

    return Row(
      children: [
        arrow(-1, Icons.chevron_left_rounded, words.previousMonthTooltip),
        Expanded(
          child: GestureDetector(
            onTap: _away == 0 ? null : () => _turn(-_away),
            child: Text(
              '${DateFormat.MMMM(locale).format(month)} ${month.year}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColorScheme.onBackground,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        arrow(1, Icons.chevron_right_rounded, words.nextMonthTooltip),
      ],
    );
  }

  Widget _weekdays(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    // Sunday first, whatever the language.
    final letters = DateFormat(null, locale).dateSymbols.NARROWWEEKDAYS;
    return ExcludeSemantics(
      child: Row(
        children: [
          for (final letter in letters)
            Expanded(
              child: Text(
                letter,
                textAlign: TextAlign.center,
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 13,
                  color: AppColorScheme.onBackground.withValues(alpha: 0.5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// What goes under the month: what was missed, and what has no day yet.
  List<Widget> _under(BuildContext context, AppLocalizations l10n) {
    final waiting = _calendar.waiting;
    final coming = _calendar.comingSeasons;
    final nothing = waiting.isEmpty && _calendar.upcoming.isEmpty;
    return [
      if (nothing && _calendar.isLoading)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(top: 30),
            child: Center(child: CircularProgressIndicator()),
          ),
        )
      else if (nothing && _calendar.failed)
        _message(
          icon: Icons.cloud_off_rounded,
          words: l10n.failedToLoad,
          action: l10n.retry,
          onAction: () => unawaited(_calendar.load(refresh: true)),
        )
      else if (nothing)
        _message(
          icon: Icons.task_alt_rounded,
          words: _calendar.followed == 0
              ? l10n.calendarFollowNothing
              : l10n.calendarCaughtUp,
          action: l10n.calendarFindShow,
          onAction: () => unawaited(context.push(Destinations.search)),
        ),
      if (waiting.isNotEmpty) _group(l10n.calendarOutNow, waiting),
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

  Widget _group(String title, List<EpisodeDate> dates) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
    sliver: SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(child: _Title(title)),
        SliverList.builder(
          itemCount: dates.length,
          itemBuilder: (_, index) =>
              _DateRow(date: dates[index], calendar: _calendar, dated: true),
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
      padding: const EdgeInsets.fromLTRB(32, 34, 32, 10),
      child: Column(
        children: [
          Icon(icon, size: 56, color: AppColorScheme.accent),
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

/// One month: its weeks, and on each day the posters of what comes out.
class _Month extends StatelessWidget {
  final DateTime month;
  final ShowCalendar calendar;
  final FocusNode todayNode;
  final ValueChanged<DateTime> onOpen;

  /// The height to draw the whole month in. As tall as it likes without one.
  final double? fitHeight;

  const _Month({
    super.key,
    required this.month,
    required this.calendar,
    required this.todayNode,
    required this.onOpen,
    this.fitHeight,
  });

  static const double _numberHeight = 30;
  static const double _gap = 12;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final weeks = CalendarDays.weeksOf(month);
      final day = constraints.maxWidth / 7;
      final room = fitHeight == null
          ? double.infinity
          : (fitHeight! / weeks.length - _numberHeight - _gap) / 1.5;
      // Leaves the tilted ones of two neighbors room beside each other.
      final poster = math.max(24.0, math.min(math.min(day - 11, 72.0), room));
      return Column(
        children: [
          for (final week in weeks)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final day in week)
                  Expanded(
                    child: _Day(
                      day: day,
                      dates: calendar.on(day),
                      calendar: calendar,
                      inMonth: day.month == month.month,
                      poster: poster,
                      node:
                          CalendarDays.isSameDate(day, calendar.today) &&
                              day.month == month.month
                          ? todayNode
                          : null,
                      onOpen: onOpen,
                    ),
                  ),
              ],
            ),
        ],
      );
    },
  );
}

class _Day extends StatelessWidget {
  final DateTime day;
  final List<EpisodeDate> dates;
  final ShowCalendar calendar;

  /// Not one of the neighbors' that fill the first and the last week.
  final bool inMonth;
  final double poster;
  final FocusNode? node;
  final ValueChanged<DateTime> onOpen;

  const _Day({
    required this.day,
    required this.dates,
    required this.calendar,
    required this.inMonth,
    required this.poster,
    required this.node,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final isToday = CalendarDays.isSameDate(day, calendar.today);
    // A show that lets out two episodes at once has one poster.
    final shows = {for (final date in dates) date.show.id: date.show}.values
        .toList();
    final busy = shows.isNotEmpty;
    final cell = SizedBox(
      height: _Month._numberHeight + poster * 1.5 + _Month._gap,
      width: double.infinity,
      child: Column(
        children: [
          SizedBox(
            height: _Month._numberHeight,
            child: Center(
              child: Text(
                '${day.day}',
                textScaler: TextScaler.noScaling,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  height: 1.2,
                  fontWeight: busy || isToday
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: isToday
                      ? AppColorScheme.accent
                      : on.withValues(
                          alpha: !inMonth
                              ? 0.2
                              : busy
                              ? 0.95
                              : 0.38,
                        ),
                ),
              ),
            ),
          ),
          if (busy)
            Opacity(
              opacity: inMonth ? 1 : 0.4,
              child: _Posters(
                shows: shows,
                width: poster,
                imageApi: calendar.imageApi,
              ),
            ),
        ],
      ),
    );
    final locale = Localizations.localeOf(context).toString();
    return Semantics(
      button: busy,
      label: [
        DateFormat.MMMMEEEEd(locale).format(day),
        for (final show in shows) show.name,
      ].join('، '),
      excludeSemantics: true,
      onTap: busy ? () => onOpen(day) : null,
      // A remote goes over every day, so it moves the same way everywhere.
      child: busy || amberTv
          ? AmberTvRing(
              radius: 14,
              gap: -3,
              child: InkWell(
                focusNode: node,
                borderRadius: BorderRadius.circular(14),
                onTap: () => onOpen(day),
                child: cell,
              ),
            )
          : cell,
    );
  }
}

/// The posters of one day. One stands straight, and more lean out from behind
/// the first like cards in a hand.
class _Posters extends StatelessWidget {
  final List<AggregatedItem> shows;
  final double width;
  final ImageApi imageApi;

  const _Posters({
    required this.shows,
    required this.width,
    required this.imageApi,
  });

  @override
  Widget build(BuildContext context) {
    final many = shows.length > 1;
    // Leaning ones are a little smaller, for the corners to stay in the day.
    final size = many ? width * 0.88 : width;
    return SizedBox(
      width: width,
      height: width * 1.5,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (shows.length > 2) _one(context, shows[2], size, 9, 0.1),
          if (many) _one(context, shows[1], size, -8, -0.1),
          _one(context, shows.first, size, many ? 3 : 0, many ? 0.04 : 0),
        ],
      ),
    );
  }

  Widget _one(
    BuildContext context,
    AggregatedItem show,
    double size,
    double degrees,
    double aside,
  ) {
    final url = amberPosterUrl(show, imageApi, width: 200);
    final corners = BorderRadius.circular(size * 0.14);
    final bare = ColoredBox(
      color: AppColorScheme.surfaceVariant,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Text(
            show.name,
            maxLines: 3,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: 8,
              height: 1.25,
              color: AppColorScheme.onBackground.withValues(alpha: 0.7),
            ),
          ),
        ),
      ),
    );
    return Transform.translate(
      offset: Offset(size * aside, 0),
      child: Transform.rotate(
        angle: degrees * math.pi / 180,
        child: Container(
          width: size,
          height: size * 1.5,
          decoration: BoxDecoration(
            borderRadius: corners,
            boxShadow: const [
              BoxShadow(
                color: Color(0x99000000),
                blurRadius: 5,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: corners,
            child: url == null
                ? bare
                : OfflineAwareImage(
                    imageUrl: url,
                    fit: BoxFit.cover,
                    placeholder: (_, _) => bare,
                    errorWidget: (_, _, _) => bare,
                  ),
          ),
        ),
      ),
    );
  }
}

/// What comes out on the day that was pressed. Gives back the one picked.
class _DaySheet extends StatelessWidget {
  final String title;
  final List<EpisodeDate> dates;
  final ShowCalendar calendar;

  const _DaySheet({
    required this.title,
    required this.dates,
    required this.calendar,
  });

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      14 + MediaQuery.paddingOf(context).bottom,
    ),
    children: [
      Center(
        child: Container(
          width: 38,
          height: 4,
          margin: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: AppColorScheme.onSurface.withValues(alpha: 0.28),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
      _Title(title),
      for (final date in dates)
        _DateRow(
          date: date,
          calendar: calendar,
          onOpen: (item) => Navigator.pop(context, item),
        ),
    ],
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

  /// Writes the day, for a list that isn't one day's.
  final bool dated;

  /// Opens the title. Its page comes up over this one without it.
  final ValueChanged<AggregatedItem>? onOpen;

  const _DateRow({
    required this.date,
    required this.calendar,
    this.dated = false,
    this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final locale = Localizations.localeOf(context).toString();
    final airs = date.airs;
    final out = !airs.isAfter(calendar.now);
    final when = dated
        ? '${airs.day} ${DateFormat.MMMM(locale).format(airs)}'
        : date.hasHour
        ? (GetIt.instance<UserPreferences>().get(UserPreferences.use24HourClock)
                    ? DateFormat.Hm(locale)
                    : DateFormat.jm(locale)
                ..useNativeDigits = false)
              .format(airs)
        : null;
    final here = date.here;
    final seen = here?.isPlayed ?? false;
    final image = amberBackdropUrl(date.show, calendar.imageApi, width: 400);
    final quiet = text.bodySmall?.copyWith(
      color: on.withValues(alpha: 0.6),
      height: 1.4,
    );
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => onOpen == null
          ? openAmberItem(context, here ?? date.show)
          : onOpen!(here ?? date.show),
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
                  if (date.startsSeason || out && !seen)
                    Text(
                      [
                        if (date.startsSeason) l10n.calendarNewSeason,
                        if (out && !seen)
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
