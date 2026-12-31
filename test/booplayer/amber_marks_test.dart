import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/personal_marks.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/ui/widgets/amber/amber_marks.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Likes, stars, and the buttons that move as they turn on and off.
void main() {
  AggregatedItem title(String id) => AggregatedItem(
    id: id,
    serverId: 's',
    rawData: {
      'Id': id,
      'Name': 'Title $id',
      'Type': 'Movie',
      'Overview': 'Long',
      'Genres': ['Drama'],
    },
  );

  group('marks', () {
    final marks = PersonalMarks.instance;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      marks.reset();
    });

    test('a like and stars stay, for the viewer who gave them', () async {
      await marks.open('one');
      await marks.toggleLike(title('a'));
      await marks.setStars(title('a'), 5);
      await marks.setStars(title('b'), 2);

      await marks.open('two');
      expect(marks.isLiked(title('a')), isFalse);

      marks.reset();
      await marks.open('one');
      expect(marks.isLiked(title('a')), isTrue);
      expect(marks.starsOf(title('a')), 5);
      expect(marks.liked.single.name, 'Title a');
      expect(marks.liked.single.serverId, 's');
      expect(marks.loved.map((i) => i.id), ['a']);
      // Only what a card needs is kept.
      expect(marks.liked.single.rawData.containsKey('Overview'), isFalse);
    });

    test('taking both away leaves nothing behind', () async {
      await marks.open('one');
      await marks.toggleLike(title('a'));
      await marks.toggleLike(title('a'));
      expect(marks.of(title('a')), isNull);
      marks.reset();
      await marks.open('one');
      expect(marks.liked, isEmpty);
    });

    test('a like given before the stored ones are read is not lost', () async {
      await marks.open('one');
      await marks.toggleLike(title('a'));
      marks.reset();
      final opening = marks.open('one');
      final liking = marks.toggleLike(title('b'));
      await Future.wait([opening, liking]);
      expect(marks.liked.map((i) => i.id).toSet(), {'a', 'b'});
      marks.reset();
      await marks.open('one');
      expect(marks.liked.map((i) => i.id).toSet(), {'a', 'b'});
    });
  });

  Future<void> pumpMark(
    WidgetTester tester,
    AmberMarkKind kind,
    bool active, {
    bool still = false,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: Center(
            child: AmberMark(kind: kind, active: active, color: Colors.white),
          ),
        ),
      ),
    ),
  );

  for (final kind in AmberMarkKind.values) {
    testWidgets('${kind.name} moves on a change and comes to rest', (
      tester,
    ) async {
      await pumpMark(tester, kind, false);
      expect(tester.hasRunningAnimations, isFalse);
      for (final active in [true, false]) {
        await pumpMark(tester, kind, active);
        await tester.pump(const Duration(milliseconds: 90));
        expect(tester.hasRunningAnimations, isTrue);
        // Every step of the way has to draw.
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('nothing moves for someone who turned motion off', (
    tester,
  ) async {
    await pumpMark(tester, AmberMarkKind.like, false, still: true);
    await pumpMark(tester, AmberMarkKind.like, true, still: true);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.byIcon(Icons.thumb_up_alt_rounded), findsOneWidget);
  });

  testWidgets('the stars fill up to the one pressed and empty again', (
    tester,
  ) async {
    int? stars;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: StatefulBuilder(
            builder: (context, setState) => Center(
              child: AmberStars(
                stars: stars,
                label: 'Rate',
                onRate: (value) => setState(() => stars = value),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.star_border_rounded).at(3));
    await tester.pumpAndSettle();
    expect(stars, 4);
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(4));

    await tester.tap(find.byIcon(Icons.star_rounded).at(3));
    await tester.pumpAndSettle();
    expect(stars, isNull);
    expect(find.byIcon(Icons.star_rounded), findsNothing);
  });

  test('nobody is told of marks while a page is still being built', () async {
    var told = 0;
    void onTold() => told++;
    PersonalMarks.instance.addListener(onTold);
    addTearDown(() => PersonalMarks.instance.removeListener(onTold));
    for (final user in ['someone', null]) {
      told = 0;
      final opened = PersonalMarks.instance.open(user);
      expect(told, 0);
      await opened;
      expect(told, 1);
    }
  });
}
