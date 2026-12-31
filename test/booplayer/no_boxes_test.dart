import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/widgets/amber/amber_surface.dart';
import 'package:moonfin/ui/widgets/focus/focusable_toolbar_button.dart';
import 'package:moonfin/ui/widgets/sliding_pill_tabs.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show AppScope;
import 'package:shared_preferences/shared_preferences.dart';

/// Words and icons stand bare on the page in this app: nothing filled or
/// outlined behind them.
void main() {
  setUp(() async {
    AppScope.current = const AppScope.embyPlayer();
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance.registerSingleton<PreferenceStore>(store);
    GetIt.instance.registerSingleton<UserPreferences>(UserPreferences(store));
  });
  tearDown(() async {
    AppScope.current = const AppScope.everything();
    await GetIt.instance.reset();
  });

  Future<void> onPhone(
    WidgetTester tester,
    Widget child,
    Future<void> Function() body, {
    TextDirection direction = TextDirection.rtl,
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: direction,
            child: Material(child: Center(child: child)),
          ),
        ),
      );
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  /// What is painted behind the words, other than the line under the picked
  /// one.
  Iterable<BoxDecoration> boxes(WidgetTester tester, Finder within) => [
    for (final element in find
        .descendant(
          of: within,
          matching: find.byWidgetPredicate(
            (widget) => widget is DecoratedBox,
          ),
          matchRoot: true,
        )
        .evaluate())
      if ((element.size?.height ?? 0) > 6)
        if ((element.widget as DecoratedBox).decoration
            case final BoxDecoration box
            when box.color != null || box.border != null)
          box,
  ];

  testWidgets('tabs are words with a line under the picked one', (
    tester,
  ) async {
    var picked = 0;
    await onPhone(
      tester,
      StatefulBuilder(
        builder: (context, setState) => SlidingPillTabs(
          labels: const ['One', 'Two', 'Three'],
          selectedIndex: picked,
          onChanged: (index) => setState(() => picked = index),
        ),
      ),
      () async {
        await tester.pumpAndSettle();
        expect(boxes(tester, find.byType(SlidingPillTabs)), isEmpty);
        // The first one starts where the reading does.
        expect(
          tester.getCenter(find.text('One')).dx,
          greaterThan(tester.getCenter(find.text('Two')).dx),
        );
        await tester.tap(find.text('Three'));
        await tester.pumpAndSettle();
        expect(picked, 2);
        Color? color(String word) =>
            tester.widget<Text>(find.text(word)).style?.color;
        expect(color('Three'), AppColorScheme.accent);
        expect(color('One'), isNot(AppColorScheme.accent));
      },
    );
  });

  testWidgets('many tabs scroll to the picked one', (tester) async {
    final labels = [for (var i = 1; i < 30; i++) 'Season $i'];
    await onPhone(
      tester,
      SlidingPillTabs(
        labels: labels,
        selectedIndex: labels.length - 1,
        onChanged: (_) {},
      ),
      () async {
        await tester.pumpAndSettle();
        final last = tester.getRect(find.text(labels.last));
        expect(last.left, greaterThanOrEqualTo(0));
        expect(last.right, lessThanOrEqualTo(800));
      },
    );
  });

  testWidgets('a word to pick is as tall as a finger needs', (tester) async {
    await onPhone(
      tester,
      AmberChip(label: 'Movies', selected: false, onTap: () {}),
      () async {
        expect(boxes(tester, find.byType(AmberChip)), isEmpty);
        expect(
          tester.getSize(find.byType(AmberChip)).height,
          greaterThanOrEqualTo(44),
        );
      },
    );
  });

  testWidgets('a focused toolbar button shows no white square', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await onPhone(
      tester,
      FocusableToolbarButton(
        icon: Icons.arrow_back,
        size: 30,
        focusNode: node,
        onTap: () {},
      ),
      () async {
        node.requestFocus();
        await tester.pumpAndSettle();
        expect(boxes(tester, find.byType(FocusableToolbarButton)), isEmpty);
        expect(
          tester.getSize(find.byType(FocusableToolbarButton)),
          const Size.square(44),
        );
      },
    );
  });
}
