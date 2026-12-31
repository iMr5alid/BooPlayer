import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/booplayer/brand_font.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/playback/subtitle_fonts.dart';
import 'package:moonfin/preference/preference_constants.dart' hide AppTheme;
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/theme/app_theme.dart';
import 'package:moonfin/ui/widgets/adaptive/adaptive_list_section.dart';
import 'package:moonfin/ui/widgets/amber/amber_loading.dart';
import 'package:moonfin/ui/widgets/amber/amber_surface.dart';
import 'package:moonfin/ui/widgets/playback/loading_animation_widget.dart';
import 'package:moonfin/ui/widgets/playback/player_loading_overlay.dart';
import 'package:moonfin/ui/widgets/settings/preference_tiles.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show AppScope;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    AppScope.current = const AppScope.embyPlayer();
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance.registerSingleton<PreferenceStore>(store);
    GetIt.instance.registerSingleton<UserPreferences>(UserPreferences(store));
  });
  tearDown(() async {
    AppScope.current = const AppScope.everything();
    await GetIt.instance.reset();
  });

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.buildTheme(ThemeRegistry.active),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Material(child: child),
    ),
  );

  /// Runs [body] as a phone, and puts the platform back before the test ends.
  Future<void> onPhone(Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      expect(amberTouch, isTrue);
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  test('a new install asks for the file as it is', () {
    final prefs = GetIt.instance<UserPreferences>();
    expect(prefs.get(UserPreferences.maxBitrate), '200');
    // No limit on the picture's size.
    expect(
      prefs.get(UserPreferences.maxVideoResolution),
      MaxVideoResolution.auto,
    );
    expect(prefs.get(UserPreferences.pgsDirectPlay), isTrue);
    expect(prefs.get(UserPreferences.assDirectPlay), isTrue);
  });

  testWidgets('loading is one ring in the middle, with no words', (
    tester,
  ) async {
    await onPhone(() async {
      await pump(
        tester,
        const PlacedPlayerLoadingOverlay(label: 'Loading stream...'),
      );
      final l10n = AppLocalizations.of(tester.element(find.byType(Material)));
      await pump(
        tester,
        PlacedPlayerLoadingOverlay(label: l10n.playerLoadingStream),
      );
      expect(find.byType(LoadingAnimationWidget), findsNothing);
      expect(find.byType(Text), findsNothing);
      expect(
        tester.getCenter(find.byType(CircularProgressIndicator)),
        tester.getCenter(find.byType(AmberPlayerLoading)),
      );
    });
  });

  testWidgets('news about the wait stands above the ring', (tester) async {
    await onPhone(() async {
      await pump(tester, const PlacedPlayerLoadingOverlay(label: 'Trying again'));
      final ring = tester.getRect(find.byType(CircularProgressIndicator));
      expect(ring.center, tester.getCenter(find.byType(AmberPlayerLoading)));
      expect(
        tester.getRect(find.text('Trying again')).bottom,
        lessThan(ring.top),
      );
    });
  });

  testWidgets('settings rows are plain, in the app\'s own font', (
    tester,
  ) async {
    await onPhone(() async {
      final before = ThemeRegistry.active.id;
      ThemeRegistry.setActiveById(ThemeRegistry.amberId);
      addTearDown(() => ThemeRegistry.setActiveById(before));
      final font = ThemeRegistry.active.fontFamily;
      expect(font, isNotNull);
      await pump(
        tester,
        ListView(
          children: [
            adaptiveListSection(
              children: [
                SwitchPreferenceTile(
                  preference: UserPreferences.pgsDirectPlay,
                  title: 'One',
                  subtitle: 'About it',
                  icon: Icons.subtitles,
                ),
                SwitchPreferenceTile(
                  preference: UserPreferences.hideLibraryWatchProgress,
                  title: 'Two',
                  icon: Icons.movie,
                ),
              ],
            ),
          ],
        ),
      );
      final boxes = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((box) => box.decoration)
          .followedBy([
            for (final box in tester.widgetList<AnimatedContainer>(
              find.byType(AnimatedContainer),
            ))
              ?box.decoration,
          ])
          .whereType<BoxDecoration>();
      // The hairline between two rows is a border too, but only a bottom one.
      expect(
        boxes.where((box) => (box.border?.top.width ?? 0) > 0),
        isEmpty,
      );
      expect(find.byType(Divider), findsOneWidget);


      for (final text in ['One', 'About it', 'Two']) {
        final line = tester.widget<RichText>(
          find.descendant(
            of: find.text(text),
            matching: find.byType(RichText),
          ),
        );
        expect(line.text.style?.fontFamily, font, reason: text);
      }

      await tester.tap(find.text('Two'));
      await tester.pumpAndSettle();
      expect(
        GetIt.instance<UserPreferences>().get(
          UserPreferences.hideLibraryWatchProgress,
        ),
        isTrue,
      );
    });
  });

  test('Layali is a subtitle font only in a build that has it', () async {
    expect(subtitleFontNamed(BrandFont.family), isNull);
    await BrandFont.load(_OneFont());
    expect(BrandFont.bundled, isTrue);
    // Ahead of the ones to download.
    expect(subtitleFonts.first.family, BrandFont.family);
    expect(subtitleFonts.first.arabic, isTrue);
  });
}

/// Hands over some font as the brand one, which the repository doesn't have.
class _OneFont extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    File('assets/fonts/Lenos-Bold.ttf').readAsBytesSync(),
  );
}
