import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/exit_confirmation_dialog.dart';

void main() {
  testWidgets("the question before leaving is in the app's font", (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Ours'),
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: Text('home')),
      ),
    );
    final context = tester.element(find.text('home'));
    final l10n = AppLocalizations.of(context);
    showExitConfirmationDialog(context);
    await tester.pumpAndSettle();
    for (final words in [l10n.exitApp, l10n.cancel, l10n.exit]) {
      final text = tester.widget<RichText>(
        find.descendant(of: find.text(words), matching: find.byType(RichText)),
      );
      expect(text.text.style?.fontFamily, 'Ours', reason: words);
    }
    await tester.tap(find.text(l10n.cancel));
    await tester.pumpAndSettle();
  });
}
