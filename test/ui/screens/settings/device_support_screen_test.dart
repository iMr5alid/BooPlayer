import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/settings/settings_side_panel.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance
      ..registerSingleton<PreferenceStore>(store)
      ..registerSingleton<UserPreferences>(UserPreferences(store))
      ..registerSingleton<DeviceInfo>(
        const DeviceInfo(
          id: 'id',
          name: 'TV',
          appName: 'App',
          appVersion: '9.9.9',
        ),
      );
    PlatformDetection.setTvMode(true);
  });

  tearDown(() async {
    PlatformDetection.setTvMode(false);
    PlatformDetection.setDisplayHdrTypes(null);
    PlatformDetection.setMediaCodecCapabilities(null);
    PlatformDetection.setAudioCapabilities(null);
    await GetIt.instance.reset();
  });

  Future<AppLocalizations> pump(WidgetTester tester, String language) async {
    tester.view.physicalSize = const Size(960, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: deviceSupportScreenForTesting(),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    return lookupAppLocalizations(Locale(language));
  }

  testWidgets('the settings say which version this is', (tester) async {
    for (final (language, words) in const [
      ('ar', 'إصدار BooPlayer 9.9.9'),
      ('en', 'BooPlayer version 9.9.9'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(language),
          locale: Locale(language),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: appVersionLineForTesting()),
        ),
      );
      await tester.pump();
      expect(find.text(words), findsOneWidget);
    }
  });

  for (final language in ['ar', 'en']) {
    testWidgets('says of each what the TV said, in $language', (tester) async {
      PlatformDetection.setDisplayHdrTypes(const ['hdr10']);
      PlatformDetection.setMediaCodecCapabilities(const {
        'supportsHevc': true,
        'maxResolutionHevcWidth': 3840,
        'maxResolutionHevcHeight': 2160,
      });
      final l10n = await pump(tester, language);
      for (final name in ['4K', 'HDR10', 'Dolby Vision', 'HEVC', 'AV1', 'DTS']) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      expect(find.text(l10n.tvSupported), findsWidgets);
      expect(find.text(l10n.tvNotSupported), findsWidgets);
      // The sound was never asked about, and isn't told as missing.
      expect(find.text(l10n.tvSoundPlain), findsNothing);
      expect(find.textContaining('9.9.9'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }
}
