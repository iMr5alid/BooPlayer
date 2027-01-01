import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/booplayer/wait_games.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/services/download_service.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/amber/wait_games_screen.dart';
import 'package:server_core/server_core.dart' hide ImageType;
import 'package:shared_preferences/shared_preferences.dart';

class _Images extends Fake implements ImageApi {
  @override
  dynamic noSuchMethod(Invocation invocation) => 'https://media.example/x';
}

class _Downloads extends ChangeNotifier implements DownloadService {
  Map<String, DownloadProgress> running = {};

  @override
  Map<String, DownloadProgress> get activeDownloads => running;

  @override
  AggregatedItem? itemOf(String itemId) => null;

  void show(Map<String, DownloadProgress> downloads) {
    running = downloads;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AggregatedItem _film(int n) => AggregatedItem(
  id: 'f$n',
  serverId: 's',
  rawData: {
    'Id': 'f$n',
    'Name': 'Film $n',
    'Type': 'Movie',
    'ImageTags': {'Primary': 'p$n'},
    'BackdropImageTags': ['b$n'],
  },
);

void main() {
  group('guessing', () {
    test('asks each title once, with the right answer among four', () {
      final rounds = GuessRound.deal(
        List.generate(20, (n) => 'T$n'),
        math.Random(1),
        nameOf: (t) => t,
      );
      expect(rounds, hasLength(10));
      expect({for (final r in rounds) r.answer}, hasLength(10));
      for (final round in rounds) {
        expect(round.choices.toSet(), hasLength(4));
        expect(round.choices, contains(round.answer));
      }
    });

    test('never offers two answers of one name', () {
      final rounds = GuessRound.deal(
        ['Dune', 'dune ', 'Heat', 'Alien', 'Jaws', 'Up'],
        math.Random(2),
        nameOf: (t) => t,
      );
      for (final round in rounds) {
        final names = {for (final c in round.choices) c.trim().toLowerCase()};
        expect(names, hasLength(4));
      }
    });

    test('is not dealt from too few titles', () {
      expect(
        GuessRound.deal(['a', 'b', 'c'], math.Random(1), nameOf: (t) => t),
        isEmpty,
      );
    });

    test('a sooner answer is worth more', () {
      expect(GuessRound.pointsAfter(0), 10);
      expect(GuessRound.pointsAfter(4.5), 6);
      expect(GuessRound.pointsAfter(99), 1);
    });
  });

  group('pairs', () {
    test('keeps a pair, and waits with two that differ', () {
      final game = PairsGame(['a', 'b'], math.Random(3));
      final first = game.cards.indexOf('a');
      final twin = game.cards.lastIndexOf('a');
      final other = game.cards.indexOf('b');

      expect(game.turn(first), isNull);
      expect(game.turn(first), isNull, reason: 'the same card twice');
      expect(game.turn(other), isFalse);
      expect(game.turn(twin), isNull, reason: 'two are open already');
      game.turnBack();
      expect(game.isUp(first), isFalse);

      game.turn(first);
      expect(game.turn(twin), isTrue);
      expect(game.turns, 2);
      game.turn(other);
      expect(game.turn(game.cards.lastIndexOf('b')), isTrue);
      expect(game.won, isTrue);
    });
  });

  group('popcorn', () {
    FallingKernel drop(PopcornGame game, double x, {bool burnt = false}) {
      final kernel = FallingKernel(x, 1, 0, burnt: burnt)
        ..y = PopcornGame.rim - 0.01;
      game.kernels.add(kernel);
      return kernel;
    }

    test('only what falls into the bucket counts', () {
      final game = PopcornGame(math.Random(4))..moveTo(0.5);
      final inside = drop(game, 0.52);
      drop(game, 0.9);
      expect(game.tick(0.02), [inside]);
      expect((game.caught, game.lost), (1, 0));
      game.tick(0.05);
      expect(game.caught, 1, reason: 'below the rim is too late');
    });

    test('three burnt ones end it', () {
      final game = PopcornGame(math.Random(4))..moveTo(0.5);
      for (var i = 0; i < 3; i++) {
        drop(game, 0.5, burnt: true);
      }
      game.tick(0.02);
      expect(game.over, isTrue);
      expect(game.tick(1), isEmpty);
    });

    test('the bucket stays inside', () {
      final game = PopcornGame(math.Random(4))..moveTo(-3);
      expect(game.bucket, PopcornGame.bucketWidth / 2);
    });

    test('goes on by itself for minutes without piling up', () {
      final game = PopcornGame(math.Random(5))..moveTo(0);
      for (var i = 0; i < 60 * 180 && !game.over; i++) {
        game.tick(1 / 60);
        expect(game.kernels.length, lessThan(20));
      }
    });
  });

  test('best results are kept, and fewer turns win in pairs', () {
    final scores = BestScores.parse('guess:40,pairs:12,nonsense,x:3');
    expect(scores.offer(WaitGame.guess, 39), isFalse);
    expect(scores.offer(WaitGame.guess, 41), isTrue);
    expect(scores.offer(WaitGame.pairs, 13), isFalse);
    expect(scores.offer(WaitGame.pairs, 9), isTrue);
    expect(scores.offer(WaitGame.popcorn, 5), isTrue);
    expect(BestScores.parse(scores.save())[WaitGame.pairs], 9);
    expect(BestScores.parse('')[WaitGame.guess], isNull);
  });

  group('on a phone', () {
    final downloads = _Downloads();

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final store = PreferenceStore();
      await store.init();
      GetIt.instance.registerSingleton<UserPreferences>(UserPreferences(store));
      GetIt.instance.registerSingleton<DownloadService>(
        downloads..running = {},
      );
    });
    tearDown(GetIt.instance.reset);

    Future<AppLocalizations> pump(
      WidgetTester tester, {
      int titles = 20,
      Size size = const Size(390, 844),
      double textScale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: WaitGamesScreen(
            titles: () async => List.generate(titles, _film),
            images: _Images(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      return AppLocalizations.of(tester.element(find.byType(Scaffold)));
    }

    testWidgets('a full round of guessing ends with its points', (
      tester,
    ) async {
      final l10n = await pump(tester);
      await tester.tap(find.text(l10n.waitGameGuess));
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await tester.tap(find.textContaining('Film').first);
        await tester.pump(const Duration(milliseconds: 1400));
      }
      await tester.pump();
      expect(find.text(l10n.waitGameAgain), findsOneWidget);
      await tester.tap(find.text(l10n.waitGameOther));
      await tester.pump();
      expect(find.text(l10n.waitGamePopcorn), findsOneWidget);
    });

    testWidgets('pairs fits a small phone, and two cards turn back', (
      tester,
    ) async {
      final l10n = await pump(tester, size: const Size(320, 568));
      await tester.tap(find.text(l10n.waitGamePairs));
      await tester.pumpAndSettle();
      final down = find.bySemanticsLabel(l10n.waitGameHidden);
      expect(down, findsNWidgets(12));
      await tester.tap(down.first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(down, findsNWidgets(11));
      await tester.tap(down.last);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      expect(down, anyOf(findsNWidgets(12), findsNWidgets(10)));
    });

    testWidgets('the popcorn runs, and leaving it goes back to the games', (
      tester,
    ) async {
      final l10n = await pump(tester, titles: 0);
      // Without titles only the popcorn can be played.
      await tester.tap(find.text(l10n.waitGameGuess));
      await tester.pump();
      expect(find.text(l10n.waitGamePairs), findsOneWidget);
      await tester.tap(find.text(l10n.waitGamePopcorn));
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip(l10n.back));
      await tester.pump();
      expect(find.text(l10n.waitGamePairs), findsOneWidget);
    });

    testWidgets('the download stays in sight, and says when it is done', (
      tester,
    ) async {
      downloads.running = {
        'a': const DownloadProgress(
          itemId: 'a',
          fileName: 'Heat',
          progress: 0.4,
          bytesReceived: 400,
          totalBytes: 1000,
        ),
      };
      final l10n = await pump(tester, textScale: 1.6);
      expect(find.text('Heat'), findsOneWidget);
      expect(find.textContaining('40'), findsOneWidget);
      downloads.show({});
      await tester.pump();
      expect(find.text(l10n.waitGameDownloadDone), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
