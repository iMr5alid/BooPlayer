import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin/booplayer/trial.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/navigation/destinations.dart';
import 'package:moonfin/ui/screens/auth/trial_screen.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ar'));
  tearDown(() => Trial.current = Trial());

  Future<void> pump(WidgetTester tester, TrialEntry enter) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: Destinations.trial,
      routes: [
        GoRoute(
          path: Destinations.trial,
          builder: (_, _) => TrialScreen(enter: enter),
        ),
        GoRoute(
          path: Destinations.home,
          builder: (_, _) => const Text('the library'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('takes a code and opens the library', (tester) async {
    final tried = <String>[];
    await pump(tester, (code) async {
      tried.add(code);
      return switch (tried.length) {
        1 => TrialAnswer.wrongCode,
        2 => throw StateError('no network'),
        _ => TrialAnswer.opened,
      };
    });
    expect(find.text(l10n.trialCodeTitle), findsOneWidget);

    await tester.tap(find.text(l10n.trialEnter));
    await tester.pumpAndSettle();
    expect(tried, isEmpty, reason: 'nothing to try without a code');

    await tester.enterText(find.byType(EditableText), 'k7m4-q2xp');
    await tester.tap(find.text(l10n.trialEnter));
    await tester.pumpAndSettle();
    expect(tried, ['K7M4Q2XP']);
    expect(find.text(l10n.trialWrongCode), findsOneWidget);

    await tester.tap(find.text(l10n.trialEnter));
    await tester.pumpAndSettle();
    expect(find.text(l10n.trialNoAnswer), findsOneWidget);
    expect(find.text(l10n.trialWrongCode), findsNothing);

    await tester.tap(find.text(l10n.trialEnter));
    await tester.pumpAndSettle();
    expect(find.text('the library'), findsOneWidget);
  });

  testWidgets('says that the trial is over, and takes no code', (tester) async {
    Trial.current = Trial(
      server: 'https://test.example',
      ends: DateTime.utc(2027, 2),
      clock: () => DateTime.utc(2027, 2, 1),
    );
    await pump(tester, (_) async => TrialAnswer.opened);
    expect(find.text(l10n.trialEndedTitle), findsOneWidget);
    expect(find.byType(EditableText), findsNothing);
    expect(find.text(l10n.trialEnter), findsNothing);
  });
}
