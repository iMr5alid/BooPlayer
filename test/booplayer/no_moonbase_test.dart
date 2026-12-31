import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/auth/repositories/session_repository.dart';
import 'package:moonfin/data/services/moonbase_endpoint.dart';
import 'package:moonfin/data/services/plugin_sync_service.dart';
import 'package:moonfin/preference/seerr_preferences.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/util/signed_in_server_features.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements MediaServerClient {}

class _MockSessionRepository extends Mock implements SessionRepository {}

/// A server with Moonbase, counting what it is asked.
class _ServerAdapter implements HttpClientAdapter {
  final asked = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked.add(options.uri.path);
    return ResponseBody.fromString(
      '{"installed": true, "settingsSyncEnabled": true}',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UserPreferences prefs;
  late _MockClient client;
  late _ServerAdapter server;
  late PluginSyncService service;

  setUp(() async {
    AppScope.current = const AppScope.embyPlayer();
    SharedPreferences.setMockInitialValues({
      'pref_last_server_id': 'srv1',
      'pref_last_user_id': 'user1',
    });
    final store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);

    final session = _MockSessionRepository();
    when(() => session.activeUserId).thenReturn('user1');
    GetIt.instance.registerSingleton<SeerrPreferences>(
      SeerrPreferences(store, session),
    );

    client = _MockClient();
    when(() => client.baseUrl).thenReturn('http://with-moonbase.test');
    when(() => client.accessToken).thenReturn('token');
    when(() => client.serverType).thenReturn(ServerType.emby);
    when(() => client.deviceInfo).thenReturn(
      const DeviceInfo(
        id: 'dev1',
        name: 'test',
        appName: 'booplayer',
        appVersion: '0.0.0',
      ),
    );

    server = _ServerAdapter();
    service = PluginSyncService(
      prefs,
      store,
      dio: Dio()..httpClientAdapter = server,
    );
    addTearDown(service.dispose);
  });

  tearDown(() async {
    AppScope.current = const AppScope.everything();
    await GetIt.instance.reset();
  });

  test('signing in asks Moonbase nothing, even where it is installed', () async {
    await service.syncOnLogin(client, serverId: 'srv1');
    await service.pullLatestSettings(client);
    await service.pushSettings(client, force: true);

    expect(await service.refreshAvailability(client), isFalse);
    expect(await moonbaseEndpoint(client, Dio()), isNull);
    expect(service.pluginAvailable, isFalse);
    expect(server.asked, isEmpty);
  });

  test('sign-in does not wait for it or touch the home rows', () async {
    expect(
      service.isPluginKnownMissingForServer(client, serverId: 'srv1'),
      isTrue,
    );
    await service.syncOnLogin(client, serverId: 'srv1');
    expect(prefs.containsPreference(UserPreferences.homeSectionsJson), isFalse);
  });

  test('the settings that belong to it are not offered', () {
    expect(ServerType.emby.features.supportsMoonfinPlugin, isFalse);
    expect(serverHasMoonfinPlugin(client), isFalse);
    expect(
      anyServerTypeSupports([
        ServerType.emby,
      ], (f) => f.supportsMoonfinPlugin),
      isFalse,
    );
  });
}
