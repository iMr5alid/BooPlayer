import 'package:server_core/server_core.dart';
import 'package:test/test.dart';

void main() {
  const scope = AppScope.embyPlayer();

  setUp(() => AppScope.current = scope);
  tearDown(() => AppScope.current = const AppScope.everything());

  test('Emby is the only server', () {
    expect(ServerType.values.where(scope.supportsServer), [ServerType.emby]);
  });

  test('libraries of films, shows and music are shown, the rest are not', () {
    for (final type in ['movies', 'tvshows', 'music', 'boxsets', '', null]) {
      expect(scope.showsLibrary(type), isTrue, reason: '$type');
    }
    for (final type in ['livetv', 'books', 'audiobooks', 'games', 'LiveTv']) {
      expect(scope.showsLibrary(type), isFalse, reason: type);
    }
  });

  test('a link to a screen the app leaves out is refused', () {
    for (final path in [
      '/admin',
      '/admin/users/1',
      '/seerr/requests',
      '/live-tv/player',
      '/watch-party',
      '/books/1',
      '/player/book/1',
      '/games/1',
      '/game/1/2',
      '/game-player/1/2',
      '/plex-sign-in',
    ]) {
      expect(scope.showsRoute(path), isFalse, reason: path);
    }
    for (final path in [
      '/home',
      '/item/1',
      '/library/1',
      '/player/video',
      '/genre/games',
      '/emby-connect',
    ]) {
      expect(scope.showsRoute(path), isTrue, reason: path);
    }
  });

  test('the features left out are off for every server', () {
    for (final type in ServerType.values) {
      final features = type.features;
      expect(features.supportsLiveTv, isFalse, reason: '$type');
      expect(features.supportsAdmin, isFalse, reason: '$type');
      expect(features.supportsRetroGames, isFalse, reason: '$type');
      expect(features.supportsJellyseerr, isFalse, reason: '$type');
      expect(features.supportsSyncPlay, isFalse, reason: '$type');
      expect(features.supportsMoonfinPlugin, isFalse, reason: '$type');
      expect(features.supportsFullMoonfinPlugin, isFalse, reason: '$type');
    }
    // Emby keeps no likes of its own, and Moonbase kept them for it.
    expect(ServerType.emby.features.supportsPersonalRatings, isFalse);
    expect(ServerType.emby.features.supportsMusic, isTrue);
    expect(ServerType.emby.features.supportsSkipSegments, isTrue);
  });
}
