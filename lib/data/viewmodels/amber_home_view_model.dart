import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:server_core/server_core.dart';

import '../../booplayer/genre_names.dart';
import '../../booplayer/film_series.dart';
import '../../booplayer/home_layout.dart';
import '../../booplayer/personal_marks.dart';
import '../../booplayer/trending_titles.dart';
import '../models/aggregated_item.dart';
import '../services/amber_catalog.dart';
import '../services/user_data_sync.dart';

/// A place that puts out films and shows, under every name a server files it.
class StreamingPlatform {
  final String name;
  final List<String> studios;

  const StreamingPlatform(this.name, this.studios);

  static const all = [
    StreamingPlatform('Netflix', ['Netflix', 'Netflix Animation']),
    StreamingPlatform('HBO Max', ['HBO', 'HBO Max', 'Max', 'HBO Films']),
    StreamingPlatform('Apple TV+', ['Apple TV+', 'Apple TV', 'Apple Studios']),
    StreamingPlatform('Prime Video', [
      'Prime Video',
      'Amazon Prime Video',
      'Amazon Studios',
      'Amazon MGM Studios',
      'Amazon',
    ]),
    StreamingPlatform('Disney+', ['Disney+', 'Walt Disney Pictures']),
    StreamingPlatform('Shahid', ['Shahid', 'Shahid VIP', 'شاهد']),
    StreamingPlatform('Hulu', ['Hulu']),
    StreamingPlatform('Paramount+', ['Paramount+', 'Paramount+ with Showtime']),
    StreamingPlatform('Peacock', ['Peacock']),
    StreamingPlatform('Showtime', ['Showtime']),
    StreamingPlatform('AMC', ['AMC', 'AMC+']),
    StreamingPlatform('FX', ['FX', 'FXX']),
    StreamingPlatform('BBC', ['BBC One', 'BBC Two', 'BBC Three', 'BBC']),
  ];
}

/// A wide card that stands for many titles: a platform, a genre or a series
/// of films.
class HomeTile {
  final String _name;

  /// The series it stands for, which goes by either of its names.
  final FilmSeries? series;

  String get name => series?.name ?? _name;

  /// [name] as it's read in an app whose language is [locale].
  String label(String locale) => isGenre ? genreWords(name, locale) : name;

  /// How many titles are behind it, or null when it isn't worth saying.
  final int? count;

  /// The title whose picture it wears.
  final AggregatedItem? face;
  final StreamingPlatform? platform;
  final bool isGenre;

  /// Everything behind it, when that's known already.
  final List<AggregatedItem>? films;

  const HomeTile({
    String name = '',
    this.series,
    required this.face,
    this.count,
    this.platform,
    this.isGenre = false,
    this.films,
  }) : _name = name;
}

/// One of the rows this app fills by itself.
class HomeShelf {
  final HomeSection section;
  final List<AggregatedItem> items;
  final List<HomeTile> tiles;

  /// The genre or the platform a row that changes every day is on today.
  final HomeTile? today;

  /// What each title was picked for, by its id.
  final Map<String, String> because;

  const HomeShelf(
    this.section, {
    this.items = const [],
    this.tiles = const [],
    this.today,
    this.because = const {},
  });

  bool get isEmpty => items.isEmpty && tiles.isEmpty;

  HomeShelf withItems(List<AggregatedItem> items) => HomeShelf(
    section,
    items: items,
    tiles: tiles,
    today: today,
    because: because,
  );
}

/// A tile for each of [genres], with another face on it every [day].
Future<List<HomeTile>> genreTilesOf(
  AmberCatalog catalog,
  List<String> genres,
  int day,
) async {
  final tiles = <HomeTile>[];
  for (var start = 0; start < genres.length && start < 24; start += 6) {
    final batch = genres.skip(start).take(6).toList();
    final glances = await Future.wait([
      for (final genre in batch)
        catalog.glance(genres: [genre], start: day % 3),
    ]);
    for (final (index, glance) in glances.indexed) {
      final face = glance.face;
      if (face == null) continue;
      tiles.add(HomeTile(name: batch[index], face: face, isGenre: true));
    }
  }
  return tiles;
}

