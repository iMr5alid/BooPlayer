import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/settings/live_preview/settings_live_preview.dart';
import 'package:moonfin/ui/screens/settings/subtitle_customization_screen.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart' show AppScope;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ar'));

  setUp(() async {
    await GetIt.instance.reset();
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance.registerSingleton<PreferenceStore>(store);
    GetIt.instance.registerSingleton<UserPreferences>(UserPreferences(store));
    AppScope.current = const AppScope.embyPlayer();
  });
  tearDown(() async {
    AppScope.current = const AppScope.everything();
    PlatformDetection.setTvMode(false);
    await GetIt.instance.reset();
  });

  for (final (name, size, tv) in [
    ('a television', const Size(960, 540), true),
    ('a tablet on its side', const Size(1180, 820), false),
    ('a phone on its side', const Size(844, 390), false),
    ('a phone', const Size(390, 844), false),
  ]) {
    testWidgets('$name shows the options and the preview', (tester) async {
      PlatformDetection.setTvMode(tv);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SubtitleCustomizationScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final list = tester.getRect(find.byType(ListView).first);
      final preview = tester.getRect(find.byType(SubtitleLookPreview));
      expect(list.height, greaterThan(size.height * 0.4));
      expect(list.overlaps(preview), isFalse);
      expect(preview.width, greaterThan(size.width * 0.35));
      expect(find.text(l10n.textFillColor).hitTestable(), findsOneWidget);
    });
  }
}
