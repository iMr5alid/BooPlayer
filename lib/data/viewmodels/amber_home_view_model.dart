import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:server_core/server_core.dart';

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

/// A wide card that stands for many titles: a platform, a genre or a
/// collection.
class HomeTile {
  final String name;

  /// How many titles are behind it, or null when it isn't worth saying.
  final int? count;

  /// The title whose picture it wears.
  final AggregatedItem? face;
  final StreamingPlatform? platform;
  final bool isGenre;

  const HomeTile({
    required this.name,
    required this.face,
    this.count,
    this.platform,
    this.isGenre = false,
  });

  /// The collection it opens, when it's one.
  AggregatedItem? get collection => platform == null && !isGenre ? face : null;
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

  /// A row with fewer than this says nothing.
  static const _fewest = 3;

  final Map<HomeSection, HomeShelf> _shelves = {};
  final Set<HomeSection> _loading = {};
  final Set<HomeSection> _done = {};
  int _generation = 0;
  int? _loadedOn;
  bool _disposed = false;

  HomeShelf? shelf(HomeSection section) => _shelves[section];

  /// Whether [section] may still turn up, so its place can be held.
  bool isPending(HomeSection section) =>
      _fills.contains(section) && !_done.contains(section);

  /// The rows this fills. The rest come from the server's own.
  static const _fills = {
    HomeSection.forYou,
    HomeSection.topMovies,
    HomeSection.genre,
    HomeSection.topSeries,
    HomeSection.platforms,
    HomeSection.platform,
    HomeSection.collections,
    HomeSection.genres,
  };

  int get _day {
    final now = _clock();
    return DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
  }

  /// The same order all day, and another one tomorrow.
  List<T> _shuffledToday<T>(List<T> list, int salt) =>
      [...list]..shuffle(math.Random(_day * 31 + salt));

  /// Fills every row again. What's on the screen stays until its new row is
  /// in.
  Future<void> load({bool refresh = false}) async {
    final generation = ++_generation;
    _loadedOn = _day;
    _loading.clear();
    _platforms = null;
    _genres = null;
    await _loadMissing(generation, refresh: refresh, all: true);
  }

  /// For coming back to an app that was left open overnight.
  void refreshIfNewDay() {
    if (_loadedOn != null && _loadedOn != _day) unawaited(load());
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
        HomeSection.topMovies => _top(section, TrendingList.movies, refresh),
        HomeSection.topSeries => _top(section, TrendingList.series, refresh),
        HomeSection.genre => _todaysGenre(),
        HomeSection.platform => _todaysPlatform(),
        HomeSection.platforms => _platformTiles(),
        HomeSection.collections => _collectionTiles(),
        HomeSection.genres => _genreTiles(),
        _ => Future.value(),
      };

  Future<HomeShelf?> _top(
    HomeSection section,
    TrendingList list,
    bool refresh,
  ) async {
    final items = await catalog.trending(list, refresh: refresh, enough: _size);
    return items.length < _fewest
        ? null
        : HomeShelf(section, items: items.take(_size).toList());
  }

  /// Titles close to what was watched, liked and saved, a few of each. With
  /// nothing to go by yet, the best the server has.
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
      final best = await catalog.ask(
        sortBy: 'CommunityRating,SortName',
        filters: const ['IsUnplayed'],
        limit: 80,
      );
      final taken = {for (final item in items) item.id};
      items.addAll(
        _shuffledToday([
          for (final item in best)
            if (_suits(item) && !taken.contains(item.id)) item,
        ], 2).take(_size - items.length),
      );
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
    final best = await titlesOf(tile, limit: 60);
    final items = _shuffledToday([
      for (final item in best)
        if (item.backdropImageTags.isNotEmpty) item,
    ], salt).take(_size).toList();
    return items.length < _fewest
        ? null
        : HomeShelf(section, items: items, today: tile);
  }

  Future<HomeShelf?> _collectionTiles() async {
    final sets = await collections(limit: 20);
    return sets.isEmpty
        ? null
        : HomeShelf(HomeSection.collections, tiles: sets);
  }

  Future<List<HomeTile>> collections({int start = 0, int limit = 60}) async => [
    for (final set in await catalog.ask(
      types: const ['BoxSet'],
      sortBy: 'SortName',
      sortOrder: 'Ascending',
      start: start,
      limit: limit,
      extraFields: 'ChildCount',
    ))
      HomeTile(
        name: set.name,
        count: (set.rawData['ChildCount'] as num?)?.toInt(),
        face: set,
      ),
  ];

  Future<HomeShelf?> _genreTiles() async {
    final genres = await _genresHere();
    final tiles = <HomeTile>[];
    for (var start = 0; start < genres.length && start < 24; start += 6) {
      final batch = genres.skip(start).take(6).toList();
      final glances = await Future.wait([
        for (final genre in batch)
          catalog.glance(genres: [genre], start: _day % 3),
      ]);
      for (final (index, glance) in glances.indexed) {
        final face = glance.face;
        if (face == null) continue;
        tiles.add(HomeTile(name: batch[index], face: face, isGenre: true));
      }
    }
    return tiles.isEmpty ? null : HomeShelf(HomeSection.genres, tiles: tiles);
  }

  /// What's behind [tile], best first.
  Future<List<AggregatedItem>> titlesOf(
    HomeTile tile, {
    int start = 0,
    int limit = 60,
  }) => catalog.ask(
    sortBy: 'CommunityRating,SortName',
    genres: tile.isGenre ? [tile.name] : null,
    studios: tile.platform?.studios,
    start: start,
    limit: limit,
  );

  void _onUserDataChanged() {
    var changed = false;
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
    userDataSync.removeListener(_onUserDataChanged);
    _layout.removeListener(_onLayoutChanged);
    super.dispose();
  }
}
