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
              _DateRow(date: dates[index], calendar: _calendar),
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

/// One month: its weeks, and on each day the cards of what comes out.
class _Month extends StatefulWidget {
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

  static const double _numberHeight = 28;
  static const double _gap = 12;

  @override
  State<_Month> createState() => _MonthState();
}

class _MonthState extends State<_Month> with SingleTickerProviderStateMixin {
  /// Deals the cards onto their days, one after the other.
  late final _deal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void dispose() {
    _deal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final weeks = CalendarDays.weeksOf(widget.month);
      final day = constraints.maxWidth / 7;
      final fit = widget.fitHeight;
      final room = fit == null
          ? double.infinity
          : (fit / weeks.length - _Month._numberHeight - _Month._gap) / 1.5;
      // Leaves two neighbors' leaning cards room beside each other.
      final card = math.max(24.0, math.min(math.min(day - 11, 72.0), room));
      final busy = [
        for (final week in weeks)
          for (final day in week)
            if (widget.calendar.on(day).isNotEmpty) day,
      ];
      if (busy.isNotEmpty && !_deal.isAnimating && _deal.value == 0) {
        if (MediaQuery.disableAnimationsOf(context)) {
          _deal.value = 1;
        } else {
          _deal.forward();
        }
      }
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
                      shows: _Coming.of(widget.calendar.on(day)),
                      calendar: widget.calendar,
                      inMonth: day.month == widget.month.month,
                      card: card,
                      // A week without anything keeps to its numbers.
                      height:
                          _Month._numberHeight +
                          (week.any(busy.contains)
                              ? card * 1.5 + _Month._gap
                              : 6),
                      dealt: _turnOf(busy.indexOf(day), busy.length),
                      node:
                          CalendarDays.isSameDate(day, widget.calendar.today) &&
                              day.month == widget.month.month
                          ? widget.todayNode
                          : null,
                      onOpen: widget.onOpen,
                    ),
                  ),
              ],
            ),
        ],
      );
    },
  );

  /// When the cards of the day that's [index] in line are dealt.
  Animation<double> _turnOf(int index, int of) {
    if (index < 0) return kAlwaysCompleteAnimation;
    final start = of < 2 ? 0.0 : 0.6 * index / (of - 1);
    return _deal.drive(CurveTween(curve: Interval(start, start + 0.4)));
  }
}

/// Everything one show lets out on a day, which is more than one episode when
/// a whole season comes at once.
class _Coming {
  final AggregatedItem show;
  final List<EpisodeDate> dates;

  const _Coming(this.show, this.dates);

  static List<_Coming> of(List<EpisodeDate> dates) {
    final byShow = <String, List<EpisodeDate>>{};
    for (final date in dates) {
      byShow.putIfAbsent(date.show.id, () => []).add(date);
    }
    return [
      for (final dates in byShow.values) _Coming(dates.first.show, dates),
    ];
  }

  bool get isSeen => dates.every((date) => date.here?.isPlayed ?? false);

  /// The first episode that's there and not watched, or any that's there.
  AggregatedItem? get here {
    final there = [for (final date in dates) ?date.here];
    return there.where((item) => !item.isPlayed).firstOrNull ??
        there.firstOrNull;
  }

  String label(AppLocalizations l10n) {
    final first = dates.first;
    final last = dates.last;
    return dates.length > 1 && first.season == last.season
        ? l10n.seasonEpisodeRangeLabel(
            first.season,
            first.episode,
            last.episode,
          )
        : l10n.seasonEpisodeLabel(first.season, first.episode);
  }
}

class _Day extends StatelessWidget {
  final DateTime day;
  final List<_Coming> shows;
  final ShowCalendar calendar;

  /// Not one of the neighbors' that fill the first and the last week.
  final bool inMonth;

  /// How wide a card on its own is.
  final double card;
  final double height;
  final Animation<double> dealt;
  final FocusNode? node;
  final ValueChanged<DateTime> onOpen;

