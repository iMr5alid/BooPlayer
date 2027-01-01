import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/widgets/playback/amber_subtitle_look.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart' show AppScope;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ar'));
  late UserPreferences prefs;
  late int applied;

  setUp(() async {
    await GetIt.instance.reset();
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);
    GetIt.instance.registerSingleton<UserPreferences>(prefs);
    AppScope.current = const AppScope.embyPlayer();
    applied = 0;
  });
  tearDown(() async {
    AppScope.current = const AppScope.everything();
    PlatformDetection.setTvMode(false);
    await GetIt.instance.reset();
  });

  Future<void> open(
    WidgetTester tester, {
    bool tv = true,
    bool hdr = false,
    String language = 'ar',
  }) async {
    PlatformDetection.setTvMode(tv);
    tester.view.physicalSize = tv ? const Size(960, 540) : const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AmberSubtitleLook(
          prefs: prefs,
          hdr: hdr,
          apply: () async => applied++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  const up = LogicalKeyboardKey.arrowUp;
  const down = LogicalKeyboardKey.arrowDown;
  const left = LogicalKeyboardKey.arrowLeft;
  const right = LogicalKeyboardKey.arrowRight;

  testWidgets('a remote changes the size, the box and the height', (
    tester,
  ) async {
    for (final language in ['ar', 'en']) {
      await prefs.set(UserPreferences.subtitlesTextSize, 20.0);
      await prefs.set(UserPreferences.subtitlesBackgroundColor, 0);
      await open(tester, language: language);
      await press(tester, up);
      await press(tester, down);
      await press(tester, right);
      expect(prefs.get(UserPreferences.subtitlesTextSize), 22);
      await press(tester, left);
      await press(tester, left);
      expect(prefs.get(UserPreferences.subtitlesTextSize), 18);
      await press(tester, down);
      await press(tester, right);
      expect(
        prefs.get(UserPreferences.subtitlesBackgroundColor),
        AmberSubtitleLook.softBox,
      );
      await press(tester, LogicalKeyboardKey.select);
      expect(
        prefs.get(UserPreferences.subtitlesBackgroundColor),
        AmberSubtitleLook.fullBox,
      );
      await press(tester, right);
      expect(prefs.get(UserPreferences.subtitlesBackgroundColor), 0);
      await tester.pumpWidget(const SizedBox());
    }
    expect(applied, 12);

    await open(tester);
    for (var i = 0; i < 9; i++) {
      await press(tester, down);
    }
    await press(tester, right);
    expect(
      prefs.get(UserPreferences.subtitlesOffsetPosition),
      closeTo(0.06, 1e-9),
    );
  });

  testWidgets('a television has the fonts here, a phone has its own page', (
    tester,
  ) async {
    await open(tester);
    expect(find.text(l10n.subtitleFont), findsOneWidget);
    expect(find.text(l10n.subtitleLookNoteRemote), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await open(tester, tv: false);
    expect(find.text(l10n.subtitleFont), findsNothing);
    await tester.tap(find.byIcon(Icons.chevron_right_rounded).first);
    await tester.pumpAndSettle();
    expect(prefs.get(UserPreferences.subtitlesTextSize), 22);
  });

  testWidgets('a picture in HDR changes the look kept for it', (tester) async {
    await open(tester, hdr: true);
    await press(tester, down);
    await press(tester, right);
    expect(prefs.get(UserPreferences.subtitlesHdrTextSize), 22);
    expect(prefs.get(UserPreferences.subtitlesTextSize), 20);
  });
}
