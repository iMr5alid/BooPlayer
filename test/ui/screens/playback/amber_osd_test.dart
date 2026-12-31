import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/screens/playback/amber_osd.dart';
import 'package:moonfin/ui/screens/playback/osd_buttons.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    List<OsdButton> buttons, {
    double width = 360,
    VoidCallback? onInteract,
  }) => tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Center(
        child: SizedBox(
          width: width,
          child: Material(
            child: AmberOsdRow(
              onInteract: onInteract ?? () {},
              entries: [
                for (final button in buttons)
                  (
                    button: button,
                    child: SizedBox.square(
                      key: ValueKey(button),
                      dimension: AmberOsdRow.extent,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  test('every button has a place in the starting order', () {
    expect(amberOsdOrder.toSet(), OsdButton.values.toSet());
    expect(amberOsdOrder, hasLength(OsdButton.values.length));
  });

  testWidgets('More swaps the row for the rest and back', (tester) async {
    var touched = 0;
    final buttons = amberOsdOrder.take(9).toList();
    await pump(tester, buttons, onInteract: () => touched++);

    expect(find.byKey(ValueKey(buttons[4])), findsOneWidget);
    expect(find.byKey(ValueKey(buttons[5])), findsNothing);

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pump();
    expect(find.byKey(ValueKey(buttons[4])), findsNothing);
    for (final button in buttons.skip(5)) {
      expect(find.byKey(ValueKey(button)), findsOneWidget);
    }

    await tester.tap(find.byIcon(Icons.undo_rounded));
    await tester.pump();
    expect(find.byKey(ValueKey(buttons.first)), findsOneWidget);
    expect(touched, 2);
  });

  testWidgets('a row that fits has no More', (tester) async {
    await pump(tester, amberOsdOrder.take(6).toList());
    expect(find.byIcon(Icons.more_horiz_rounded), findsNothing);
    expect(find.byKey(ValueKey(amberOsdOrder[5])), findsOneWidget);
  });

  testWidgets('a full row fits a narrow phone', (tester) async {
    await pump(tester, amberOsdOrder, width: 328);
    expect(tester.takeException(), isNull);
  });
}
