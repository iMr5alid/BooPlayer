import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/auth/models/user.dart';
import 'package:moonfin/auth/repositories/session_repository.dart';
import 'package:moonfin/auth/repositories/user_repository.dart';
import 'package:moonfin/data/models/aggregated_library.dart';
import 'package:moonfin/data/repositories/user_views_repository.dart';
import 'package:moonfin/data/services/media_server_client_factory.dart';
import 'package:moonfin/data/services/plugin_sync_service.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/seerr_preferences.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/navigation/destinations.dart';
import 'package:moonfin/ui/widgets/amber/amber_tv_rail.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';
import 'package:moonfin/ui/widgets/overlay_sheet.dart';
import 'package:moonfin/util/game_library.dart';
import 'package:playback_core/playback_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeUserRepository extends Fake implements UserRepository {
  @override
  User? get currentUser => null;
  @override
  Stream<User?> get currentUserStream => const Stream.empty();
}

class _FakeUserViewsRepository extends ChangeNotifier
    implements UserViewsRepository {
  @override
  Future<List<AggregatedLibrary>> getUserViews() async => _libraries;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePluginSyncService extends ChangeNotifier
    implements PluginSyncService {
  @override
  bool get seerrAvailable => false;

  @override
  bool get seerrEntryAvailable => false;

  @override
  bool get calendarAvailable => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSessionRepository extends Fake implements SessionRepository {
  @override
  String? get activeUserId => null;
}

class _FakeGameLibraryRegistry extends Fake implements GameLibraryRegistry {
  @override
  bool get loaded => false;
  @override
  Future<void> refresh() async {}
}

class _FakePlaybackManager extends Fake implements PlaybackManager {
  @override
  final PlayerState state = PlayerState();
  @override
  final QueueService queueService = QueueService();
}

class _FakeClientFactory extends Fake implements MediaServerClientFactory {}

// Both servers number their libraries from 1, as Emby does.
const _libraries = [
  AggregatedLibrary(
    id: '1',
    name: 'Movies',
    collectionType: 'movies',
    serverId: 's1',
  ),
  AggregatedLibrary(
    id: '1',
    name: 'Shows',
    collectionType: 'tvshows',
    serverId: 's2',
  ),
  AggregatedLibrary(
    id: '2',
    name: 'Live TV',
    collectionType: 'livetv',
    serverId: 's1',
  ),
];

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    final prefs = UserPreferences(store);
    final getIt = GetIt.instance;
    getIt.registerSingleton<PreferenceStore>(store);
    getIt.registerSingleton<UserPreferences>(prefs);
    getIt.registerSingleton<UserRepository>(_FakeUserRepository());
    getIt.registerSingleton<UserViewsRepository>(_FakeUserViewsRepository());
    getIt.registerSingleton<PluginSyncService>(_FakePluginSyncService());
    getIt.registerSingleton<SeerrPreferences>(
      SeerrPreferences(store, _FakeSessionRepository()),
    );
    getIt.registerSingleton<GameLibraryRegistry>(_FakeGameLibraryRegistry());
    getIt.registerSingleton<PlaybackManager>(_FakePlaybackManager());
    getIt.registerSingleton<MediaServerClientFactory>(_FakeClientFactory());
  });

  tearDown(() async {
    NavigationLayout.chromeFocusRoots.clear();
    await GetIt.instance.reset();
  });

  late FocusNode content, play, save;

  /// A title open over Home, with the menu beside it.
  Future<void> pump(
    WidgetTester tester, {
    bool buttons = true,
    String route = '/title',
  }) async {
    content = FocusNode();
    play = FocusNode();
    save = FocusNode();
    addTearDown(content.dispose);
    addTearDown(play.dispose);
    addTearDown(save.dispose);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('home')),
        GoRoute(
          path: '/title',
          builder: (_, _) => Scaffold(
            body: Row(
              children: [
                SizedBox(
                  width: 500,
                  child: AmberTvRail(
                    activeRoute: route,
                    contentFocusNode: content,
                  ),
                ),
                Focus(
                  focusNode: content,
                  child: Row(
                    children: [
                      if (buttons)
                        for (final node in [play, save])
                          Focus(
                            focusNode: node,
                            child: const SizedBox(width: 50, height: 50),
                          ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    router.push('/title');
    await tester.pumpAndSettle();
  }

  testWidgets('the arrow gives the remote back to the page', (tester) async {
    await pump(tester);
    save.requestFocus();
    await tester.pumpAndSettle();
    NavigationLayout.focusNavbarNotifier.value!();
    await tester.pumpAndSettle();
    expect(save.hasFocus, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(save.hasFocus, isTrue);
  });

  testWidgets('Back leaves the menu and not the page beside it', (
    tester,
  ) async {
    await pump(tester);
    save.requestFocus();
    await tester.pumpAndSettle();
    expect(InlineBackInterceptor.handleBack(), isFalse);
    NavigationLayout.focusNavbarNotifier.value!();
    await tester.pumpAndSettle();
    expect(InlineBackInterceptor.handleBack(), isTrue);
    await tester.pumpAndSettle();
    expect(save.hasFocus, isTrue);
    expect(find.byType(AmberTvRail), findsOneWidget);
    // The next one is the page's.
    expect(InlineBackInterceptor.handleBack(), isFalse);
  });

  testWidgets('Back in the menu on Home is left to the app', (tester) async {
    await pump(tester, route: Destinations.home);
    NavigationLayout.focusNavbarNotifier.value!();
    await tester.pumpAndSettle();
    expect(InlineBackInterceptor.handleBack(), isFalse);
  });

  testWidgets('Back leaves a page with nothing on it', (tester) async {
    await pump(tester, buttons: false);
    NavigationLayout.focusNavbarNotifier.value!();
    await tester.pumpAndSettle();
    expect(InlineBackInterceptor.handleBack(), isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(AmberTvRail), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });
}