  const _Day({
    required this.day,
    required this.shows,
    required this.calendar,
    required this.inMonth,
    required this.card,
    required this.height,
    required this.dealt,
    required this.node,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final isToday = CalendarDays.isSameDate(day, calendar.today);
    final busy = shows.isNotEmpty;
    final cell = SizedBox(
      height: height,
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
            _Hand(
              shows: shows,
              width: card,
              imageApi: calendar.imageApi,
              dealt: dealt,
              glows: isToday,
              // What was watched steps back, like the days of another month.
              strength: !inMonth
                  ? 0.35
                  : shows.every((one) => one.isSeen)
                  ? 0.45
                  : 1,
            ),
        ],
      ),
    );
    final locale = Localizations.localeOf(context).toString();
    return Semantics(
      button: busy,
      label: [
        DateFormat.MMMMEEEEd(locale).format(day),
        for (final one in shows) one.show.name,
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

/// The cards of one day, held like a hand in a card game: two that lean away
/// from each other, and how many more there are. One by itself stands straight.
class _Hand extends StatelessWidget {
  final List<_Coming> shows;
  final double width;
  final ImageApi imageApi;
  final Animation<double> dealt;
  final bool glows;
  final double strength;

  const _Hand({
    required this.shows,
    required this.width,
    required this.imageApi,
    required this.dealt,
    required this.glows,
    required this.strength,
  });

  static const double _lean = 9 * math.pi / 180;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: width * 1.5,
    child: AnimatedBuilder(
      animation: dealt,
      builder: (context, _) {
        final more = shows.length - 2;
        final two = shows.length > 1;
        return Opacity(
          opacity: strength * const Interval(0, 0.35).transform(dealt.value),
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (two) _card(shows[1], -1),
              _card(shows.first, two ? 1 : 0),
              if (more > 0)
                PositionedDirectional(
                  top: -3,
                  end: -5,
                  child: Transform.scale(
                    scale: const Interval(
                      0.7,
                      1,
                      curve: Curves.easeOutBack,
                    ).transform(dealt.value),
                    child: _More(more),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );

  /// [side] is which way it leans: -1 for left, 1 for right.
  Widget _card(_Coming one, int side) {
    final size = side == 0 ? width * 0.94 : width * 0.82;
    // It lands first and opens after, the one in front last.
    final landed = Curves.easeOutCubic.transform(
      Interval(side > 0 ? 0.1 : 0, 0.65).transform(dealt.value),
    );
    final opened = const Interval(
      0.45,
      1,
      curve: Curves.easeOutBack,
    ).transform(dealt.value);
    return Transform.translate(
      offset: Offset(size * 0.07 * side * opened, -width * 0.7 * (1 - landed)),
      child: Transform.rotate(
        angle: _lean * side * opened + 0.35 * (1 - landed),
        alignment: Alignment.bottomCenter,
        child: _Card(
          show: one.show,
          width: size,
          imageApi: imageApi,
          glows: glows,
        ),
      ),
    );
  }
}

/// How many cards are behind the two that show.
class _More extends StatelessWidget {
  final int count;

  const _More(this.count);

  @override
  Widget build(BuildContext context) => Container(
    height: 18,
    constraints: const BoxConstraints(minWidth: 18),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: AppColorScheme.accent,
      borderRadius: BorderRadius.circular(9),
      boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 4)],
    ),
    child: Text(
      '+$count',
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontSize: 11,
        height: 1.1,
        fontWeight: FontWeight.w800,
        color: AppColorScheme.onAccent,
      ),
    ),
  );
}

/// A show's poster as a playing card.
class _Card extends StatelessWidget {
  final AggregatedItem show;
  final double width;
  final ImageApi imageApi;
  final bool glows;

  const _Card({
    required this.show,
    required this.width,
    required this.imageApi,
    this.glows = false,
  });

  @override
  Widget build(BuildContext context) {
    final large = width > 100;
    final url = amberPosterUrl(show, imageApi, width: large ? 500 : 200);
    final corners = BorderRadius.circular(large ? 16 : width * 0.14);
    final bare = ColoredBox(
      color: AppColorScheme.surfaceVariant,
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(large ? 12 : 3),
          child: BidiText(
            show.name,
            maxLines: 3,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: large ? 15 : 8,
              height: 1.25,
              color: AppColorScheme.onBackground.withValues(alpha: 0.7),
            ),
          ),
        ),
      ),
    );
    return Container(
      width: width,
      height: width * 1.5,
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: const Color(0xA6000000),
            blurRadius: large ? 18 : 5,
            offset: Offset(0, large ? 8 : 2),
          ),
          if (glows)
            BoxShadow(
              color: AppColorScheme.accent.withValues(alpha: 0.5),
              blurRadius: 14,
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
    );
  }
}

/// The day that was pressed: its hand opened wide, with the card in front
/// named under it. Gives back the title that's opened.
class _DaySheet extends StatefulWidget {
  final String title;
  final List<EpisodeDate> dates;
  final ShowCalendar calendar;

  const _DaySheet({
    required this.title,
    required this.dates,
    required this.calendar,
  });

