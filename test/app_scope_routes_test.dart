import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/ui/navigation/destinations.dart';
import 'package:server_core/server_core.dart';

/// The router asks [AppScope.showsRoute] with real paths, so this keeps the two
/// in step when a destination is renamed.
void main() {
  const scope = AppScope.embyPlayer();

  test('screens of the features left out are refused', () {
    for (final path in [
      Destinations.admin,
      Destinations.adminUsers,
      Destinations.seerrDiscover,
      Destinations.seerrRequests,
      Destinations.seerrBrowse,
      Destinations.liveTv,
      Destinations.liveTvGuide,
      Destinations.liveTvPlayer,
      Destinations.watchParty,
      Destinations.bookBrowse,
      Destinations.bookReader,
      Destinations.gameLibrary,
      Destinations.gameSystem,
      Destinations.gameDetail,
      Destinations.gamePlayer,
      Destinations.rommAccount,
      Destinations.kidsGames,
      Destinations.plexSignIn,
    ]) {
      expect(scope.showsRoute(path), isFalse, reason: path);
    }
  });

  test('the player, the library and Emby Connect stay', () {
    for (final path in [
      Destinations.startup,
      Destinations.embyConnect,
      Destinations.serverSelect,
      Destinations.login,
      Destinations.home,
      Destinations.search,
      Destinations.libraryBrowse,
      Destinations.itemDetail,
      Destinations.videoPlayer,
      Destinations.audioPlayer,
      Destinations.allFavorites,
      Destinations.settings,
    ]) {
      expect(scope.showsRoute(path), isTrue, reason: path);
    }
  });
}
