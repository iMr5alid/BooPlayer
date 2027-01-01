import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/services/emby_connect_service.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/screens/auth/emby_connect_code.dart';
import 'package:moonfin/ui/widgets/sign_in_qr_code.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart' show AppScope;

void main() {
  final l10n = lookupAppLocalizations(const Locale('ar'));
  late List<String> confirmed;
  late int passwords;

  setUp(() {
    AppScope.current = const AppScope.embyPlayer();
    PlatformDetection.setTvMode(true);
    confirmed = [];
    passwords = 0;
  });
  tearDown(() {
    AppScope.current = const AppScope.everything();
    PlatformDetection.setTvMode(false);
  });

  Future<void> open(
    WidgetTester tester, {
    required Future<EmbyConnectPin> Function() createPin,
    required Future<EmbyConnectPinState> Function(EmbyConnectPin) checkPin,
    String language = 'ar',
    Size size = const Size(960, 540),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: EmbyConnectCode(
          createPin: createPin,
          checkPin: checkPin,
          onConfirmed: (pin) async => confirmed.add(pin.code),
          onUsePassword: () => passwords++,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  testWidgets('shows the code, its address and a QR for the phone', (
    tester,
  ) async {
    for (final language in ['ar', 'en']) {
      await open(
        tester,
        language: language,
        createPin: () async => const EmbyConnectPin('81323'),
        checkPin: (_) async => EmbyConnectPinState.waiting,
      );
      expect(find.text('81323'), findsOneWidget);
      expect(find.text('emby.media/pin'), findsOneWidget);
      expect(
        tester.widget<SignInQrCode>(find.byType(SignInQrCode)).data,
        'https://emby.media/pin.html',
      );
      expect(tester.takeException(), isNull);
      await close(tester);
    }
  });

  testWidgets('signs in once the phone has confirmed it', (tester) async {
    final answers = [
      EmbyConnectPinState.waiting,
      EmbyConnectPinState.confirmed,
    ];
    await open(
      tester,
      createPin: () async => const EmbyConnectPin('81323'),
      checkPin: (_) async =>
          answers.isEmpty ? EmbyConnectPinState.waiting : answers.removeAt(0),
    );
    await tester.pump(EmbyConnectCode.askEvery);
    await tester.pump();
    expect(confirmed, isEmpty);
    await tester.pump(EmbyConnectCode.askEvery);
    await tester.pump();
    expect(confirmed, ['81323']);
    await close(tester);
  });

  testWidgets('puts up a new code when one runs out', (tester) async {
    final codes = ['11111', '22222'];
    await open(
      tester,
      createPin: () async => EmbyConnectPin(codes.removeAt(0)),
      checkPin: (pin) async => pin.code == '11111'
          ? EmbyConnectPinState.expired
          : EmbyConnectPinState.waiting,
    );
    expect(find.text('11111'), findsOneWidget);
    await tester.pump(EmbyConnectCode.askEvery);
    await tester.pump();
    expect(find.text('11111'), findsNothing);
    expect(find.text('22222'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a lost connection is waited out', (tester) async {
    var asked = 0;
    await open(
      tester,
      createPin: () async => const EmbyConnectPin('81323'),
      checkPin: (_) async => ++asked == 1
          ? throw StateError('no network')
          : EmbyConnectPinState.confirmed,
    );
    await tester.pump(EmbyConnectCode.askEvery);
    await tester.pump();
    expect(find.text('81323'), findsOneWidget);
    await tester.pump(EmbyConnectCode.askEvery);
    await tester.pump();
    expect(confirmed, ['81323']);
    await close(tester);
  });

  testWidgets('offers another try without a code, and the form with one', (
    tester,
  ) async {
    var tries = 0;
    await open(
      tester,
      createPin: () async => ++tries == 1
          ? throw StateError('no network')
          : const EmbyConnectPin('81323'),
      checkPin: (_) async => EmbyConnectPinState.waiting,
    );
    expect(find.text(l10n.embyConnectNetworkError), findsOneWidget);
    await tester.tap(find.text(l10n.tryAgain));
    await tester.pump();
    await tester.pump();
    expect(find.text('81323'), findsOneWidget);
    await tester.tap(find.text(l10n.embyPinUsePassword));
    expect(passwords, 1);
    await close(tester);
  });
}
