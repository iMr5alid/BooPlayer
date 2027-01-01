import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/booplayer/show_calendar.dart';
import 'package:moonfin/booplayer/watch_summary.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/viewmodels/amber_me_view_model.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/amber/amber_year_story.dart';
import 'package:moonfin/ui/screens/calendar/amber_calendar_view.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Images extends Fake implements ImageApi {
  @override
  dynamic noSuchMethod(Invocation invocation) => 'https://media.example/x';
}

/// A calendar with dates that were worked out already.
class _Calendar extends ChangeNotifier implements ShowCalendar {
  @override
  final DateTime now = DateTime(2026, 12, 31, 21);
  @override
  DateTime get today => DateTime(2026, 12, 31);
  @override
  List<EpisodeDate> dates = [];
  @override
  List<EpisodeDate> waiting = [];
  @override
  List<ComingSeason> comingSeasons = [];
  @override
  bool isLoading = false;
  @override
  bool failed = false;
  @override
  int followed = 0;
  @override
  ImageApi get imageApi => _Images();
  int loads = 0;

  @override
  Future<void> load({bool refresh = false}) async => loads++;

  @override
  List<EpisodeDate> get upcoming => [
    for (final date in dates)
      if (date.airs.isAfter(now)) date,
  ];

  @override
  List<EpisodeDate> get nextOfEach => upcoming;

  @override
  List<EpisodeDate> on(DateTime day) => [
    for (final date in dates)
      if (CalendarDays.isSameDate(date.day, day)) date,
  ];
}

AggregatedItem _show(String name) => AggregatedItem(
  id: name,
  serverId: 's',
  rawData: {'Id': name, 'Name': name, 'Type': 'Series'},
);

EpisodeDate _date(String show, int season, int episode, DateTime airs) =>
    EpisodeDate(
      show: _show(show),
      season: season,
      episode: episode,
      name: null,
      airs: airs,
    );

