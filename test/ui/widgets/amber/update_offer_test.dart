import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin/booplayer/app_update.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/screens/settings/settings_side_panel.dart';
import 'package:moonfin/ui/widgets/amber/amber_notice.dart';
import 'package:moonfin/ui/widgets/amber/ghost_launch.dart';
import 'package:moonfin/ui/widgets/amber/update_offer.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart' show AppScope, DeviceInfo;

class _Updates extends AppUpdates {
  _Updates() : super(onAndroid: true);

  NewVersion? found = NewVersion(
    version: '3.4.0',
    file: Uri.parse('https://github.com/a.apk'),
    size: 10,
    checksum: 'x',
  );
  var wentQuiet = 0;
  var fetched = 0;
  var opens = true;
  var offline = false;
  final installed = <String>[];
  void Function(double)? progress;
  bool Function()? stopped;
  // Made when it's asked for, or the test's clock doesn't run it.
  late Completer<File?> file;

  @override
  Future<NewVersion?> due() async => found;

  @override
  Future<NewVersion?> look() async =>
      offline ? throw const SocketException('offline') : found;

  @override
  void told() => found = null;

  @override
  Future<void> putOff(NewVersion version) async => wentQuiet++;

  @override
  Future<File?> fetch(
    NewVersion version, {
    required void Function(double done) onProgress,
    required bool Function() stopped,
  }) {
    fetched++;
    file = Completer();
    progress = onProgress;
    this.stopped = stopped;
    return file.future;
  }

  @override
  Future<bool> install(File file) async {
    installed.add(file.path);
    return opens;
  }
}

void main() {
  late _Updates updates;
  final navigator = GlobalKey<NavigatorState>();

  setUp(() {
    AppScope.current = const AppScope.embyPlayer();
    updates = _Updates();
    GetIt.instance.registerSingleton<AppUpdates>(updates);
    GhostLaunch.played();
  });
  tearDown(() async {
    GhostLaunch.forget();
    PlatformDetection.setTvMode(false);
    AppScope.current = const AppScope.everything();
    await GetIt.instance.reset();
  });

  Future<AppLocalizations> pump(WidgetTester tester, String language) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const UpdateWatch(child: Scaffold(body: Text('home'))),
      ),
    );
    await tester.pumpAndSettle();
    return lookupAppLocalizations(Locale(language));
  }

  Future<void> waits(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  for (final language in ['ar', 'en']) {
    testWidgets('a finger updates it, in $language', (tester) async {
      final l10n = await pump(tester, language);
      await waits(tester);
      expect(find.text(l10n.updateOfferTitle('3.4.0')), findsOneWidget);
      expect(find.text(l10n.updateOfferBody), findsOneWidget);
      await tester.tap(find.text(l10n.update));
      await tester.pumpAndSettle();
      expect(find.text('0%'), findsOneWidget);
      updates.progress!(0.427);
      await tester.pump();
      expect(find.text('42%'), findsOneWidget);
      updates.file.complete(File('/update/a.apk'));
      await tester.pumpAndSettle();
      expect(updates.installed, ['/update/a.apk']);
      expect(find.text(l10n.updateOfferAllow), findsOneWidget);
      // Android wanted leave first, so it's pressed again.
      await tester.tap(find.text(l10n.update));
      updates.file.complete(File('/update/a.apk'));
      await tester.pumpAndSettle();
      expect(updates.installed, hasLength(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a remote does all of it, in $language', (tester) async {
      PlatformDetection.setTvMode(true);
      final l10n = await pump(tester, language);
      await waits(tester);
      // It starts on the update.
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(updates.fetched, 1);
      expect(find.text(l10n.downloadingUpdate), findsOneWidget);
      updates.file.completeError(const SocketException('gone'));
      await tester.pumpAndSettle();
      expect(find.text(l10n.updateDownloadFailed), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(updates.fetched, 2);
      updates.file.complete(File('/update/a.apk'));
      await tester.pumpAndSettle();
      expect(updates.installed, hasLength(1));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(updates.wentQuiet, 1);
      expect(find.text(l10n.updateOfferTitle('3.4.0')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('not now closes it, and it is not said twice', (tester) async {
    final l10n = await pump(tester, 'en');
    await waits(tester);
    await tester.tap(find.text(l10n.notNow));
    await tester.pumpAndSettle();
    expect(updates.wentQuiet, 1);
    await waits(tester);
    expect(find.text(l10n.updateOfferTitle('3.4.0')), findsNothing);
  });

  testWidgets('cancel stops the download', (tester) async {
    final l10n = await pump(tester, 'en');
    await waits(tester);
    await tester.tap(find.text(l10n.update));
    await tester.pumpAndSettle();
    expect(updates.stopped!(), isFalse);
    await tester.tap(find.text(l10n.cancel));
    await tester.pumpAndSettle();
    expect(updates.stopped!(), isTrue);
    updates.progress!(0.9);
    updates.file.complete(null);
    await tester.pumpAndSettle();
    expect(updates.installed, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an installer that does not open is a failure', (tester) async {
    updates.opens = false;
    final l10n = await pump(tester, 'en');
    await waits(tester);
    await tester.tap(find.text(l10n.update));
    updates.file.complete(File('/update/a.apk'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.updateDownloadFailed), findsOneWidget);
    expect(find.text(l10n.tryAgain), findsOneWidget);
  });

  testWidgets('it waits for the opening to finish', (tester) async {
    GhostLaunch.forget();
    final l10n = await pump(tester, 'en');
    await waits(tester);
    expect(find.text(l10n.updateOfferTitle('3.4.0')), findsNothing);
    GhostLaunch.played();
    await waits(tester);
    expect(find.text(l10n.updateOfferTitle('3.4.0')), findsOneWidget);
  });

  testWidgets('never over a film, and after it', (tester) async {
    final l10n = await pump(tester, 'en');
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('film')),
        ),
      ),
    );
    await waits(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await waits(tester);
    expect(find.text(l10n.updateOfferTitle('3.4.0')), findsNothing);
    expect(updates.found, isNotNull);
    navigator.currentState!.pop();
    await waits(tester);
    expect(find.text(l10n.updateOfferTitle('3.4.0')), findsOneWidget);
  });

  testWidgets('nothing new, nothing said', (tester) async {
    updates.found = null;
    await pump(tester, 'en');
    await waits(tester);
    expect(find.byType(Dialog), findsNothing);
  });

  for (final language in ['ar', 'en']) {
    testWidgets('the version in settings looks when pressed, in $language', (
      tester,
    ) async {
      PlatformDetection.setTvMode(true);
      AmberNotice.navigator = navigator;
      addTearDown(() => AmberNotice.navigator = null);
      GetIt.instance.registerSingleton(
        const DeviceInfo(
          id: 'a',
          name: 'TV',
          appName: 'BooPlayer',
          appVersion: '3.3.0',
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          locale: Locale(language),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: appVersionLineForTesting()),
        ),
      );
      await tester.pumpAndSettle();
      final l10n = lookupAppLocalizations(Locale(language));
      Future<void> press() async {
        await tester.tap(find.text(l10n.settingsCheckForUpdates));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      expect(find.textContaining('3.3.0'), findsOneWidget);
      updates.offline = true;
      await press();
      expect(find.text(l10n.couldNotCheckForUpdates), findsOneWidget);
      updates.offline = false;
      final found = updates.found;
      updates.found = null;
      await press();
      expect(find.text(l10n.youAreUpToDate), findsOneWidget);
      updates.found = found;
      await press();
      expect(find.text(l10n.updateOfferTitle('3.4.0')), findsOneWidget);
      AmberNotice.hide();
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }
}