/// Fills Home's own rows. What changes every day changes at midnight and
/// stays put until the next one, however often Home is opened.
class AmberHomeViewModel extends ChangeNotifier {
  AmberHomeViewModel(
    MediaServerClient client, {
    TrendingTitles? trending,
    PersonalMarks? marks,
    HomeLayout? layout,
    DateTime Function()? clock,
  }) : catalog = AmberCatalog(client, trending: trending),
       _marks = marks ?? PersonalMarks.instance,
       _layout = layout ?? HomeLayout.instance,
       _clock = clock ?? DateTime.now {
    userDataSync.addListener(_onUserDataChanged);
    _layout.addListener(_onLayoutChanged);
  }

  final AmberCatalog catalog;
  final PersonalMarks _marks;
  final HomeLayout _layout;
  final DateTime Function() _clock;

  static const _size = 15;
  static const _heroSize = 6;

  /// A row with fewer than this says nothing.
  static const _fewest = 3;

  final Map<HomeSection, HomeShelf> _shelves = {};
  final Set<HomeSection> _loading = {};
  final Set<HomeSection> _done = {};
  int _generation = 0;
  int? _loadedOn;
  DateTime? _newestAt;
  bool _disposed = false;

  HomeShelf? shelf(HomeSection section) => _shelves[section];

  List<AggregatedItem>? _hero;

  /// The titles at the top of Home: what people everywhere are watching now,
  /// films and shows in turn, out of what this server has. Empty when it has
  /// none of it, and null until that's known.
  List<AggregatedItem>? get hero => _hero;

  /// Whether [section] may still turn up, so its place can be held.
  bool isPending(HomeSection section) =>
      _fills.contains(section) && !_done.contains(section);

  /// The rows this fills. The rest come from the server's own.
  static const _fills = {
    HomeSection.forYou,
    HomeSection.newMovies,
    HomeSection.topMovies,
    HomeSection.genre,
    HomeSection.newSeries,
    HomeSection.topSeries,
    HomeSection.platforms,
    HomeSection.myList,
    HomeSection.platform,
    HomeSection.collections,
    HomeSection.genres,
  };

  int get _day => dayOf(_clock());

  List<T> _shuffledToday<T>(List<T> list, int salt) =>
      shuffledOn(_day, list, salt);

  /// Fills every row again. What's on the screen stays until its new row is
  /// in.
  Future<void> load({bool refresh = false}) async {
    final generation = ++_generation;
    _loadedOn = _day;
    _newestAt = _clock();
    _loading.clear();
    _platforms = null;
    _genres = null;
    _popular.clear();
    await Future.wait([
      _loadHero(generation, refresh),
      _loadMissing(generation, refresh: refresh, all: true),
    ]);
  }

  // The top of the page and the two numbered rows are after the same lists.
  final Map<TrendingList, Future<List<AggregatedItem>>> _popular = {};

  Future<List<AggregatedItem>> _popularHere(TrendingList list, bool refresh) =>
      _popular[list] ??= catalog.trending(
        list,
        refresh: refresh,
        enough: _size,
      );

  Future<void> _loadHero(int generation, bool refresh) async {
    List<AggregatedItem>? found;
    try {
      final (movies, series) = await (
        _popularHere(TrendingList.movies, refresh),
        _popularHere(TrendingList.series, refresh),
      ).wait;
      found = [
        for (final item in takingTurns([movies, series]))
          if (item.backdropImageTags.isNotEmpty) item,
      ].take(_heroSize).toList();
    } catch (error) {
      debugPrint('[Home] What is trending did not load: $error');
    }
    if (_disposed || generation != _generation) return;
    // What's up there stays when this didn't get through.
    _hero = found ?? _hero ?? const [];
    _notify();
  }