class _NoClient extends Fake implements MediaServerClient {}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance.registerSingleton<UserPreferences>(UserPreferences(store));
  });
  tearDown(GetIt.instance.reset);

  Future<AppLocalizations> pump(
    WidgetTester tester,
    Widget page, {
    String language = 'ar',
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(body: page),
      ),
    );
    await tester.pump();
    return lookupAppLocalizations(Locale(language));
  }

  test("the year's summary is offered in December alone", () {
    for (var month = 1; month <= 12; month++) {
      final vm = AmberMeViewModel(
        _NoClient(),
        calendar: ShowCalendar(_NoClient()),
        clock: () => DateTime(2026, month, 15),
      );
      addTearDown(vm.dispose);
      expect(vm.isYearEnd, month == 12, reason: '$month');
    }
  });

  group('the calendar', () {
    late _Calendar calendar;
    setUp(() => calendar = _Calendar());

    testWidgets('puts a television\'s remote on today', (tester) async {
      AppScope.current = const AppScope.embyPlayer();
      PlatformDetection.setInterfaceLayout(InterfaceLayout.tv);
      addTearDown(() {
        AppScope.current = const AppScope.everything();
        PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic);
      });
      await pump(tester, AmberCalendarView(calendar: calendar));
      await tester.pump(const Duration(milliseconds: 300));
      final day = find.ancestor(
        of: find.text('${calendar.today.day}').first,
        matching: find.byType(InkWell),
      );
      expect(tester.widget<InkWell>(day).focusNode?.hasFocus, isTrue);
    });

    /// The day [number], with everything drawn on it.
    Finder day(int number) =>
        find.ancestor(of: find.text('$number'), matching: find.byType(InkWell));

    testWidgets('opens what comes out on a day that is tapped', (tester) async {
      calendar
        ..followed = 2
        ..dates = [
          _date('Patience', 3, 1, DateTime(2027, 1, 1)),
          _date('Dragons', 2, 4, DateTime(2027, 1, 1, 20, 45)),
        ]
        ..comingSeasons = [(show: _show('Foxes'), season: 4)];
      final l10n = await pump(tester, AmberCalendarView(calendar: calendar));

      expect(calendar.loads, 1);
      expect(find.text(l10n.calendarComingSeasons), findsOneWidget);
      expect(
        day(30),
        findsNothing,
        reason: 'a day with nothing on it has nothing to press',
      );
      await tester.tap(day(1).last);
      await tester.pumpAndSettle();
      expect(find.textContaining(l10n.calendarTomorrow), findsOneWidget);
      expect(find.text(l10n.calendarNewSeason), findsOneWidget);
      expect(
        find.textContaining('00:00'),
        findsNothing,
        reason: 'an hour nobody gave is not shown',
      );

      // The other card of the day is a swipe away.
      await tester.fling(
        find.bySemanticsLabel('Patience').first,
        const Offset(120, 0),
        900,
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.calendarNewSeason), findsNothing);
      expect(
        find.textContaining(l10n.seasonEpisodeLabel(2, 4)),
        findsOneWidget,
      );
      expect(find.textContaining('8:45'), findsOneWidget);

      // And back with a press on it.
      await tester.tapAt(
        tester.getCenter(find.bySemanticsLabel('Patience').first) +
            const Offset(50, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.calendarNewSeason), findsOneWidget);
    });

    testWidgets('holds two cards on a day, and counts the rest', (
      tester,
    ) async {
      calendar
        ..followed = 4
        ..dates = [
          for (var n = 1; n <= 8; n++)
            _date('Whole season', 2, n, DateTime(2026, 12, 10)),
          _date('Two', 1, 1, DateTime(2026, 12, 10)),
          _date('One', 1, 1, DateTime(2026, 12, 15)),
          _date('Pair', 1, 1, DateTime(2026, 12, 17)),
          _date('Other', 1, 1, DateTime(2026, 12, 17)),
          _date('Three', 1, 1, DateTime(2026, 12, 20)),
          _date('Four', 1, 1, DateTime(2026, 12, 20)),
          _date('Five', 1, 1, DateTime(2026, 12, 20)),
          _date('Six', 1, 1, DateTime(2026, 12, 20)),
        ];
      final l10n = await pump(tester, AmberCalendarView(calendar: calendar));
      await tester.pumpAndSettle();
      expect(find.text('+2'), findsOneWidget);
      expect(
        find.textContaining('+'),
        findsOneWidget,
        reason: 'a season on one day is one card, and two need no number',
      );
      expect(find.text('Three'), findsOneWidget);
      expect(find.text('Four'), findsOneWidget);
      expect(find.text('Five'), findsNothing);

      await tester.tap(day(10).first);
      await tester.pumpAndSettle();
      expect(
        find.textContaining(l10n.seasonEpisodeRangeLabel(2, 1, 8)),
        findsOneWidget,
      );
      expect(find.text(l10n.details), findsOneWidget);
    });

    testWidgets('turns its months, as far as there are dates', (tester) async {
      calendar
        ..followed = 1
        ..dates = [_date('Patience', 3, 2, DateTime(2027, 1, 7, 20, 45))];
      await pump(tester, AmberCalendarView(calendar: calendar));
      expect(find.text('ديسمبر 2026'), findsOneWidget);

      // The next month comes in from the left where reading goes that way.
      await tester.fling(find.text('15'), const Offset(200, 0), 900);
      await tester.pumpAndSettle();
      expect(find.text('يناير 2027'), findsOneWidget);
      expect(day(7), findsOneWidget);

      await tester.fling(find.text('15'), const Offset(-200, 0), 900);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(find.text('نوفمبر 2026'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(find.text('نوفمبر 2026'), findsOneWidget);

      await tester.tap(find.text('نوفمبر 2026'));
      await tester.pumpAndSettle();
      expect(find.text('ديسمبر 2026'), findsOneWidget);
    });

    testWidgets('starts its weeks on Sunday, on the right in Arabic', (
      tester,
    ) async {
      await pump(tester, AmberCalendarView(calendar: calendar));
      // December 6th, 2026 is a Sunday.
      final sunday = tester.getCenter(find.text('6'));
      expect(sunday.dx, greaterThan(tester.getCenter(find.text('7')).dx));
      expect(sunday.dx, moreOrLessEquals(tester.getCenter(find.text('ح')).dx));
      expect(sunday.dy, moreOrLessEquals(tester.getCenter(find.text('12')).dy));
    });

    testWidgets('tells following nothing from having missed nothing', (
      tester,
    ) async {
      final l10n = await pump(tester, AmberCalendarView(calendar: calendar));
      expect(find.text(l10n.calendarFollowNothing), findsOneWidget);
      calendar
        ..followed = 3
        ..notifyListeners();
      await tester.pump();
      expect(find.text(l10n.calendarCaughtUp), findsOneWidget);
      calendar
        ..failed = true
        ..notifyListeners();
      await tester.pump();
      expect(find.text(l10n.failedToLoad), findsOneWidget);
    });

    for (final language in ['ar', 'en']) {
      testWidgets('fits large text in $language', (tester) async {
        calendar
          ..followed = 1
          ..waiting = [
            _date('A name that goes on and on', 1, 1, DateTime(2026, 12, 30)),
          ]
          ..dates = [
            _date(
              'A name that goes on and on',
              1,
              12,
              DateTime(2027, 1, 7, 20),
            ),
          ]
          ..comingSeasons = [(show: _show('Dragons'), season: 4)];
        await pump(
          tester,
          AmberCalendarView(calendar: calendar),
          language: language,
          textScale: 1.6,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('the year', () {
    final summary = WatchSummary.of([
      for (var n = 1; n <= 3; n++)
        AggregatedItem(
          id: 'e$n',
          serverId: 's',
          rawData: {
            'Id': 'e$n',
            'Type': 'Episode',
            'SeriesId': 'one',
            'SeriesName': 'Patience',
            'Genres': ['Drama'],
            'RunTimeTicks': 50 * 600000000,
            'UserData': {
              'Played': true,
              'LastPlayedDate': DateTime(2026, 3, 5, 20).toIso8601String(),
            },
          },
        ),
    ]);

    testWidgets('turns its pages by itself and waits on the last', (
      tester,
    ) async {
      final l10n = await pump(
        tester,
        AmberYearStory(
          year: 2026,
          summary: summary,
          face: null,
          imageApi: _Images(),
        ),
      );
      expect(find.text(l10n.meYear('2026')), findsOneWidget);
      for (final over in [
        l10n.yearWatched,
        l10n.yearTopShow,
        l10n.yearTopGenre,
        l10n.yearLongestDay,
      ]) {
        await tester.pump(const Duration(seconds: 6, milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text(over), findsOneWidget);
      }
      await tester.pump(const Duration(seconds: 20));
      expect(find.text(l10n.yearLongestDay), findsOneWidget);
    });

    testWidgets('a tap goes on, and back near the edge it reads from', (
      tester,
    ) async {
      final l10n = await pump(
        tester,
        AmberYearStory(
          year: 2026,
          summary: summary,
          face: null,
          imageApi: _Images(),
        ),
      );
      await tester.tapAt(const Offset(40, 600));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text(l10n.yearWatched), findsOneWidget);
      await tester.tapAt(const Offset(370, 600));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text(l10n.meYear('2026')), findsOneWidget);
    });
  });
}
