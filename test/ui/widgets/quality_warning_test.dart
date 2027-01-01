import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/quality_warning.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart' show AppScope;

void main() {
  const nothing = Object();
  Object? answer;

  setUp(() {
    AppScope.current = const AppScope.embyPlayer();
    answer = nothing;
  });
  tearDown(() {
    PlatformDetection.setTvMode(false);
    AppScope.current = const AppScope.everything();
  });

  Future<void> pick(WidgetTester tester, int mbps) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => GestureDetector(
            onTap: () async => answer = await settleQuality<int>(
              context,
              picked: mbps,
              original: 200,
              isLower: (mbps) => mbps < 200,
            ),
            child: const Center(child: Text('pick')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('pick'));
    await tester.pumpAndSettle();
  }

  testWidgets('the original is taken without a word', (tester) async {
    await pick(tester, 200);
    expect(find.text('لا ننصح بهذا الخيار'), findsNothing);
    expect(answer, 200);
  });

  testWidgets('a lower one is advised against, and can be taken', (
    tester,
  ) async {
    await pick(tester, 20);
    expect(find.text('لا ننصح بهذا الخيار'), findsOneWidget);
    expect(answer, nothing);
    await tester.tap(find.text('تجاهل'));
    await tester.pumpAndSettle();
    expect(answer, 20);
  });

  testWidgets('keeping the original gives the original', (tester) async {
    await pick(tester, 20);
    await tester.tap(find.text('أبقِ الأصلي'));
    await tester.pumpAndSettle();
    expect(answer, 200);
  });

  testWidgets('closing it changes nothing', (tester) async {
    await pick(tester, 20);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(answer, isNull);
  });

  testWidgets('a remote starts on the original, with the other below', (
    tester,
  ) async {
    PlatformDetection.setTvMode(true);
    await pick(tester, 20);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(answer, 20);
    await pick(tester, 20);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(answer, 200);
  });
}
