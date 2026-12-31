import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/screens/playback/amber_osd.dart';
import 'package:moonfin/ui/screens/playback/osd_buttons.dart';

void main() {
  Future<void> pumpWidget(
    WidgetTester tester,
    Widget child, {
    double width = 360,
  }) async {
    tester.view.physicalSize = Size(width, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Material(
          child: Align(alignment: Alignment.bottomCenter, child: child),
        ),
      ),
    );
  }

  Future<void> pump(
    WidgetTester tester,
    int count, {
    double width = 360,
    VoidCallback? onInteract,
  }) => pumpWidget(
    tester,
    AmberOsdBar(
      title: const Text('Title'),
      onInteract: onInteract ?? () {},
      entries: [
        for (var i = 0; i < count; i++)
          (
            caption: 'Button $i',
            child: SizedBox.square(
              key: ValueKey(i),
              dimension: AmberOsdBar.extent,
            ),
          ),
      ],
    ),
    width: width,
  );

  test('every button has a place in the starting order', () {
    expect(amberOsdOrder.toSet(), OsdButton.values.toSet());
    expect(amberOsdOrder, hasLength(OsdButton.values.length));
  });

  testWidgets('More opens the rest with their names, and closes', (
    tester,
  ) async {
    var touched = 0;
    await pump(tester, 9, onInteract: () => touched++);
    expect(find.byKey(const ValueKey(3)), findsOneWidget);
    expect(find.byKey(const ValueKey(4)), findsNothing);
    expect(find.text('Button 0'), findsNothing);

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(3)), findsNothing);
    for (var i = 4; i < 9; i++) {
      expect(find.text('Button $i'), findsOneWidget);
    }

    await tester.tap(find.byIcon(Icons.undo_rounded));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(0)), findsOneWidget);
    expect(find.text('Title'), findsOneWidget);
    expect(touched, 2);
  });

  testWidgets('a capsule that fits has no More', (tester) async {
    await pump(tester, 5);
    expect(find.byIcon(Icons.more_horiz_rounded), findsNothing);
    expect(find.byKey(const ValueKey(4)), findsOneWidget);
  });

  testWidgets('the title goes over the capsule upright and beside it across', (
    tester,
  ) async {
    await pump(tester, 9);
    final upright = tester.getRect(find.byType(AmberOsdCapsule));
    expect(tester.getRect(find.text('Title')).bottom, lessThan(upright.top));

    await pump(tester, 9, width: 852);
    final across = tester.getRect(find.byType(AmberOsdCapsule));
    final title = tester.getRect(find.text('Title'));
    expect(title.right, lessThan(across.left));
    expect(title.bottom, across.bottom);
    expect(across.right, 852);
  });

  testWidgets('everything fits a narrow phone', (tester) async {
    await pump(tester, 18, width: 320);
    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a disc runs its press and swings back to rest', (tester) async {
    var presses = 0;
    await pumpWidget(
      tester,
      AmberOsdDisc(
        icon: Icons.replay_10_rounded,
        label: 'Back',
        spin: -0.1,
        onPressed: () => presses++,
      ),
    );
    final rest = tester.getCenter(find.byIcon(Icons.replay_10_rounded));
    await tester.tap(find.byType(AmberOsdDisc));
    await tester.pumpAndSettle();
    expect(presses, 1);
    expect(tester.getCenter(find.byIcon(Icons.replay_10_rounded)), rest);
  });

  testWidgets('an Arabic episode reads from the right, at the left', (
    tester,
  ) async {
    await pumpWidget(
      tester,
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.centerLeft,
          child: AmberOsdTitle(
            logo: null,
            title: 'آل التنين',
            episode: 'S3:E5',
            episodeName: 'لا انحناء',
          ),
        ),
      ),
    );
    final detail = tester.widget<Text>(find.text('S3:E5  ·  لا انحناء'));
    expect(detail.textDirection, TextDirection.rtl);
    expect(tester.getTopLeft(find.byType(AmberOsdTitle)).dx, 0);
  });
}
