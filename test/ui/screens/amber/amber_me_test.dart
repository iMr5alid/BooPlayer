import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/personal_marks.dart';
import 'package:moonfin/booplayer/show_calendar.dart';
import 'package:moonfin/booplayer/watch_history.dart';
import 'package:moonfin/booplayer/watch_summary.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/services/amber_catalog.dart';
import 'package:moonfin/data/viewmodels/amber_me_view_model.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/ui/screens/amber/amber_history.dart';
import 'package:moonfin/ui/screens/amber/amber_me_screen.dart';
import 'package:moonfin/ui/widgets/amber/amber_surface.dart';
import 'package:moonfin/ui/widgets/bottom_nav/bottom_nav_tab.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart';

import '../../widgets/bottom_nav/bottom_nav_fakes.dart';

class _Images extends Fake implements ImageApi {
  @override
  dynamic noSuchMethod(Invocation invocation) => 'https://media.example/x';
}

class _Catalog extends Fake implements AmberCatalog {
  @override
  ImageApi get imageApi => _Images();
}

class _Calendar extends ChangeNotifier implements ShowCalendar {
  @override
  List<EpisodeDate> get nextOfEach => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Me extends ChangeNotifier implements AmberMeViewModel {
  _Me(List<AggregatedItem> watched)
    : all = WatchSummary.of(watched),
      history = historyOf(watched);

  @override
  final AmberCatalog catalog = _Catalog();
  @override
  final ShowCalendar calendar = _Calendar();
  @override
  final WatchSummary all;
  @override
  WatchSummary? get year => null;
  @override
  final List<WatchedStretch> history;
  @override
  List<AggregatedItem> get recent => const [];
  @override
  bool get isYearEnd => false;
  @override
  bool get isLoading => false;
  @override
  Future<void> load({bool refresh = false}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AggregatedItem _film(int n, {int month = 1}) => AggregatedItem(
  id: 'film-$n',
  serverId: 's',
  rawData: {
    'Id': 'film-$n',
    'Name': 'Film $n',
    'Type': 'Movie',
    'ProductionYear': 2000 + n,
    'RunTimeTicks': 36000000000,
    'UserData': {'LastPlayedDate': '2026-0$month-15T12:00:00Z'},
  },
);

AggregatedItem _episode(int season, int number) => AggregatedItem(
  id: 'e-$season-$number',
  serverId: 's',
  rawData: {
    'Id': 'e-$season-$number',
    'Name': 'Episode $number',
    'Type': 'Episode',
    'SeriesName': 'House of Wind',
    'SeriesId': 'show',
    'ParentIndexNumber': season,
    'IndexNumber': number,
  },
);

void main() {
  setUp(() async {
    AppScope.current = const AppScope.embyPlayer();
    PersonalMarks.instance.reset();
    await setUpBottomNav(style: BottomNavbarStyle.split);
  });
  tearDown(() async {
    await tearDownBottomNav();
    PersonalMarks.instance.reset();
    AppScope.current = const AppScope.everything();
  });

  Future<AppLocalizations> pump(
    WidgetTester tester,
    List<AggregatedItem> watched, {
    String language = 'ar',
    double textScale = 1,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final me = _Me(watched);
    addTearDown(me.dispose);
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
        home: AmberMeScreen(viewModel: me),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    return lookupAppLocalizations(Locale(language));
  }

  Future<void> open(WidgetTester tester, String tab) async {
    await tester.tap(find.text(tab));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('sums the watching up in one line, and leads on from there', (
    tester,
  ) async {
    final l10n = await pump(tester, [
      _film(1),
      for (var i = 1; i < 4; i++) _episode(1, i),
    ]);
    expect(
      find.textContaining('${l10n.meViews(4)} · ${l10n.homeTitles(2)}'),
      findsOneWidget,
    );
    for (final place in [
      l10n.calendar,
      l10n.shufflePickSurprise,
      l10n.meAccounts,
    ]) {
      expect(find.text(place), findsOneWidget);
    }
    expect(find.byTooltip(l10n.settings), findsOneWidget);
  });

  group('On a TV', () {
    setUp(() => PlatformDetection.setInterfaceLayout(InterfaceLayout.tv));

    testWidgets('the remote shows where it is, line by line', (tester) async {
      final l10n = await pump(tester, [
        _film(1),
        for (var i = 1; i < 4; i++) _episode(1, i),
      ], size: const Size(1150, 647));
      bool ringOn(String label) => tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.ancestor(
                of: find.byTooltip(label),
                matching: find.byType(AmberTvRing),
              ),
              matching: find.byType(DecoratedBox),
            ),
          )
          .any(
            (box) =>
                (box.decoration as BoxDecoration).border?.top.color ==
                AppColorScheme.accent,
          );

      Color? face() => tester
          .widgetList<BottomNavAvatar>(find.byType(BottomNavAvatar))
          .singleWhere((avatar) => avatar.size == 112)
          .ring;

      expect(ringOn(l10n.calendar), isFalse);
      expect(face(), AppColorScheme.accent);
      // From the avatar down to the round buttons, and across them.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 300));
      final places = [l10n.calendar, l10n.shufflePickSurprise, l10n.meAccounts];
      expect(places.where(ringOn), hasLength(1));
      expect(face(), isNot(AppColorScheme.accent));
      final first = places.singleWhere(ringOn);
      await tester.sendKeyEvent(
        first == places.last
            ? LogicalKeyboardKey.arrowRight
            : LogicalKeyboardKey.arrowLeft,
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(places.where(ringOn), hasLength(1));
      expect(places.singleWhere(ringOn), isNot(first));
    });
  });

  testWidgets('names a film and the episodes of a season', (tester) async {
    final l10n = await pump(tester, [
      _film(1),
      _episode(1, 7),
      for (var i = 1; i < 6; i++) _episode(2, i),
      _episode(3, 1),
      _episode(3, 2),
      _episode(4, 1),
      _episode(4, 9),
      _episode(0, 3),
    ]);
    await open(tester, l10n.meHistory);
    for (final line in [
      '${l10n.movie} · 2001',
      'الموسم 1 · الحلقة 7',
      'الموسم 2 · الحلقات 1 إلى 5',
      'الموسم 3 · الحلقتان 1 و2',
      'الموسم 4 · حلقتان',
      '${l10n.specials} · الحلقة 3',
    ]) {
      await tester.scrollUntilVisible(
        find.text(line),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(line), findsOneWidget, reason: line);
    }
    expect(find.text(l10n.meFullHistory), findsNothing);
  });

  testWidgets('the whole history is a page of its own, by month', (
    tester,
  ) async {
    final l10n = await pump(tester, [
      for (var i = 0; i < 20; i++) _film(i, month: i < 2 ? 6 : 5),
    ]);
    await open(tester, l10n.meHistory);
    await tester.scrollUntilVisible(
      find.text(l10n.meFullHistory),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text(l10n.meFullHistory));
    await tester.pump();
    await tester.tap(find.text(l10n.meFullHistory));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final page = find.byType(AmberHistoryScreen);
    expect(page, findsOneWidget);
    expect(
      find.descendant(of: page, matching: find.text('يونيو 2026')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: page, matching: find.text('مايو 2026')),
      findsOneWidget,
    );
  });

  testWidgets('ratings says how to fill it, then lists what was marked', (
    tester,
  ) async {
    final l10n = await pump(tester, [_film(1)]);
    await open(tester, l10n.ratings);
    expect(find.text(l10n.meNoRatings), findsOneWidget);
    expect(find.text(l10n.searchYourLibrary), findsOneWidget);

    await PersonalMarks.instance.setStars(_film(5), 4);
    await PersonalMarks.instance.toggleLike(_film(6));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(l10n.meNoRatings), findsNothing);
    expect(find.text('Film 5'), findsWidgets);
    expect(find.text('Film 6'), findsWidgets);
  });

  for (final language in ['ar', 'en']) {
    testWidgets('fits large text in $language', (tester) async {
      final l10n = await pump(
        tester,
        [_film(1), for (var i = 1; i < 14; i++) _episode(i, 1)],
        language: language,
        textScale: 1.6,
      );
      await open(tester, l10n.meHistory);
      await open(tester, l10n.ratings);
      expect(tester.takeException(), isNull);
    });
  }
}
