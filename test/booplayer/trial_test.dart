import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/trial.dart';
import 'package:moonfin/ui/navigation/app_router.dart';
import 'package:moonfin/ui/navigation/destinations.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A server that says it's [date], or doesn't answer without one.
Dio _server(String? date) {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) => date == null
          ? handler.reject(DioException(requestOptions: options))
          : handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                headers: Headers.fromMap({
                  'date': [date],
                }),
              ),
            ),
    ),
  );
  return dio;
}

/// A build with [text] in its trial file.
class _Build extends CachingAssetBundle {
  final String text;

  _Build(this.text);

  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(utf8.encode(text));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => Trial.current = Trial());

  var device = DateTime.utc(2027, 1, 10);
  Trial trial() => Trial(
    server: 'https://test.example',
    ends: DateTime.utc(2027, 2),
    clock: () => device,
  );

  test('every other build knows nothing of it', () {
    expect(Trial.current.isOn, isFalse);
    expect(Trial.current.hasEnded, isFalse);
    expect(Trial.current.opens('anything'), isTrue);
    for (final path in [
      Destinations.startup,
      Destinations.serverSelect,
      Destinations.embyConnect,
      Destinations.login,
      Destinations.home,
    ]) {
      expect(trialRedirect(path, activeServerId: 's'), isNull, reason: path);
    }
    expect(
      trialRedirect(Destinations.trial, activeServerId: null),
      Destinations.startup,
    );
  });

  test('a code opens its own library and no other', () async {
    device = DateTime.utc(2027, 1, 10);
    Trial.current = trial();
    for (final path in [
      Destinations.serverSelect,
      Destinations.embyConnect,
      Destinations.server,
      Destinations.login,
    ]) {
      expect(
        trialRedirect(path, activeServerId: null),
        Destinations.trial,
        reason: path,
      );
    }
    expect(
      trialRedirect(Destinations.home, activeServerId: 'from another app'),
      Destinations.trial,
    );
    await Trial.current.entered('home');
    expect(trialRedirect(Destinations.home, activeServerId: 'home'), isNull);
    expect(
      trialRedirect(Destinations.home, activeServerId: 'other'),
      Destinations.trial,
    );
  });

  test('it ends on its day, by the clock of the server', () async {
    device = DateTime.utc(2027, 1, 31, 23, 59);
    final one = trial();
    Trial.current = one;
    expect(one.hasEnded, isFalse);
    var told = 0;
    one.addListener(() => told++);

    // A device whose clock was turned back.
    device = DateTime.utc(2026, 12, 25);
    await one.askTheTime(dio: _server('Mon, 01 Feb 2027 00:00:01 GMT'));
    expect(one.hasEnded, isTrue);
    expect(told, 1);
    for (final path in [Destinations.startup, Destinations.home]) {
      expect(
        trialRedirect(path, activeServerId: 'home'),
        Destinations.trial,
        reason: path,
      );
    }

    // Kept for the next launch, without a connection.
    final later = trial();
    addTearDown(later.dispose);
    await later.load();
    expect(later.hasEnded, isTrue);
  });

  test('a clock that runs ahead closes nothing for long', () async {
    device = DateTime.utc(2030);
    final one = trial();
    expect(one.hasEnded, isTrue);
    await one.askTheTime(dio: _server('Sun, 10 Jan 2027 08:00:00 GMT'));
    expect(one.hasEnded, isFalse);
    device = device.add(const Duration(days: 30));
    expect(one.hasEnded, isTrue);
    await one.askTheTime(dio: _server(null));
    expect(one.hasEnded, isTrue);
  });

  test('a build says whom it is for', () async {
    await Trial.start(bundle: _Build('{}'));
    expect(Trial.current.isOn, isFalse);
    await Trial.start(bundle: _Build('not json'));
    expect(Trial.current.isOn, isFalse);
    await Trial.start();
    expect(Trial.current.isOn, isFalse, reason: 'the project has no address');

    await Trial.start(
      bundle: _Build(
        '{"server": "https://test.example", "ends": "2027-02-01"}',
      ),
    );
    addTearDown(Trial.current.dispose);
    expect(Trial.current.server, 'https://test.example');
    expect(Trial.current.ends, DateTime.utc(2027, 2));
  });

  test('a code is the same however it is typed', () {
    expect(Trial.clean(' k7m4-q2xp '), 'K7M4Q2XP');
    expect(Trial.clean('K7M4 Q2XP'), 'K7M4Q2XP');
    expect(Trial.clean('--'), isEmpty);
  });

  test('reads the time servers write', () {
    expect(
      Trial.readHttpDate('Fri, 01 Jan 2027 09:22:27 GMT'),
      DateTime.utc(2027, 1, 1, 9, 22, 27),
    );
    expect(Trial.readHttpDate('soon'), isNull);
    expect(Trial.readHttpDate(null), isNull);
  });
}
