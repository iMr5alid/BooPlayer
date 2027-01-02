import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/amber/tv_growth.dart';
import 'package:moonfin/ui/widgets/amber/tv_slow.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppLocalizations l10n;
  final focus = FocusNode();
  tearDownAll(focus.dispose);

  Future<void> open(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await TvGrowth.instance.choose(TvGrowing.all, afresh: true);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: TvSlowTile(focusNode: focus)),
      ),
    );
    l10n = AppLocalizations.of(tester.element(find.byType(TvSlowTile)));
  }

  Future<void> pick(WidgetTester tester, String label) async {
    await tester.tap(find.text(l10n.tvSlowSetting));
    await tester.pumpAndSettle();
    // Why comes before what.
    expect(find.text(l10n.tvSlowNote), findsOneWidget);
    await tester.ensureVisible(find.text(label).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  testWidgets('the line says which mode is on, and opens the three', (
    tester,
  ) async {
    await open(tester);
    expect(find.text(l10n.tvPerformanceOff), findsOneWidget);

    await pick(tester, l10n.tvPerformanceFull);
    expect(TvGrowth.instance.growing, TvGrowing.none);
    expect(find.text(l10n.tvPerformanceOn), findsOneWidget);

    await pick(tester, l10n.tvPerformanceTop);
    expect(TvGrowth.instance.growing, TvGrowing.numbered);
    expect(find.text(l10n.tvPerformanceOn), findsOneWidget);

    await pick(tester, l10n.tvPerformanceOff);
    expect(TvGrowth.instance.growing, TvGrowing.all);
    expect(TvGrowth.instance.light, isFalse);
    expect(find.text(l10n.tvPerformanceOff), findsOneWidget);
  });

  testWidgets('the remote can stand on it and open it', (tester) async {
    await open(tester);
    focus.requestFocus();
    await tester.pump();
    expect(focus.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text(l10n.tvSlowNote), findsOneWidget);
  });
}
