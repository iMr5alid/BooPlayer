import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/auth/repositories/user_repository.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/repositories/offline_repository.dart';
import 'package:moonfin/data/services/plugin_sync_service.dart';
import 'package:moonfin/data/viewmodels/item_detail_view_model.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/seerr_preferences.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/detail/item_detail_screen.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:playback_core/playback_core.dart';
import 'package:server_core/server_core.dart' show AppScope;
import 'package:shared_preferences/shared_preferences.dart';

class _ViewModel extends Mock implements ItemDetailViewModel {}

class _Sync extends Mock implements PluginSyncService {}

class _SeerrPrefs extends Mock implements SeerrPreferences {}

class _Users extends Mock implements UserRepository {}

class _Offline extends Mock implements OfflineRepository {}

class _Playback extends Mock implements PlaybackManager {}

class _Queue extends Mock implements QueueService {}

AggregatedItem _movie({required bool played, Duration? position}) =>
    AggregatedItem(
      id: 'movie-1',
      serverId: 'server-1',
      rawData: {
        'Id': 'movie-1',
        'Name': 'Movie',
        'Type': 'Movie',
        'RunTimeTicks': const Duration(minutes: 90).inMicroseconds * 10,
        'UserData': {
          'Played': played,
          'IsFavorite': false,
          'PlaybackPositionTicks':
              (position ?? Duration.zero).inMicroseconds * 10,
        },
      },
    );

/// Play is the rightmost button of an Arabic page, so Left goes on through the
/// row to More, and Right goes back to Play and then to the menu.
void main() {
  setUp(() async {
    // This app's menu is at the side where reading starts; Moonfin's is at the
    // left in every language.
    AppScope.current = const AppScope.embyPlayer();
    await GetIt.instance.reset();
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance.registerSingleton<UserPreferences>(UserPreferences(store));

    final sync = _Sync();
    when(() => sync.seerrAvailable).thenReturn(false);
    GetIt.instance.registerSingleton<PluginSyncService>(sync);

    final seerrPrefs = _SeerrPrefs();
    when(() => seerrPrefs.showRequestStatus).thenReturn(false);
    GetIt.instance.registerSingleton<SeerrPreferences>(seerrPrefs);

    final users = _Users();
    when(() => users.currentUserStream).thenAnswer((_) => const Stream.empty());
    GetIt.instance.registerSingleton<UserRepository>(users);

    final offline = _Offline();
    when(() => offline.getItem(any())).thenAnswer((_) async => null);
    GetIt.instance.registerSingleton<OfflineRepository>(offline);

    final queue = _Queue();
    final playback = _Playback();
    when(() => playback.queueService).thenReturn(queue);
    GetIt.instance.registerSingleton<PlaybackManager>(playback);
  });

  tearDown(() async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic);
    AppScope.current = const AppScope.everything();
    await GetIt.instance.reset();
  });

  Future<({int Function() toMenu, FocusNode play})> pump(
    WidgetTester tester, {
    required String language,
    required int buttonLimit,
  }) async {
    final playNode = FocusNode(debugLabel: 'play');
    addTearDown(playNode.dispose);
    PlatformDetection.setInterfaceLayout(InterfaceLayout.tv);
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await GetIt.instance<UserPreferences>().set(
      UserPreferences.detailButtonsMaxVisible,
      buttonLimit,
    );
    final item = _movie(played: false, position: const Duration(minutes: 20));
    final vm = _ViewModel();
    when(() => vm.item).thenReturn(item);
    when(() => vm.isSeerrOnly).thenReturn(false);
    when(() => vm.actionsSettled).thenReturn(true);
    when(() => vm.supportsPersonalRating).thenReturn(false);
    when(() => vm.searchesYouTubeForTrailer).thenReturn(false);
    when(() => vm.features).thenReturn(const []);
    var left = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: DetailActionButtons(
              viewModel: vm,
              itemId: 'movie-1',
              onSelectedMediaSourceChanged: (_) {},
              modernStyle: true,
              tvPlayFocusNode: playNode,
              onArrowLeftAtStart: () => left++,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    playNode.requestFocus();
    await tester.pump();
    expect(playNode.hasFocus, isTrue);
    return (toMenu: () => left, play: playNode);
  }

  for (final (language, on, back) in const [
    ('ar', LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight),
    ('en', LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowLeft),
  ]) {
    for (final limit in const [3, -1]) {
      testWidgets('the row goes one way to its end in $language, $limit wide', (
        tester,
      ) async {
        final (:toMenu, :play) = await pump(
          tester,
          language: language,
          buttonLimit: limit,
        );
        final more = find.byIcon(Icons.expand_more);
        expect(more, limit == 3 ? findsOneWidget : findsNothing);

        var x = tester.getCenter(find.byIcon(Icons.play_arrow)).dx;
        var steps = 0;
        FocusNode? last;
        while (steps < 20) {
          await tester.sendKeyEvent(on);
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 60));
          }
          final now = FocusManager.instance.primaryFocus;
          if (now == last) break;
          last = now;
          final at = now!.rect.center.dx;
          expect(at, language == 'ar' ? lessThan(x) : greaterThan(x));
          x = at;
          steps++;
        }
        expect(steps, greaterThan(1));
        expect(toMenu(), 0, reason: 'the menu is the other way');
        if (limit == 3) {
          final focused = find.byElementPredicate(
            (e) => identical(e, FocusManager.instance.primaryFocus?.context),
          );
          expect(find.descendant(of: focused, matching: more), findsOneWidget);
        }

        for (var i = 0; i < steps; i++) {
          expect(play.hasFocus, isFalse);
          await tester.sendKeyEvent(back);
          await tester.pump(const Duration(milliseconds: 360));
        }
        expect(play.hasFocus, isTrue);
        expect(toMenu(), 0);
        await tester.sendKeyEvent(back);
        expect(toMenu(), 1);
      });
    }
  }
}
