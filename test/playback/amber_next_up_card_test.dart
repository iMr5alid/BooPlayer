import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/widgets/playback/next_up_overlay.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show AppScope;

import '../util/media_segment_fakes.dart';

final _next = AggregatedItem(
  id: 'next',
  serverId: 's',
  rawData: const {
    'Id': 'next',
    'Name': 'A Great Night Out With A Name Too Long For One Line',
    'Type': 'Episode',
    'ParentIndexNumber': 9,
    'IndexNumber': 20,
  },
);

void main() {
  setUp(() async {
    await GetIt.instance.reset();
    GetIt.instance.registerSingleton<UserPreferences>(await testPrefs());
    AppScope.current = const AppScope.embyPlayer();
  });
  tearDown(() async {
    PlatformDetection.setTvMode(false);
    AppScope.current = const AppScope.everything();
    await GetIt.instance.reset();
  });

  late List<String> pressed;
  Future<AppLocalizations> pump(
    WidgetTester tester, {
    String language = 'ar',
    Size size = const Size(844, 390),
    FocusNode? play,
    FocusNode? close,
  }) async {
    pressed = [];
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Stack(
          children: [
            NextUpOverlay(
              nextItem: _next,
              imageUrl: 'https://media.example/x',
              timeoutMs: 8000,
              countdown: MediaSegmentCountdown.both,
              countsDown: false,
              focusNode: play,
              dismissFocusNode: close,
              onPlayNext: () => pressed.add('play'),
              onDismiss: () => pressed.add('close'),
            ),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    return lookupAppLocalizations(Locale(language));
  }

  Color fill(WidgetTester tester, Finder inside) => tester
      .widget<Material>(
        find.ancestor(of: inside, matching: find.byType(Material)).first,
      )
      .color!;

  for (final language in ['ar', 'en']) {
    testWidgets('says what is next in whole words in $language', (
      tester,
    ) async {
      final l10n = await pump(tester, language: language);
      expect(find.text(l10n.upNext), findsOneWidget);
      expect(
        find.text('${l10n.seasonNumber(9)} · ${l10n.episodeNumber(20)}'),
        findsOneWidget,
      );
      // Whole and in one piece, so reading right to left leaves it alone.
      expect(find.text('\u20660:08\u2069'), findsOneWidget);
      expect(fill(tester, find.text(l10n.playNext)), AppColorScheme.accent);
      await tester.tap(find.text(l10n.playNext));
      await tester.tap(find.byIcon(Icons.close_rounded));
      expect(pressed, ['play', 'close']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('fits a phone held upright', (tester) async {
    await pump(tester, size: const Size(360, 780));
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a TV the gold follows the remote', (tester) async {
    PlatformDetection.setTvMode(true);
    final play = FocusNode();
    final close = FocusNode();
    addTearDown(play.dispose);
    addTearDown(close.dispose);
    final l10n = await pump(
      tester,
      size: const Size(1150, 647),
      play: play,
      close: close,
    );
    play.requestFocus();
    await tester.pump(const Duration(milliseconds: 300));
    expect(fill(tester, find.text(l10n.playNext)), AppColorScheme.accent);

    close.requestFocus();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      fill(tester, find.text(l10n.playNext)),
      isNot(AppColorScheme.accent),
    );
    expect(
      fill(tester, find.byIcon(Icons.close_rounded)),
      AppColorScheme.accent,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    expect(pressed, ['close']);
  });
}
