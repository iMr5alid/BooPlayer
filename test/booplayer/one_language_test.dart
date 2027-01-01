import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/one_language.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/amber/amber_notice.dart';
import 'package:moonfin/ui/widgets/progress_snack_bar.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:moonfin/util/remote_subtitle_labels.dart';
import 'package:server_core/server_core.dart' show AppScope;

void main() {
  group('A message in two languages', () {
    const both = 'Subtitle synced. | تمت مزامنة الترجمة';

    test('is read in the one of the app', () {
      expect(inOneLanguage(both, arabic: true), 'تمت مزامنة الترجمة');
      expect(inOneLanguage(both, arabic: false), 'Subtitle synced.');
      expect(
        inOneLanguage('الترجمة | Subtitles', arabic: false),
        'Subtitles',
      );
    });

    test('keeps how far along it is, whichever half says so', () {
      const text = 'Syncing the subtitle... | جارٍ مزامنة الترجمة 50%';
      expect(inOneLanguage(text, arabic: true), 'جارٍ مزامنة الترجمة 50%');
      expect(
        inOneLanguage(text, arabic: false),
        'Syncing the subtitle... 50%',
      );
      expect(saysInProgress(text), isTrue);
      expect(saysInProgress('تمت مزامنة الترجمة'), isFalse);
    });

    test('is left alone when its halves are not the same words', () {
      expect(inOneLanguage('ENG | SRT', arabic: true), 'ENG | SRT');
      expect(inOneLanguage('a | b | ج', arabic: true), 'a | b | ج');
      expect(inOneLanguage(' hello ', arabic: true), 'hello');
    });
  });

  group('The line it is shown on', () {
    final navigator = GlobalKey<NavigatorState>();

    Future<void> pump(WidgetTester tester, {bool own = true}) async {
      AppScope.current = own
          ? const AppScope.embyPlayer()
          : const AppScope.everything();
      addTearDown(() => AppScope.current = const AppScope.everything());
      AmberNotice.navigator = navigator;
      addTearDown(() => AmberNotice.navigator = null);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          locale: const Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: Text('page')),
        ),
      );
    }

    testWidgets('a newer message takes the place of the last', (tester) async {
      await pump(tester);
      expect(AmberNotice.show('مزامنة 10%', busy: true), isTrue);
      await tester.pump(const Duration(milliseconds: 300));
      expect(AmberNotice.show('مزامنة 50%', busy: true), isTrue);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('مزامنة 10%'), findsNothing);
      expect(find.text('مزامنة 50%'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      AmberNotice.show('تمت المزامنة');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('تمت المزامنة'), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('a television has the same line, larger', (tester) async {
      PlatformDetection.setTvMode(true);
      addTearDown(() => PlatformDetection.setTvMode(false));
      await pump(tester);
      tester.view.physicalSize = const Size(1150, 647);
      await tester.pump();
      for (final count in ['10%', '50%', '90%']) {
        expect(AmberNotice.show('مزامنة $count', busy: true), isTrue);
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.textContaining('مزامنة'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      final said = tester.widget<RichText>(
        find.descendant(
          of: find.text('مزامنة 90%'),
          matching: find.byType(RichText),
        ),
      );
      expect(said.text.style?.fontSize, 19);
      AmberNotice.hide();
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('مزامنة'), findsNothing);
    });

    testWidgets("work that ends leaves the server's own news up", (
      tester,
    ) async {
      await pump(tester);
      final messenger = ScaffoldMessenger.of(
        tester.element(find.text('page')),
      );
      final done = withProgressSnackBar(messenger, 'جارٍ التنزيل…', () async {
        await Future<void>.delayed(const Duration(seconds: 2));
        AmberNotice.show('تمت مزامنة الترجمة');
        return 1;
      });
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('جارٍ التنزيل…'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(await done, 1);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('تمت مزامنة الترجمة'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('Moonfin keeps its snack bars', (tester) async {
      await pump(tester, own: false);
      expect(AmberNotice.show('x'), isFalse);
      sayBriefly(
        ScaffoldMessenger.of(tester.element(find.text('page'))),
        'hello',
      );
      await tester.pump();
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });

  testWidgets('a result named twice is listed once', (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('ar'));
    const result = {'Name': 'SubSource original | الترجمة الأصلية'};
    expect(
      remoteSubtitleName(result, l10n),
      'SubSource original | الترجمة الأصلية',
    );
    AppScope.current = const AppScope.embyPlayer();
    addTearDown(() => AppScope.current = const AppScope.everything());
    expect(remoteSubtitleName(result, l10n), 'الترجمة الأصلية');
  });
}
