import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/screens/playback/amber_tv_other_copy.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart' show AppScope;
import 'package:server_emby/server_emby.dart' show EmbyImageApi;

void main() {
  const nothing = Object();
  Object? answer;

  setUp(() {
    AppScope.current = const AppScope.embyPlayer();
    PlatformDetection.setTvMode(true);
    answer = nothing;
  });
  tearDown(() {
    PlatformDetection.setTvMode(false);
    AppScope.current = const AppScope.everything();
  });

  Future<void> open(WidgetTester tester, {String? quality = 'Full HD'}) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => GestureDetector(
            onTap: () async {
              answer = await Navigator.of(context).push<OtherCopyChoice>(
                MaterialPageRoute(
                  builder: (_) => AmberTvOtherCopy(
                    item: const AggregatedItem(
                      id: 'm',
                      serverId: 's',
                      rawData: {'Name': 'Film', 'Type': 'Movie'},
                    ),
                    imageApi: EmbyImageApi(() => 'https://media.example'),
                    features: const ['Dolby Vision', 'HEVC'],
                    quality: quality,
                  ),
                ),
              );
            },
            child: const Center(child: Text('play')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('play'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pump();
  }

  testWidgets('counts three, two, one, and goes to the other copy', (
    tester,
  ) async {
    await open(tester);
    expect(find.byIcon(Icons.close_rounded), findsNWidgets(2));
    expect(find.text('Dolby Vision'), findsOneWidget);
    expect(find.text('سيتم نقلك لنسخة Full HD من العمل'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('2'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1'), findsOneWidget);
    expect(answer, nothing);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(answer, OtherCopyChoice.copy);
  });

  testWidgets('goes at once when told to', (tester) async {
    await open(tester);
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(answer, OtherCopyChoice.copy);
  });

  testWidgets('stops counting, and then does as it\'s told', (tester) async {
    await open(tester);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pump(const Duration(seconds: 10));
    expect(answer, nothing);
    expect(
      find.text('للعمل نسخة أخرى Full HD بإمكانك المشاهدة من خلالها'),
      findsOneWidget,
    );
    expect(find.text('شاهد نسخة Full HD'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(answer, OtherCopyChoice.lower);
  });

  testWidgets('promises no other copy where there is none', (tester) async {
    await open(tester, quality: null);
    expect(find.textContaining('Full HD'), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    expect(answer, nothing);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(answer, isNull);
  });
}
