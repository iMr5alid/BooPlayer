import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/booplayer/viewer_profile.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/amber/viewer_profile_screen.dart';
import 'package:moonfin/ui/widgets/amber/amber_avatars.dart';
import 'package:moonfin/ui/widgets/bottom_nav/bottom_nav_tab.dart';
import 'package:moonfin/ui/widgets/credential_field.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart' show AppScope;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final profiles = ViewerProfiles.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    profiles
      ..reset()
      ..active = true;
  });
  tearDown(profiles.reset);

  group('What a viewer is called', () {
    test('an email address is cut down to the part that reads as a name', () {
      expect(profiles.nameOf('u', 'someone.long@example.com'), 'someone.long');
      expect(profiles.nameOf('u', 'Nora'), 'Nora');
      expect(profiles.nameOf('u', '@odd'), '@odd');
    });

    test('the picked name wins, and outlives the app being closed', () async {
      await profiles.save('u', name: '  أبو   سعد ', avatar: 'm3');
      expect(profiles.nameOf('u', 'x@example.com'), 'أبو سعد');
      expect(profiles.nameOf('other', 'x@example.com'), 'x');

      profiles
        ..reset()
        ..active = true;
      expect(profiles.of('u'), isNull);
      await profiles.load();
      expect(profiles.nameOf('u', 'x@example.com'), 'أبو سعد');
      expect(profiles.avatarOf('u'), 'm3');
    });

    test('a long name is kept to what fits', () async {
      await profiles.save('u', name: 'n' * 60);
      expect(profiles.of('u')!.name, hasLength(ViewerProfiles.longestName));
    });

    test('it is offered once to each account, and never in Moonfin', () async {
      expect(profiles.shouldAsk(null), isFalse);
      expect(profiles.shouldAsk('u'), isTrue);
      await profiles.save('u');
      expect(profiles.shouldAsk('u'), isFalse);
      expect(profiles.nameOf('u', 'x@example.com'), 'x');
      expect(profiles.shouldAsk('v'), isTrue);

      profiles.active = false;
      expect(profiles.shouldAsk('v'), isFalse);
      expect(profiles.nameOf('v', 'x@example.com'), 'x@example.com');
    });
  });

  group('The page', () {
    Future<void> open(
      WidgetTester tester, {
      bool welcomes = true,
      Locale locale = const Locale('ar'),
      Size size = const Size(390, 844),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      ViewerProfileScreen(userId: 'u', welcomes: welcomes),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      if (PlatformDetection.isTV) {
        // The caret of its field never rests.
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      } else {
        await tester.pumpAndSettle();
      }
    }

    testWidgets('asks, then greets by name and avatar', (tester) async {
      await open(tester);
      expect(find.textContaining('اسمك الطيب'), findsOneWidget);
      expect(find.text('اختر الافاتار اللي يناسبك'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'سعد');
      await tester.tap(find.byKey(const ValueKey('avatar-m4')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('التالي'));
      await tester.pumpAndSettle();

      final hello = tester.getCenter(find.text('ياهلا فيك'));
      final face = tester.getCenter(find.byType(BottomNavAvatar));
      final name = tester.getCenter(find.text('سعد'));
      expect(hello.dy, lessThan(face.dy));
      expect(face.dy, lessThan(name.dy));
      expect(
        tester.widget<AmberAvatarFace>(find.byType(AmberAvatarFace)).id,
        'm4',
      );

      await tester.tap(find.text('ابدأ'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
      expect(profiles.of('u'), (name: 'سعد', avatar: 'm4'));
    });

    testWidgets('a remote reaches the faces and picks one', (tester) async {
      AppScope.current = const AppScope.embyPlayer();
      PlatformDetection.setTvMode(true);
      addTearDown(() {
        PlatformDetection.setTvMode(false);
        AppScope.current = const AppScope.everything();
      });
      final store = PreferenceStore();
      await store.init();
      GetIt.instance.registerSingleton<UserPreferences>(UserPreferences(store));
      addTearDown(() => GetIt.instance.unregister<UserPreferences>());
      await open(tester, welcomes: false, size: const Size(1150, 647));
      // The name first, which waits to be pressed before it takes letters.
      expect(find.byType(CredentialField), findsOneWidget);
      // The two tabs, then the faces.
      for (var i = 0; i < 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester
            .widgetList<Semantics>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is Semantics &&
                    (widget.properties.selected ?? false) &&
                    (widget.properties.label?.isNotEmpty ?? false),
              ),
            )
            .length,
        1,
      );
    });

    testWidgets('can be skipped, and is not asked again', (tester) async {
      await open(tester);
      await tester.tap(find.text('تخطي'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
      expect(find.text('ياهلا فيك'), findsNothing);
      expect(profiles.shouldAsk('u'), isFalse);
      expect(profiles.avatarOf('u'), isNull);
    });

    testWidgets('women are behind their own tab', (tester) async {
      await open(tester, locale: const Locale('en'));
      expect(find.byKey(const ValueKey('avatar-f1')), findsNothing);
      await tester.tap(find.text('Women'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('avatar-m1')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('avatar-f2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome'), findsOneWidget);
      expect(profiles.avatarOf('u'), 'f2');
    });

    testWidgets('changes them later without the greeting', (tester) async {
      await profiles.save('u', name: 'Nora', avatar: 'f5');
      await open(tester, welcomes: false, locale: const Locale('en'));
      expect(find.text('Nora'), findsOneWidget);
      expect(find.text('Skip'), findsNothing);
      // Picking the same one again takes it off.
      await tester.ensureVisible(find.byKey(const ValueKey('avatar-f5')));
      await tester.tap(find.byKey(const ValueKey('avatar-f5')));
      await tester.enterText(find.byType(TextField), 'Noor');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
      expect(profiles.of('u'), (name: 'Noor', avatar: null));
    });
  });

  testWidgets('a long account name gets smaller, not cut', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 120,
            child: AccountNameLine(
              'a.very.long.address.indeed@example.com',
              style: TextStyle(fontSize: 14),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.overflow, isNull);
    expect(text.textDirection, TextDirection.ltr);
  });
}