  @override
  State<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<_DaySheet>
    with SingleTickerProviderStateMixin {
  late final _shows = _Coming.of(widget.dates);

  /// Which card is in front, and between two while the hand moves.
  late final _at = AnimationController.unbounded(vsync: this);

  /// Opens the hand when the page comes up.
  late final _open = Tween(begin: 0.0, end: 1.0);
  int _front = 0;

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  void _bring(int index) {
    final to = index.clamp(0, _shows.length - 1);
    if (to != _front) {
      HapticFeedback.selectionClick();
      setState(() => _front = to);
    }
    _at.animateTo(
      to.toDouble(),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _pick() {
    final one = _shows[_front];
    Navigator.pop(context, one.here ?? one.show);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final on = AppColorScheme.onSurface;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final many = _shows.length > 1;
    return CallbackShortcuts(
      bindings: {
        if (many) ...{
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              _bring(_front + (rtl ? 1 : -1)),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _bring(_front + (rtl ? -1 : 1)),
        },
      },
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          bottom: 18 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: on.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: on, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 20),
            _hand(context, rtl),
            const SizedBox(height: 20),
            if (many) ...[_dots(), const SizedBox(height: 14)],
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: _words(l10n, _shows[_front]),
            ),
            const SizedBox(height: 18),
            AmberTvRing(
              child: FilledButton(
                autofocus: true,
                onPressed: _pick,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColorScheme.accent,
                  foregroundColor: AppColorScheme.onAccent,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 34,
                    vertical: 12,
                  ),
                ),
                child: Text(l10n.details),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hand(BuildContext context, bool rtl) {
    final size = MediaQuery.sizeOf(context);
    final width = math.min(
      math.min(size.width, 560) * 0.4,
      size.height * (amberTv ? 0.3 : 0.25),
    );
    // Cards later in line are on the side reading goes to.
    final way = rtl ? -1 : 1;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: _shows.length < 2
          ? null
          : (drag) => _at.value =
                (_at.value - way * (drag.primaryDelta ?? 0) / (width * 0.7))
                    .clamp(-0.3, _shows.length - 0.7),
      onHorizontalDragEnd: _shows.length < 2
          ? null
          : (drag) {
              final speed = drag.primaryVelocity ?? 0;
              _bring(
                speed.abs() > 300
                    ? _front + (speed < 0 ? way : -way)
                    : _at.value.round(),
              );
            },
      child: SizedBox(
        height: width * 1.5 + 14,
        width: double.infinity,
        child: TweenAnimationBuilder<double>(
          tween: _open,
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeOutBack,
          builder: (context, open, _) => AnimatedBuilder(
            animation: _at,
            builder: (context, _) {
              final at = _at.value;
              // The one in front is drawn last.
              final order = [for (var n = 0; n < _shows.length; n++) n]
                ..sort((a, b) => (b - at).abs().compareTo((a - at).abs()));
              return Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  for (final n in order)
                    if ((n - at).abs() < 3.5)
                      _held(n, (n - at) * way * open, width),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// One card, [off] places to the side of the one in front.
  Widget _held(int n, double off, double width) {
    final far = off.abs();
    final one = _shows[n];
    return Transform.rotate(
      angle: off * 11 * math.pi / 180,
      // The fingers that hold the hand are well below it.
      origin: Offset(0, width * 1.9),
      child: Transform.scale(
        scale: 1 - 0.1 * math.min(far, 1),
        child: Semantics(
          button: true,
          selected: n == _front,
          label: one.show.name,
          excludeSemantics: true,
          child: GestureDetector(
            onTap: () => n == _front ? _pick() : _bring(n),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                AppColorScheme.surface.withValues(
                  alpha: math.min(0.55, far * 0.45),
                ),
                BlendMode.srcATop,
              ),
              child: _Card(
                show: one.show,
                width: width,
                imageApi: widget.calendar.imageApi,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dots() => ExcludeSemantics(
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var n = 0; n < _shows.length; n++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: n == _front ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: n == _front
                  ? AppColorScheme.accent
                  : AppColorScheme.onSurface.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    ),
  );

  Widget _words(AppLocalizations l10n, _Coming one) {
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onSurface;
    final date = one.dates.first;
    final out = !date.airs.isAfter(widget.calendar.now);
    final status = [
      if (date.startsSeason) l10n.calendarNewSeason,
      if (out && !one.isSeen)
        one.here != null ? l10n.calendarReady : l10n.calendarNotHere,
    ].join(' · ');
    return Padding(
      key: ValueKey(one.show.id),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          BidiText(
            one.show.name,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: text.titleLarge?.copyWith(
              color: on,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            [
              one.label(l10n),
              if (date.hasHour) _hour(context, date.airs),
            ].join(' · '),
            textAlign: TextAlign.center,
            style: text.bodyLarge?.copyWith(
              color: on.withValues(alpha: 0.65),
              height: 1.4,
            ),
          ),
          // Keeps its line, so the button stays where it is.
          Text(
            status,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(
              color: AppColorScheme.accent,
              fontWeight: FontWeight.w600,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// The hour in the viewer's own way of writing it.
String _hour(BuildContext context, DateTime at) {
  final locale = Localizations.localeOf(context).toString();
  final form =
      GetIt.instance<UserPreferences>().get(UserPreferences.use24HourClock)
      ? DateFormat.Hm(locale)
      : DateFormat.jm(locale);
  return (form..useNativeDigits = false).format(at);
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

/// An episode that came out: the show's picture, which one and on what day.
class _DateRow extends StatelessWidget {
  final EpisodeDate date;
  final ShowCalendar calendar;

  const _DateRow({required this.date, required this.calendar});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final locale = Localizations.localeOf(context).toString();
    final airs = date.airs;
    final out = !airs.isAfter(calendar.now);
    final when = '${airs.day} ${DateFormat.MMMM(locale).format(airs)}';
    final here = date.here;
    final seen = here?.isPlayed ?? false;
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
                      when,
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
