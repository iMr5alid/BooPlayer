import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/widgets/amber/amber_choices.dart';
import 'package:moonfin/ui/widgets/amber/amber_page_header.dart';
import 'package:moonfin/ui/widgets/track_selector_dialog.dart';
import 'package:server_core/server_core.dart' show AppScope;
import 'package:shared_preferences/shared_preferences.dart';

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

  testWidgets(
    "the player's lists come up from the bottom too",
    (tester) => onPhone(() async {
      await GetIt.instance.reset();
      SharedPreferences.setMockInitialValues({});
      final store = PreferenceStore();
      await store.init();
      GetIt.instance.registerSingleton(UserPreferences(store));
      addTearDown(GetIt.instance.reset);
      for (final screen in const [Size(390, 844), Size(844, 390)]) {
        tester.view.physicalSize = screen;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        int? picked;
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async => picked = await TrackSelectorDialog.show(
                  context,
                  title: 'Sleep timer',
                  selectedIndex: 0,
                  options: [
                    for (var i = 0; i < 12; i++)
                      TrackOption(label: '$i minutes'),
                  ],
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(
          tester
              .getRect(
                find
                    .descendant(
                      of: find.byType(AmberChoices),
                      matching: find.byType(Material),
                    )
                    .first,
              )
              .bottom,
          screen.height,
        );
        await tester.tap(find.text('1 minutes'));
        await tester.pumpAndSettle();
        expect(picked, 1);
        expect(find.byType(AmberChoices), findsNothing);
      }
    }),
  );
}
