import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/feelings.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/screens/amber/amber_tv_surprise.dart';
import 'package:moonfin/ui/widgets/amber/amber_cards.dart';
import 'package:moonfin/ui/widgets/amber/tv_hero.dart';
import 'package:moonfin/ui/widgets/overlay_sheet.dart';
import 'package:moonfin/ui/widgets/shuffle_options_dialog.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart' show AppScope;
import 'package:server_emby/server_emby.dart' show EmbyImageApi;

AggregatedItem _film(int at, {double rating = 8}) => AggregatedItem(
  id: 'm$at',
  serverId: 's',
  rawData: {
    'Name': 'Film $at',
    'Type': 'Movie',
    'CommunityRating': rating,
    'BackdropImageTags': ['b'],
    'Genres': ['Thriller'],
  },
);

void main() {
  late List<(ShuffleAnswers, List<String>?)> asked;
  late ShufflePicks picks;
  var fails = false;

  setUp(() {
    AppScope.current = const AppScope.embyPlayer();
    PlatformDetection.setTvMode(true);
    asked = [];
    fails = false;
    picks = ShufflePicks(
      [_film(1, rating: 3), for (var i = 2; i <= 6; i++) _film(i)],
      6,
      const [],
    );
  });
  tearDown(() {
    PlatformDetection.setTvMode(false);
    AppScope.current = const AppScope.everything();
  });

  Future<void> open(WidgetTester tester, {String language = 'ar'}) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AmberTvSurprise(
          imageApi: EmbyImageApi(() => 'https://media.example'),
          source: (
            genres: (_) async => ['Thriller', 'Comedy', 'Horror', 'Talk Show'],
            sample: () async => [for (var i = 1; i <= 4; i++) _film(i)],
            picks: (answers, genres) async {
              asked.add((answers, genres));
              if (fails) throw Exception('offline');
              return picks;
            },
            whole: (item) async => item,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  const left = LogicalKeyboardKey.arrowLeft;
  const right = LogicalKeyboardKey.arrowRight;
  const down = LogicalKeyboardKey.arrowDown;
  const enter = LogicalKeyboardKey.enter;

  String shown(WidgetTester tester) =>
      tester.widget<TvHeroWords>(find.byType(TvHeroWords)).item.id;

  testWidgets('a film, its length and a feeling, and then a title', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('وش تبي تشوف؟'), findsOneWidget);
    await press(tester, enter);
    expect(find.text('كم عندك وقت؟'), findsOneWidget);
    await press(tester, left);
    await press(tester, enter);
    expect(find.text('وش تبي تحس فيه؟'), findsOneWidget);
    // Only what the server has something of, and the way out of choosing.
    expect(find.byType(AmberTileCard), findsNWidgets(4));
    expect(find.text('إثارة'), findsOneWidget);
    expect(find.text('رومانسية'), findsNothing);
    await press(tester, enter);
    expect(asked.single.$1, {
      ShuffleStep.type: 'movie',
      ShuffleStep.time: 'normal',
      ShuffleStep.seen: 'new',
    });
    expect(asked.single.$2, ['Thriller']);
    // The one rated 3 waits for the others.
    expect(shown(tester), 'm2');

    // Another one, without asking again.
    await press(tester, left);
    await press(tester, left);
    await press(tester, enter);
    expect(shown(tester), 'm3');
    expect(asked, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the remote stays with the page when a card asks for it', (
    tester,
  ) async {
    await open(tester);
    FocusManager.instance.primaryFocus!.nextFocus();
    await tester.pumpAndSettle();
    await press(tester, enter);
    expect(find.text('كم عندك وقت؟'), findsOneWidget);
    // The first press after the cards changed counts too.
    await press(tester, left);
    await press(tester, enter);
    await press(tester, enter);
    expect(asked.single.$1[ShuffleStep.time], 'normal');
  });

  testWidgets('a show is asked about otherwise, and any feeling will do', (
    tester,
  ) async {
    await open(tester, language: 'en');
    await press(tester, right);
    await press(tester, enter);
    expect(find.text('A new show, or one you started?'), findsOneWidget);
    await press(tester, enter);
    await press(tester, right);
    await press(tester, right);
    await press(tester, right);
    await press(tester, right);
    await press(tester, enter);
    expect(asked.single.$1, {
      ShuffleStep.type: 'show',
      ShuffleStep.progress: 'new',
    });
    expect(asked.single.$2, isNull);
  });

  testWidgets('Back goes one question back, and leaves from the first', (
    tester,
  ) async {
    await open(tester);
    expect(InlineBackInterceptor.handleBack(), isFalse);
    await press(tester, enter);
    await press(tester, left);
    await press(tester, enter);
    expect(InlineBackInterceptor.handleBack(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('كم عندك وقت؟'), findsOneWidget);
    // On the answer that was given.
    await press(tester, enter);
    await press(tester, down);
    await press(tester, enter);
    expect(asked.single.$1[ShuffleStep.time], 'normal');
    expect(InlineBackInterceptor.handleBack(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('وش تبي تحس فيه؟'), findsOneWidget);
  });

  testWidgets('says when nothing fits, and when nothing came', (tester) async {
    picks = const ShufflePicks([], 0, []);
    await open(tester, language: 'en');
    await press(tester, enter);
    await press(tester, enter);
    await press(tester, enter);
    expect(find.text('Start over'), findsOneWidget);
    await press(tester, enter);
    expect(find.text('What do you want to watch?'), findsOneWidget);
    fails = true;
    await press(tester, enter);
    await press(tester, enter);
    await press(tester, enter);
    expect(find.text('Retry'), findsOneWidget);
  });

  test('every feeling finds its genres in either language', () {
    const own = {
      Feeling.thrills: ['Thriller', 'إثارة'],
      Feeling.laughs: ['Comedy', 'كوميديا'],
      Feeling.rush: ['Action', 'Action & Adventure', 'حركة'],
      Feeling.mystery: ['Crime', 'Mystery', 'غموض'],
      Feeling.scares: ['Horror', 'رعب'],
      Feeling.romance: ['Romance', 'رومانسية'],
      Feeling.moved: ['Drama', 'دراما'],
      Feeling.otherWorld: ['Sci-Fi & Fantasy', 'Science Fiction', 'خيال علمي'],
      Feeling.adventure: ['Adventure', 'مغامرات'],
      Feeling.family: ['Family', 'Animation', 'عائلي'],
      Feeling.curious: ['Documentary', 'History', 'وثائقي'],
    };
    expect(own.keys, unorderedEquals(Feeling.values));
    own.forEach((feeling, genres) => expect(feeling.among(genres), genres));
    expect(Feeling.thrills.among(['Comedy']), isEmpty);
  });
}
