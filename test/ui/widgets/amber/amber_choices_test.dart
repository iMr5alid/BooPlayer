import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/amber/amber_choices.dart';
import 'package:moonfin/ui/widgets/amber/amber_page_header.dart';
import 'package:server_core/server_core.dart' show AppScope;

void main() {
  setUp(() => AppScope.current = const AppScope.embyPlayer());
  tearDown(() => AppScope.current = const AppScope.everything());

  Future<void> show(
    WidgetTester tester, {
    double keyboard = 0,
    int rows = 40,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                useSafeArea: false,
                builder: (_) => AmberChoices(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (var i = 0; i < rows; i++)
                        ListTile(title: Text('Choice $i')),
                    ],
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  // Set back inside the test: the framework checks it before tear-down.
  Future<void> onPhone(Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  testWidgets(
    'choices stand on the bottom edge and leave the page in sight',
    (tester) => onPhone(() async {
      await show(tester);
      final sheet = tester.getRect(
        find
            .descendant(
              of: find.byType(AmberChoices),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(sheet.bottom, 844);
      expect(sheet.width, 390);
      expect(sheet.top, greaterThan(844 * 0.2));
      // The page above it closes it.
      await tester.tapAt(const Offset(200, 40));
      await tester.pumpAndSettle();
      expect(find.byType(AmberChoices), findsNothing);
    }),
  );

  testWidgets(
    'a few choices take no more room than they need',
    (tester) => onPhone(() async {
      await show(tester, rows: 2);
      final sheet = tester.getRect(
        find
            .descendant(
              of: find.byType(AmberChoices),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(sheet.height, lessThan(200));
    }),
  );

  testWidgets(
    'choices keep above the keyboard',
    (tester) => onPhone(() async {
      await show(tester, keyboard: 300);
      final sheet = tester.getRect(
        find
            .descendant(
              of: find.byType(AmberChoices),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(sheet.bottom, 544);
      expect(tester.takeException(), isNull);
    }),
  );

  testWidgets(
    'a long name leaves the header its buttons',
    (tester) => onPhone(() async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var left = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: Scaffold(
            body: AmberPageHeader(
              title: 'A library with a very long name indeed',
              note: '12 titles',
              onBack: () => left++,
              actions: const [Icon(Icons.sort), Icon(Icons.more_horiz)],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Back'));
      expect(left, 1);
    }),
  );
}
