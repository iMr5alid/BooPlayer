import '../models/server_type.dart';

/// What this app covers, on top of what each server can do.
///
/// The code it is built from is a client for several servers with a lot
/// besides films and shows. This app is a player for Emby, so the rest is
/// switched off here, in one place, rather than cut out everywhere it is used.
/// `FeatureDetector`, the router and the library list all ask this first.
class AppScope {
  /// The servers that can be added and signed in to.
  final Set<ServerType> serverTypes;

  /// Channels, the guide and recordings.
  final bool liveTv;

  /// Moonbase's and RomM's retro games.
  final bool retroGames;

  /// Ebooks, comics and audiobooks.
  final bool books;

  /// The server's admin panel.
  final bool admin;

  /// Asking for titles the server doesn't have (Seerr).
  final bool requests;

  /// Watching together, over Moonbase or SyncPlay.
  final bool watchParties;

  /// Moonbase, the plugin that keeps settings in step between devices and
  /// passes on what other services know. Nothing is asked of it when off.
  final bool moonbase;

  /// Whether the app opens in its own look and screens, rather than the ones
  /// the code it is built from came with.
  final bool ownInterface;

  const AppScope({
    required this.serverTypes,
    required this.liveTv,
    required this.retroGames,
    required this.books,
    required this.admin,
    required this.requests,
    required this.watchParties,
    required this.moonbase,
    required this.ownInterface,
  });

  /// This app: films, shows and music from Emby.
  const AppScope.embyPlayer()
    : this(
        serverTypes: const {ServerType.emby},
        liveTv: false,
        retroGames: false,
        books: false,
        admin: false,
        requests: false,
        watchParties: false,
        moonbase: false,
        ownInterface: true,
      );

  /// Everything the code can do, which is what the tests that came with it
  /// expect.
  const AppScope.everything()
    : this(
        serverTypes: const {
          ServerType.jellyfin,
          ServerType.emby,
          ServerType.plex,
          ServerType.silo,
        },
        liveTv: true,
        retroGames: true,
        books: true,
        admin: true,
        requests: true,
        watchParties: true,
        moonbase: true,
        ownInterface: false,
      );

  /// The scope in force. Only tests change it.
  static AppScope current = const AppScope.embyPlayer();

  bool supportsServer(ServerType type) => serverTypes.contains(type);

  /// Whether a library of [collectionType], as the server names it, is shown.
  bool showsLibrary(String? collectionType) =>
      switch (collectionType?.toLowerCase()) {
        'livetv' => liveTv,
        'games' => retroGames,
        'books' || 'audiobooks' => books,
        _ => true,
      };

  /// Whether the screen at [path] belongs to the app. The router sends the
  /// rest home, for a deep link or a notification that names one.
  bool showsRoute(String path) {
    bool under(String root) => path == root || path.startsWith('$root/');
    if (under('/admin')) return admin;
    if (under('/seerr')) return requests;
    if (under('/live-tv')) return liveTv;
    if (under('/watch-party')) return watchParties;
    if (under('/books') || under('/player/book')) return books;
    if (under('/games') ||
        under('/game') ||
        under('/game-player') ||
        under('/romm-account') ||
        under('/kids/games')) {
      return retroGames;
    }
    if (under('/plex-sign-in')) return supportsServer(ServerType.plex);
    return true;
  }
}