  /// For coming back to an app that was left open. Overnight everything
  /// changes, and after half an hour something may have been added.
  void refreshIfStale() {
    if (_loadedOn == null) return;
    if (_loadedOn != _day) return unawaited(load());
    if (_clock().difference(_newestAt!) < const Duration(minutes: 30)) return;
    _newestAt = _clock();
    _done.removeAll(const {HomeSection.newMovies, HomeSection.newSeries});
    unawaited(_loadMissing(_generation));
  }

  void _onLayoutChanged() {
    _notify();
    if (_loadedOn != null) unawaited(_loadMissing(_generation));
  }

  Future<void> _loadMissing(
    int generation, {
    bool refresh = false,
    bool all = false,
  }) async {
    final wanted = [
      for (final section in _layout.visible)
        if (_fills.contains(section) &&
            !_loading.contains(section) &&
            (all || !_done.contains(section)))
          section,
    ];
    _loading.addAll(wanted);
    // A few at a time in the order they're shown, so the top fills first and
    // a small server isn't asked everything at once.
    final queue = wanted.iterator;
    Future<void> work() async {
      while (generation == _generation && !_disposed && queue.moveNext()) {
        final section = queue.current;
        HomeShelf? built;
        var reached = true;
        try {
          built = await _build(section, refresh: refresh);
        } catch (error) {
          debugPrint('[Home] ${section.name} did not load: $error');
          reached = false;
        }
        if (_disposed || generation != _generation) return;
        _loading.remove(section);
        _done.add(section);
        if (built != null && !built.isEmpty) {
          _shelves[section] = built;
        } else if (reached) {
          _shelves.remove(section);
        }
        _notify();
      }
    }

    await Future.wait([for (var i = 0; i < 3; i++) work()]);
  }

  Future<HomeShelf?> _build(HomeSection section, {required bool refresh}) =>
      switch (section) {
        HomeSection.forYou => _forYou(),
        HomeSection.newMovies => _newest(section, movies: true),
        HomeSection.newSeries => _newest(section, movies: false),
        HomeSection.myList => _myList(),
        HomeSection.topMovies => _top(section, TrendingList.movies, refresh),
        HomeSection.topSeries => _top(section, TrendingList.series, refresh),
        HomeSection.genre => _todaysGenre(),
        HomeSection.platform => _todaysPlatform(),
        HomeSection.platforms => _platformTiles(),
        HomeSection.collections => _seriesTiles(),
        HomeSection.genres => _genreTiles(),
        _ => Future.value(),
      };

  Future<HomeShelf?> _top(
    HomeSection section,
    TrendingList list,
    bool refresh,
  ) async {
    final items = await _popularHere(list, refresh);
    return items.length < _fewest
        ? null
        : HomeShelf(section, items: items.take(_size).toList());
  }

  Future<HomeShelf?> _newest(
    HomeSection section, {
    required bool movies,
  }) async {
    final items = await catalog.newest(movies: movies, now: _clock())(0);
    return items.length < _fewest
        ? null
        : HomeShelf(section, items: items.take(20).toList());
  }

  /// What [section] goes on with past the titles in its row, a page at a
  /// time. Null for a row that has them all.
  Future<List<AggregatedItem>> Function(int start)? readerOfAll(
    HomeSection section,
  ) => switch (section) {
    HomeSection.newMovies => catalog.newest(movies: true),
    HomeSection.newSeries => catalog.newest(movies: false),
    HomeSection.myList => (start) => _saved(start, 60),
    _ => null,
  };

  Future<List<AggregatedItem>> _saved(int start, int limit) => catalog.ask(
    filters: const ['IsFavorite'],
    sortBy: 'DateCreated,SortName',
    start: start,
    limit: limit,
  );

  Future<HomeShelf?> _myList() async =>
      HomeShelf(HomeSection.myList, items: await _saved(0, 20));

  int _savedRevision = userDataSync.favoritesRevision;
  Timer? _savedSoon;

