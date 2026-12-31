import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/ui/widgets/amber/amber_choices.dart';
import 'package:moonfin/ui/widgets/settings/multi_select_dialog.dart';
import 'package:moonfin/ui/widgets/settings/preference_tiles.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/util/idiom/app_ui_idiom.dart';
import 'package:server_core/server_core.dart' show AppScope;

void main() {
  String? picked;

  Future<void> openPicker(WidgetTester tester) async {
    picked = null;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await showSettingsPicker<String>(
                context,
                title: 'Music Library Style',
                values: const ['classic', 'quick', 'immersive'],
                current: 'immersive',
                labelOf: (v) => switch (v) {
                  'classic' => 'Classic',
                  'quick' => 'Quick Access',
                  _ => 'Immersive',
                },
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder checkedRow() => find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.checked == true,
  );

  testWidgets('marks the current value with a radio and returns the pick', (
    tester,
  ) async {
    await openPicker(tester);

    expect(find.byType(SettingsPickerOption), findsNWidgets(3));
    expect(find.byIcon(Icons.check), findsNothing);
    expect(
      find.descendant(of: checkedRow(), matching: find.text('Immersive')),
      findsOneWidget,
    );

    await tester.tap(find.text('Quick Access'));
    await tester.pumpAndSettle();
    expect(picked, 'quick');
    expect(find.byType(SettingsPickerDialog), findsNothing);
  });

  testWidgets('the Apple idiom keeps its trailing check', (tester) async {
    AppUiIdiomResolver.setOverride(InterfaceStyle.apple);
    addTearDown(() => AppUiIdiomResolver.setOverride(InterfaceStyle.automatic));

    await openPicker(tester);

    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Immersive'),
        matching: find.byIcon(Icons.check),
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.check), findsOneWidget);
  });

  group('in this app\'s own look', () {
    setUp(() => AppScope.current = const AppScope.embyPlayer());
    tearDown(() => AppScope.current = const AppScope.everything());

    Future<void> onPhone(Future<void> Function() body) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await body();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }

    testWidgets('the choices come up from the bottom with a tick', (
      tester,
    ) async {
      await onPhone(() async {
        await openPicker(tester);

        final sheet = find.descendant(
          of: find.byType(AmberChoices),
          matching: find.byType(Material),
        );
        expect(
          tester.getBottomLeft(sheet.first).dy,
          tester.view.physicalSize.height / tester.view.devicePixelRatio,
        );
        expect(find.byType(SimpleDialog), findsNothing);
        expect(find.byIcon(Icons.check), findsOneWidget);

        await tester.tap(find.text('Classic'));
        await tester.pumpAndSettle();
        expect(picked, 'classic');
        expect(find.byType(AmberChoices), findsNothing);
      });
    });

    testWidgets('a checklist does too, and saves what is ticked', (
      tester,
    ) async {
      await onPhone(() async {
        Set<String>? kept;
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async => kept = await showMultiSelectDialog(
                  context: context,
                  title: 'Rows',
                  items: const {'a': 'Alpha', 'b': 'Beta'},
                  selected: const {'a'},
                ),
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.byType(AmberChoices), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);

        await tester.tap(find.text('Beta'));
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(kept, {'a', 'b'});
      });
    });
  });
}
