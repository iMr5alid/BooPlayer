import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi;

import '../../../booplayer/genre_names.dart';
import '../../../booplayer/watch_summary.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_surface.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/offline_aware_image.dart';

/// Tells the viewer's year a page at a time.
Future<void> showYearStory(
  BuildContext context, {
  required int year,
  required WatchSummary summary,
  required AggregatedItem? face,
  required ImageApi imageApi,
}) => Navigator.of(context, rootNavigator: true).push(
  PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 320),
    transitionsBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (_, _, _) => AmberYearStory(
      year: year,
      summary: summary,
      face: face,
      imageApi: imageApi,
    ),
  ),
);

/// What one page says: a line, the number or name it's about, and a line
/// under it.
typedef _Page = ({IconData icon, String over, String big, String? under});

class AmberYearStory extends StatefulWidget {
  final int year;
  final WatchSummary summary;
  final AggregatedItem? face;
  final ImageApi imageApi;

  const AmberYearStory({
    super.key,
    required this.year,
    required this.summary,
    required this.face,
    required this.imageApi,
  });

  @override
  State<AmberYearStory> createState() => _AmberYearStoryState();
}

class _AmberYearStoryState extends State<AmberYearStory>
    with SingleTickerProviderStateMixin {
  int _page = 0;

  /// How far the page being told has got. It turns by itself at the end.
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..addStatusListener(_onTold);

  List<_Page> _pages = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_time.forward());
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  void _onTold(AnimationStatus status) {
    // The last page waits for the viewer.
    if (status == AnimationStatus.completed && _page < _pages.length - 1) {
      _go(1);
    }
  }

  void _go(int by) {
    final next = _page + by;
    if (next >= _pages.length) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _page = next < 0 ? 0 : next);
    unawaited(_time.forward(from: 0));
  }

  /// A remote turns the pages with its sides and its middle.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key ==
            (rtl
                ? LogicalKeyboardKey.arrowLeft
                : LogicalKeyboardKey.arrowRight)) {
      _go(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowLeft) {
      _go(-1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  List<_Page> _tell(AppLocalizations l10n, String locale) {
    final summary = widget.summary;
    final show = summary.topShow;
    final day = summary.longestDay;
    final month = summary.busiestMonth;
    final genre = summary.genres.firstOrNull;
    return [
      (
        icon: Icons.schedule_rounded,
        over: l10n.meYear(widget.year.toString()),
        big: amberRuntime(l10n, summary.time),
        under: l10n.yearTimeNote,
      ),
      (
        icon: Icons.movie_filter_rounded,
        over: l10n.yearWatched,
        big: l10n.homeTitles(summary.titles),
        under: l10n.yearSplit(summary.movies, summary.episodes),
      ),
      if (show != null && show.episodes > 1)
        (
          icon: Icons.favorite_rounded,
          over: l10n.yearTopShow,
          big: show.name,
          under: l10n.yearEpisodes(show.episodes),
        ),
      if (genre != null)
        (
          icon: Icons.theater_comedy_rounded,
          over: l10n.yearTopGenre,
          big: genreWords(genre.name, l10n.localeName),
          under: l10n.yearShare((genre.share * 100).round()),
        ),
      if (day != null && month != null)
        (
          icon: Icons.local_fire_department_rounded,
          over: l10n.yearLongestDay,
          big: '${day.day.day} ${DateFormat.MMMM(locale).format(day.day)}',
          under: [
            amberRuntime(l10n, day.time),
            l10n.yearBusiestMonth(
              DateFormat.MMMM(locale).format(DateTime(widget.year, month)),
            ),
          ].join('\n'),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    _pages = _tell(l10n, locale);
    final page = _pages[_page];
    final face = widget.face;
    // Not the poster, which has words of its own.
    final image = face == null ? null : amberBackdropUrl(face, widget.imageApi);
    final still = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      backgroundColor: AppColorScheme.background,
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // Held, a page waits.
          onLongPressStart: (_) => _time.stop(),
          onLongPressEnd: (_) => unawaited(_time.forward()),
          onTapUp: (details) {
            final width = MediaQuery.sizeOf(context).width;
            final rtl = Directionality.of(context) == TextDirection.rtl;
            final x = details.globalPosition.dx;
            final back = rtl ? x > width * 0.7 : x < width * 0.3;
            _go(back ? -1 : 1);
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (image != null)
                OfflineAwareImage(
                  imageUrl: image,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => const SizedBox.shrink(),
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColorScheme.background.withValues(alpha: 0.6),
                      AppColorScheme.background.withValues(alpha: 0.8),
                      AppColorScheme.background,
                    ],
                  ),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
                  child: Column(
                    children: [
                      AnimatedBuilder(
                        animation: _time,
                        builder: (context, _) => Row(
                          spacing: 5,
                          children: [
                            for (var i = 0; i < _pages.length; i++)
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: LinearProgressIndicator(
                                    minHeight: 3,
                                    color: on,
                                    backgroundColor: on.withValues(alpha: 0.25),
                                    value: i < _page
                                        ? 1
                                        : i == _page
                                        ? _time.value
                                        : 0,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: AmberIconButton(
                          icon: Icons.close_rounded,
                          tooltip: l10n.close,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: Duration(milliseconds: still ? 0 : 460),
                          switchInCurve: Curves.easeOutCubic,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position: Tween(
                                    begin: const Offset(0, 0.08),
                                    end: Offset.zero,
                                  ).animate(animation),
                                  child: child,
                                ),
                              ),
                          child: Column(
                            key: ValueKey(_page),
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                page.icon,
                                size: 60,
                                color: AppColorScheme.accent,
                              ),
                              const SizedBox(height: 22),
                              Text(
                                page.over,
                                textAlign: TextAlign.center,
                                style: text.titleLarge?.copyWith(
                                  color: on.withValues(alpha: 0.8),
                                ),
                              ),
                              const SizedBox(height: 10),
                              BidiText(
                                page.big,
                                textAlign: TextAlign.center,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: text.displaySmall?.copyWith(
                                  color: on,
                                  fontWeight: FontWeight.w800,
                                  height: 1.25,
                                ),
                              ),
                              if (page.under case final under?) ...[
                                const SizedBox(height: 14),
                                Text(
                                  under,
                                  textAlign: TextAlign.center,
                                  style: text.titleMedium?.copyWith(
                                    color: on.withValues(alpha: 0.7),
                                    height: 1.6,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
