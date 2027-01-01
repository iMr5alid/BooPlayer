import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/booplayer/app_update.dart';
import 'package:server_core/server_core.dart' show AppScope;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final bytes = List<int>.generate(300000, (i) => i % 251);
  final checksum = '${sha256.convert(bytes)}';
  late Directory cache;
  late PreferenceStore store;
  late DateTime now;
  late List<http.BaseRequest> asked;
  late Map<String, Object?> release;
  late List<int> sent;
  var answers = 200;

  Map<String, Object?> asset([Map<String, Object?> changed = const {}]) => {
    'name': 'BooPlayer-Android.apk',
    'size': bytes.length,
    'state': 'uploaded',
    'digest': 'sha256:$checksum',
    'browser_download_url':
        'https://github.com/iMr5alid/BooPlayer/releases/download/v3.4.0/BooPlayer-Android.apk',
    ...changed,
  };

  AppUpdates updates({String version = '3.3.0', String? installer}) =>
      AppUpdates(
        store: store,
        onAndroid: true,
        now: () => now,
        cache: () async => cache,
        currentVersion: () async => version,
        installer: () async => installer,
        client: () => MockClient((request) async {
          asked.add(request);
          return request.url.host == 'api.github.com'
              ? http.Response(jsonEncode(release), answers)
              : http.Response.bytes(sent, answers);
        }),
      );

  setUp(() async {
    AppScope.current = const AppScope.embyPlayer();
    SharedPreferences.setMockInitialValues({});
    store = PreferenceStore();
    await store.init();
    cache = await Directory.systemTemp.createTemp('update_test');
    now = DateTime(2027, 1, 2, 20);
    asked = [];
    answers = 200;
    sent = bytes;
    release = {
      'tag_name': 'v3.4.0',
      'assets': [
        {'name': 'BooPlayer-LG.ipk', 'size': 5},
        asset(),
      ],
    };
  });
  tearDown(() {
    AppScope.current = const AppScope.everything();
    cache.deleteSync(recursive: true);
  });

  test('a newer release is found, in this app\'s own releases', () async {
    final found = await updates().due();
    expect(found?.version, '3.4.0');
    expect(found?.size, bytes.length);
    expect(
      asked.single.url.toString(),
      'https://api.github.com/repos/iMr5alid/BooPlayer/releases/latest',
    );
    expect(asked.single.headers['User-Agent'], 'BooPlayer');
  });

  test('the same version or an older one is no news', () async {
    expect(await updates(version: '3.4.0').due(), isNull);
    expect(await updates(version: '3.10.0').due(), isNull);
    expect(await updates(version: '4.0.0').due(), isNull);
    expect(AppUpdates.isNewer('3.10.0', '3.9.9'), isTrue);
    expect(AppUpdates.isNewer('3.4', '3.3.9'), isTrue);
    expect(AppUpdates.isNewer('3.4', '3.4.0'), isFalse);
    expect(AppUpdates.isNewer('3.4.1', '3.4.0+30000172'), isTrue);
  });

  test('a release without a whole file of the right name is passed over', () {
    for (final changed in <Map<String, Object?>>[
      {'name': 'BooPlayer-Android (1).apk'},
      {'state': 'starter'},
      {'digest': null},
      {'size': 0},
      {'browser_download_url': 'http://github.com/a.apk'},
      {'browser_download_url': 'https://example.com/a.apk'},
    ]) {
      expect(
        AppUpdates.read({
          'tag_name': 'v3.4.0',
          'assets': [asset(changed)],
        }),
        isNull,
        reason: '$changed',
      );
    }
    expect(AppUpdates.read({'tag_name': 'v3.4.0', 'assets': const []}), isNull);
    expect(AppUpdates.read('nothing'), isNull);
  });

  test('it waits until the viewer has heard of it, and looks seldom', () async {
    final app = updates();
    expect(await app.due(), isNotNull);
    expect(await app.due(), isNotNull);
    app.told();
    expect(await app.due(), isNull);
    expect(asked, hasLength(1));
    now = now.add(const Duration(hours: 7));
    expect(await app.due(), isNotNull);
    expect(asked, hasLength(2));
  });

  test('put off, it keeps quiet for days, but not about a newer one', () async {
    final app = updates();
    await app.putOff((await app.due())!);
    expect(await updates().due(), isNull);
    now = now.add(const Duration(days: 4));
    expect(await updates().due(), isNotNull);
    await app.putOff((await updates().due())!);
    release['tag_name'] = 'v3.5.0';
    expect((await updates().due())?.version, '3.5.0');
  });

  test('no connection is no message, and the next time asks again', () async {
    answers = 503;
    final app = updates();
    expect(await app.due(), isNull);
    await expectLater(app.look(), throwsA(isA<HttpException>()));
    answers = 200;
    expect(await app.due(), isNotNull);
  });

  test('a store, another device and Moonfin itself never ask', () async {
    expect(await updates(installer: 'com.android.vending').due(), isNull);
    final apple = AppUpdates(onAndroid: false);
    expect(apple.offered, isFalse);
    expect(await apple.due(), isNull);
    AppScope.current = const AppScope.everything();
    expect(updates().offered, isFalse);
    expect(asked, isEmpty);
  });

  test('the file arrives whole, and only once', () async {
    final app = updates();
    final found = (await app.due())!;
    final seen = <double>[];
    Future<File?> fetch() =>
        app.fetch(found, onProgress: seen.add, stopped: () => false);
    final file = (await fetch())!;
    expect(await file.readAsBytes(), bytes);
    expect(file.parent.path, '${cache.path}/update');
    expect(seen.last, 1);
    expect(asked, hasLength(2));
    // Android closed the app to let it install, and the viewer came back.
    expect((await fetch())!.path, file.path);
    expect(asked, hasLength(2));
    // What's left of it goes once it's installed.
    expect(await updates(version: '3.4.0').due(), isNull);
    expect(file.existsSync(), isFalse);
  });

  test('a file that is not the one in the release is thrown away', () async {
    final app = updates();
    final found = (await app.due())!;
    Future<File?> fetch() =>
        app.fetch(found, onProgress: (_) {}, stopped: () => false);
    for (final wrong in [
      [...bytes]..[9] = 7,
      bytes.sublist(10),
      [...bytes, 1],
    ]) {
      sent = wrong;
      await expectLater(fetch(), throwsA(isA<FileSystemException>()));
      expect(
        Directory('${cache.path}/update').listSync(recursive: true),
        isEmpty,
      );
    }
    answers = 404;
    await expectLater(fetch(), throwsA(isA<HttpException>()));
    answers = 200;
    sent = bytes;
    expect(await fetch(), isNotNull);
  });

  test('a damaged file left behind is downloaded again', () async {
    final app = updates();
    final found = (await app.due())!;
    Future<File?> fetch() =>
        app.fetch(found, onProgress: (_) {}, stopped: () => false);
    final file = (await fetch())!;
    file.writeAsBytesSync([...bytes]..[3] = 99);
    expect(await (await fetch())!.readAsBytes(), bytes);
    expect(asked, hasLength(3));
  });

  test('stopping leaves nothing behind', () async {
    final app = updates();
    final found = (await app.due())!;
    expect(
      await app.fetch(found, onProgress: (_) {}, stopped: () => true),
      isNull,
    );
    expect(
      Directory('${cache.path}/update').listSync(recursive: true),
      isEmpty,
    );
  });

  test('the file goes to Android by its path', () async {
    const channel = MethodChannel('org.moonfin.androidtv/app_update');
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    expect(await updates().install(File('/a/b.apk')), isTrue);
    expect(calls.single.method, 'install');
    expect(calls.single.arguments, {'path': '/a/b.apk'});
  });
}