  /// Reads the viewer's list again once the server knows of the change.
  void _followSaved() {
    final revision = userDataSync.favoritesRevision;
    if (revision == _savedRevision) return;
    _savedRevision = revision;
    if (!_done.contains(HomeSection.myList)) return;
    _savedSoon?.cancel();
    _savedSoon = Timer(const Duration(seconds: 2), () {
      _done.remove(HomeSection.myList);
      unawaited(_loadMissing(_generation));
    });
  }

  /// Titles close to what was watched, liked and saved, a few of each. With
  /// nothing to go by yet, what people are watching that wasn't seen here, and
  /// then the newest.
  Future<HomeShelf?> _forYou() async {
    final seeds = _shuffledToday(await _seeds(), 1).take(5).toList();
    final skip = {for (final seed in seeds) seed.id};
    final because = <String, String>{};
    final found = await Future.wait([
      for (final seed in seeds)
        () async {
          try {
            return [
              for (final item in await catalog.similarTo(seed.id, limit: 16))
                if (_suits(item) && !skip.contains(item.id)) (seed, item),
            ];
          } catch (_) {
            // One that's gone from the server leaves the others.
            return <(({String id, String name}), AggregatedItem)>[];
          }
        }(),
    ]);
    final items = <AggregatedItem>[];
    for (final (seed, item) in takingTurns(found)) {
      if (because.containsKey(item.id)) continue;
      because[item.id] = seed.name;
      items.add(item);
      if (items.length == _size) break;
    }
    if (items.length < 6) {
      final taken = {for (final item in items) item.id};
      void fill(Iterable<AggregatedItem> more) => items.addAll(
        [
          for (final item in more)
            if (_suits(item) && taken.add(item.id)) item,
        ].take(_size - items.length),
      );
      fill(
        _shuffledToday(
          takingTurns(
            await Future.wait([
              _popularHere(TrendingList.movies, false),
              _popularHere(TrendingList.series, false),
            ]),
          ),
          2,
        ),
      );
      if (items.length < _size) {
        fill(
          await catalog.ask(
            sortBy: 'DateCreated,SortName',
            filters: const ['IsUnplayed'],
            limit: 40,
          ),
        );
      }
    }
    return items.length < _fewest
        ? null
        : HomeShelf(HomeSection.forYou, items: items, because: because);
  }

  static bool _suits(AggregatedItem item) =>
      AmberCatalog.titles.contains(item.type) &&
      !item.isPlayed &&
      item.backdropImageTags.isNotEmpty;

  Future<List<({String id, String name})>> _seeds() async {
    final seeds = <String, String>{
      for (final item in _marks.loved.take(12))
        if (AmberCatalog.titles.contains(item.type)) item.id: item.name,
    };
    final watched = await catalog.ask(
      types: const ['Movie', 'Episode'],
      sortBy: 'DatePlayed',
      filters: const ['IsPlayed'],
      limit: 40,
    );
    for (final item in watched) {
      final show = item.type == 'Episode';
      final id = show ? item.seriesId : item.id;
      final name = show ? item.seriesName : item.name;
      if (id != null && name != null) seeds.putIfAbsent(id, () => name);
      if (seeds.length >= 20) break;
    }
    return [for (final MapEntry(:key, :value) in seeds.entries) (id: key, name: value)];
  }

  // Both of a kind's rows ask for these, and one answer does for the two.
  Future<List<HomeTile>>? _platforms;
  Future<List<String>>? _genres;

  Future<List<HomeTile>> _platformsHere() => _platforms ??= () async {
    final tiles = await Future.wait([
      for (final (index, platform) in StreamingPlatform.all.indexed)
        () async {
          final glance = await catalog.glance(studios: platform.studios);
          if (glance.count < _fewest || glance.face == null) return null;
          // Another face every day, from the best it has.
          final turn = (_day + index) % math.min<int>(glance.count, 12);
          final AggregatedItem? today = turn == 0
              ? glance.face
              : (await catalog.glance(
                      studios: platform.studios,
                      start: turn,
                    )).face ??
                    glance.face;
          return HomeTile(
            name: platform.name,
            count: glance.count,
            face: today,
            platform: platform,
          );
        }(),
    ]);
    return tiles.nonNulls.toList();
  }();

