import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/playback/subtitle_fonts.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/widgets/playback/subtitle_font_strip.dart';
import 'package:server_core/server_core.dart' show AppScope;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final roboto = File('assets/fonts/Roboto-Regular.ttf').readAsBytesSync();
  late Directory dir;
  late bool online;

  setUp(() async {
    AppScope.current = const AppScope.embyPlayer();
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance.registerSingleton<PreferenceStore>(store);
    GetIt.instance.registerSingleton<UserPreferences>(UserPreferences(store));
    dir = Directory.systemTemp.createTempSync('subtitle-fonts');
    online = true;
    SubtitleFonts.instance = SubtitleFonts(
      directory: () async => dir,
      client: MockClient(
        (_) async => online
            ? http.Response.bytes(roboto, 200)
            : http.Response('', 503),
      ),
    );
  });
  tearDown(() async {
    AppScope.current = const AppScope.everything();
    SubtitleFonts.instance = SubtitleFonts();
    await GetIt.instance.reset();
    dir.deleteSync(recursive: true);
  });

  test('the fonts that draw Arabic come first, and say so to the player', () async {
    final arabic = subtitleFonts.takeWhile((font) => font.arabic).toList();
    expect(arabic.length, greaterThanOrEqualTo(13));
    expect(subtitleFonts.skip(arabic.length).any((font) => font.arabic), isFalse);
    expect(
      {for (final font in subtitleFonts) font.family},
      hasLength(subtitleFonts.length),
    );

    // One that isn't here yet leaves Arabic to the player's own face.
    expect((await subtitleFontPaths('Cairo'))['fontCoversArabic'], isFalse);
    await SubtitleFonts.instance.load('Cairo');
    await SubtitleFonts.instance.load('Lato');
    final cairo = await subtitleFontPaths('Cairo');
    expect(cairo['fontPath'], endsWith('Cairo-Regular.ttf'));
    expect(cairo['fontCoversArabic'], isTrue);
    expect((await subtitleFontPaths('Lato'))['fontCoversArabic'], isFalse);
    expect((await subtitleFontPaths(''))['fontCoversArabic'], isFalse);
  });

  Future<void> pumpStrip(WidgetTester tester) => tester.pumpWidget(
    const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Align(alignment: Alignment.topCenter, child: SubtitleFontStrip()),
    ),
  );

  /// Lets the file and font work, which runs outside the test's own clock,
  /// come through.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  }

  testWidgets('a tap in the player turns the font on and leaves the strip up', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final prefs = GetIt.instance<UserPreferences>();
      await pumpStrip(tester);
      await settle(tester);
      await tester.tap(find.text('Tajawal'));
      await settle(tester);
      expect(prefs.get(UserPreferences.subtitlesFont), 'Tajawal');
      expect(find.byType(SubtitleFontStrip), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets("a font that can't be fetched leaves the old one on", (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      online = false;
      final prefs = GetIt.instance<UserPreferences>();
      await pumpStrip(tester);
      await tester.tap(find.text('Cairo'));
      await settle(tester);
      expect(prefs.get(UserPreferences.subtitlesFont), '');
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SubtitleFontStrip)),
      );
      expect(find.text(l10n.subtitleFontDownloadFailed('Cairo')), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
