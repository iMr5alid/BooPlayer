import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/playback/amber_subtitle_offset.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart' show AppScope;

void main() {
  late List<double> applied;

  Future<void> open(
    WidgetTester tester, {
    double initial = 0,
    double? min,
    double? max,
    String language = 'en',
    Size size = const Size(844, 390),
  }) async {
    applied = [];
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAmberSubtitleOffset(
              context,
              initial: initial,
              min: min,
              max: max,
              onChanged: applied.add,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  setUp(() => AppScope.current = const AppScope.embyPlayer());
  tearDown(() {
    AppScope.current = const AppScope.everything();
    PlatformDetection.setTvMode(false);
  });

  testWidgets('half a second across and a tenth up and down', (tester) async {
    await open(tester);
    expect(find.text('\u20660.00\u2069 s'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_right));
    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.tap(find.byIcon(Icons.keyboard_arrow_left));
    await tester.tap(find.byIcon(Icons.keyboard_arrow_left));
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pumpAndSettle();
    expect(applied, [0.5, 0.6, 0.1, -0.4, -0.5, -0.6]);
    expect(find.text('\u2066\u22120.60\u2069 s'), findsOneWidget);
  });

  testWidgets('holding the number puts it back', (tester) async {
    await open(tester, initial: 1.3);
    await tester.longPress(find.text('\u2066+1.30\u2069 s'));
    await tester.pumpAndSettle();
    expect(applied, [0]);
    expect(find.text('\u20660.00\u2069 s'), findsOneWidget);
  });

  testWidgets('stops at what the player can do', (tester) async {
    await open(tester, initial: 4.8, min: -5, max: 5);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_right));
    await tester.tap(find.byIcon(Icons.keyboard_arrow_right));
    await tester.pumpAndSettle();
    expect(applied, [5]);
  });

  testWidgets('closes with its button on a touch screen', (tester) async {
    await open(tester);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(AmberSubtitleOffset), findsNothing);
  });

  testWidgets('a remote steps with its arrows, in Arabic too', (tester) async {
    PlatformDetection.setTvMode(true);
    await open(tester, language: 'ar', size: const Size(960, 540));
    expect(find.byIcon(Icons.close_rounded), findsNothing);
    final left = tester.getCenter(find.byIcon(Icons.keyboard_arrow_left));
    final right = tester.getCenter(find.byIcon(Icons.keyboard_arrow_right));
    expect(left.dx, lessThan(right.dx));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(applied, [0.5, 0.6, 0.1, 0]);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    expect(applied.last, 0.5);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    expect(applied.last, 0);
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AmberSubtitleOffset), findsNothing);
  });

  for (final size in const [Size(390, 844), Size(568, 320), Size(1150, 647)]) {
    testWidgets('fits $size', (tester) async {
      await open(tester, initial: -12.5, size: size, language: 'ar');
      expect(tester.takeException(), isNull);
      // The subtitles are at the bottom, which stays clear.
      expect(
        tester.getBottomLeft(find.byIcon(Icons.keyboard_arrow_down)).dy,
        lessThan(size.height * 0.85),
      );
    });
  }
}