  Future<List<String>> _genresHere() => _genres ??= catalog.genreNames();

  Future<HomeShelf?> _platformTiles() async {
    final tiles = await _platformsHere();
    return tiles.isEmpty
        ? null
        : HomeShelf(HomeSection.platforms, tiles: tiles);
  }

  Future<HomeShelf?> _todaysPlatform() async {
    final tiles = await _platformsHere();
    if (tiles.isEmpty) return null;
    final today = tiles[_day % tiles.length];
    return _todays(HomeSection.platform, today, 3);
  }

  Future<HomeShelf?> _todaysGenre() async {
    final genres = await _genresHere();
    if (genres.isEmpty) return null;
    // Some genres hold a title or two, so the next one gets its turn.
    for (var i = 0; i < math.min(4, genres.length); i++) {
      final name = genres[(_day + i) % genres.length];
      final shelf = await _todays(
        HomeSection.genre,
        HomeTile(name: name, face: null, isGenre: true),
        4,
      );
      if (shelf != null) return shelf;
    }
    return null;
  }

  Future<HomeShelf?> _todays(HomeSection section, HomeTile tile, int salt) async {
    final best = await readerOf(tile)(0);
    final items = _shuffledToday([
      for (final item in best)
        if (item.backdropImageTags.isNotEmpty) item,
    ], salt).take(_size).toList();
    return items.length < _fewest
        ? null
        : HomeShelf(section, items: items, today: tile);
  }

  /// The film series this server has more than three films of.
  Future<HomeShelf?> _seriesTiles() async {
    final here = await catalog.filmsByImdb({
      for (final series in FilmSeries.known) ...series.films,
    });
    final tiles = <HomeTile>[];
    for (final series in FilmSeries.known) {
      final films = [for (final id in series.films) ?here[id]];
      if (films.length < FilmSeries.fewest) continue;
      // The newest one with a picture stands for them all.
      final face = films.reversed
          .where((film) => film.backdropImageTags.isNotEmpty)
          .firstOrNull;
      tiles.add(
        HomeTile(
          series: series,
          count: films.length,
          face: face ?? films.last,
          films: films,
        ),
      );
    }
    return tiles.isEmpty
        ? null
        : HomeShelf(HomeSection.collections, tiles: tiles);
  }

  Future<HomeShelf?> _genreTiles() async {
    final tiles = await genreTilesOf(catalog, await _genresHere(), _day);
    return tiles.isEmpty ? null : HomeShelf(HomeSection.genres, tiles: tiles);
  }

  /// Reads what's behind [tile], a page at a time.
  Future<List<AggregatedItem>> Function(int start) readerOf(HomeTile tile) {
    if (tile.films case final films?) {
      return (start) async => start == 0 ? films : const [];
    }
    return catalog.reader(
      genre: tile.isGenre ? tile.name : null,
      studios: tile.platform?.studios,
    );
  }

  void _onUserDataChanged() {
    _followSaved();
    var changed = false;
    if (_hero case final hero?) {
      final patched = userDataSync.applyAll(hero);
      changed = !identical(patched, hero);
      _hero = patched;
    }
    for (final MapEntry(:key, value: shelf) in _shelves.entries.toList()) {
      final patched = userDataSync.applyAll(shelf.items);
      if (identical(patched, shelf.items)) continue;
      _shelves[key] = shelf.withItems(patched);
      changed = true;
    }
    if (changed) _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _savedSoon?.cancel();
    userDataSync.removeListener(_onUserDataChanged);
    _layout.removeListener(_onLayoutChanged);
    super.dispose();
  }
}
