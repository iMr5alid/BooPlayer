import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:server_core/server_core.dart';

import '../../booplayer/award_winners.dart';
import '../../booplayer/tmdb.dart';
import '../../booplayer/trending_titles.dart';
import '../models/aggregated_item.dart';
import '../services/amber_catalog.dart';
import '../services/user_data_sync.dart';
import 'amber_home_view_model.dart';

/// What stands on the Explore screen, in the order it's shown.
enum ExploreShelfKind {
  /// A few of what people are watching that wasn't seen here, in large cards.
  popular,

  /// Numbered.
  topMovies,
  genres,

  /// A genre of the day: one title to read about, and four beside it.
  firstGenre,
  topSeries,

  /// The way to the winners of the big awards.
  awards,
  bestMovies,
  secondGenre,
  bestSeries,

  /// Close to the title in [ExploreShelf.subject].
  becauseYouWatched,
  newHere,
}

class ExploreShelf {
  final ExploreShelfKind kind;
  final List<AggregatedItem> items;
  final List<HomeTile> tiles;

  /// The title the row is built around, when it's built around one.
  final AggregatedItem? subject;

  /// The genre it's all of.
  final HomeTile? genre;

  /// The films that won an award and the shows, without the ones this server
  /// has too few of.
  final AwardedTitles? movies;
  final AwardedTitles? series;

  const ExploreShelf(
    this.kind,
    this.items, {
    this.tiles = const [],
    this.subject,
    this.genre,
    this.movies,
    this.series,
  });

  bool get isGenre =>
      kind == ExploreShelfKind.firstGenre ||
      kind == ExploreShelfKind.secondGenre;

  bool get isNumbered =>
      kind == ExploreShelfKind.topMovies || kind == ExploreShelfKind.topSeries;

  ExploreShelf withItems(List<AggregatedItem> items) => ExploreShelf(
    kind,
    items,
    tiles: tiles,
    subject: subject,
    genre: genre,
    movies: movies,
    series: series,
  );
}

/// What the Explore screen shows: ready rows of what people are watching now,
/// kept to titles on the active server, and a search over all of it. Nothing
/// has to be picked first.
class AmberExploreViewModel extends ChangeNotifier {
  AmberExploreViewModel(
    this._client, {
    TrendingTitles? trending,
    AwardWinners? winners,
    DateTime Function()? clock,
    this.searchDelay = const Duration(milliseconds: 350),
  }) : _catalog = AmberCatalog(_client, trending: trending, winners: winners),
       _clock = clock ?? DateTime.now {
    userDataSync.addListener(_onUserDataChanged);
  }

  final MediaServerClient _client;
  final AmberCatalog _catalog;
  final DateTime Function() _clock;

  /// How long typing has to pause before the server is asked.
  final Duration searchDelay;

  @visibleForTesting
  static const pageSize = 60;

  static const _shelfSize = 20;
  static const _popularSize = 8;
  static const _numbered = 10;

  /// How many titles a genre of the day has.
  static const genreSize = 5;

  /// What a title has to be rated to stand in a best row.
  static const _good = 8.0;

  /// A row with fewer than this says nothing.
  static const _fewest = 3;

  final Map<ExploreShelfKind, ExploreShelf> _shelves = {};

  /// The ones that were answered once, with something in them or not.
  final Set<ExploreShelfKind> _answered = {};

  /// The rows with something in them, down to the first that's still on its
  /// way. One coming in over what the viewer is looking at would push it off.
  List<ExploreShelf> get shelves => [
    for (final kind in ExploreShelfKind.values.takeWhile(_answered.contains))
      ?_shelves[kind],
  ];

  bool _loading = false;
  bool get isLoading => _loading;

  bool _failed = false;

  /// The last load didn't get through, with nothing to show for it.
  bool get failed => _failed;

  String _query = '';
  String get query => _query;

  List<AggregatedItem> _results = const [];

  /// What the search found.
  List<AggregatedItem> get results => _results;

  bool _searching = false;
  bool get isSearching => _searching;

  // How far into the server's list has been read, which blocked titles
  // dropping out would put ahead of [results].
  int _read = 0;
  bool _more = false;
  bool get hasMore => _more;

  /// Bumped by every load and every search, so an old answer can't land on a
  /// new question.
  int _load = 0;
  int _search = 0;
  Timer? _typing;
  bool _disposed = false;

  ImageApi get imageApi => _client.imageApi;

  /// All there is to say about [item], for a card that opens.
  Future<WholeTitle> whole(AggregatedItem item) => _catalog.whole(item);

  Future<void> load({bool refresh = false}) async {
    final load = ++_load;
    _loading = true;
    _failed = false;
    _notify();
    var reached = false;

    Future<void> shelf(
      Iterable<ExploreShelfKind> kinds,
      Future<List<ExploreShelf>> Function() build,
    ) async {
      List<ExploreShelf> built;
      try {
        built = await build();
        reached = true;
      } catch (error) {
        debugPrint('[Explore] ${kinds.first.name} did not load: $error');
        if (_disposed || load != _load) return;
        // What's on the screen is better than a gap.
        _answered.addAll(kinds);
        _notify();
        return;
      }
      if (_disposed || load != _load) return;
      _answered.addAll(kinds);
      for (final kind in kinds) {
        _shelves.remove(kind);
      }
      for (final shelf in built) {
        final enough =
            shelf.items.length >= _fewest ||
            shelf.tiles.isNotEmpty ||
            shelf.movies != null ||
            shelf.series != null;
        if (enough) _shelves[shelf.kind] = shelf;
      }
      _notify();
    }

    final genres = _catalog.genreNames();
    await Future.wait([
      shelf(const [
        ExploreShelfKind.popular,
        ExploreShelfKind.topMovies,
        ExploreShelfKind.topSeries,
      ], () async {
        final (movies, series) = await (
          _catalog.trending(TrendingList.movies, refresh: refresh),
          _catalog.trending(TrendingList.series, refresh: refresh),
        ).wait;
        return _popular(movies, series);
      }),
      shelf(const [ExploreShelfKind.genres], () async {
        final tiles = await genreTilesOf(_catalog, await genres, _day);
        return [ExploreShelf(ExploreShelfKind.genres, const [], tiles: tiles)];
      }),
      shelf(const [
        ExploreShelfKind.firstGenre,
        ExploreShelfKind.secondGenre,
      ], () async => _genresOfTheDay(await genres)),
      shelf(const [ExploreShelfKind.awards], _awards),
      for (final (kind, list) in const [
        (ExploreShelfKind.bestMovies, TrendingList.bestMovies),
        (ExploreShelfKind.bestSeries, TrendingList.bestSeries),
      ])
        shelf([kind], () async {
          final best = await _catalog.best(list, refresh: refresh, least: _good);
          return [
            ExploreShelf(kind, [
              for (final one in best.take(_shelfSize * 2)) one.item,
            ]),
          ];
        }),
      shelf(const [
        ExploreShelfKind.becauseYouWatched,
      ], _becauseYouWatched),
      shelf(const [ExploreShelfKind.newHere], _newHere),
    ]);
    if (_disposed || load != _load) return;
    _loading = false;
    _failed = !reached && _shelves.isEmpty;
    _notify();
  }

  Future<void> refresh() => load(refresh: true);

  int get _day => dayOf(_clock());

  List<ExploreShelf> _popular(
    List<AggregatedItem> movies,
    List<AggregatedItem> series,
  ) {
    List<AggregatedItem> unseen(List<AggregatedItem> list, int salt) =>
        shuffledOn(_day, [
          for (final item in list)
            if (item.backdropImageTags.isNotEmpty && !item.isPlayed) item,
        ], salt);
    return [
      ExploreShelf(
        ExploreShelfKind.popular,
        takingTurns([
          unseen(movies, 3),
          unseen(series, 4),
        ]).take(_popularSize).toList(),
      ),
      ExploreShelf(
        ExploreShelfKind.topMovies,
        movies.take(_numbered).toList(),
      ),
      ExploreShelf(
        ExploreShelfKind.topSeries,
        series.take(_numbered).toList(),
      ),
    ];
  }

  /// Two genres, other ones every day, each with the titles that stand for it:
  /// what people are watching of it, and then the best rated.
  Future<List<ExploreShelf>> _genresOfTheDay(List<String> genres) async {
    final found = <ExploreShelf>[];
    final taken = <String>{};
    for (final genre in shuffledOn(_day, genres, 7).take(8)) {
      final (movies, series, more) = await (
        _catalog.trending(TrendingList.movies, genre: genre),
        _catalog.trending(TrendingList.series, genre: genre),
        _catalog.ask(
          sortBy: 'CommunityRating,SortName',
          genres: [genre],
          limit: 24,
        ),
      ).wait;
      final seen = <String>{};
      final items = [
        for (final item in [
          ...takingTurns([movies, series]),
          ...more,
        ])
          if (item.backdropImageTags.isNotEmpty &&
              !taken.contains(item.id) &&
              seen.add(item.id))
            item,
      ].take(genreSize).toList();
      if (items.length < genreSize) continue;
      taken.addAll([for (final item in items) item.id]);
      found.add(
        ExploreShelf(
          found.isEmpty
              ? ExploreShelfKind.firstGenre
              : ExploreShelfKind.secondGenre,
          items,
          genre: HomeTile(name: genre, face: null, isGenre: true),
        ),
      );
      if (found.length == 2) break;
    }
    return found;
  }

  Future<List<ExploreShelf>> _awards() async {
    final (movies, series) = await (
      _catalog.awarded(movies: true),
      _catalog.awarded(movies: false),
    ).wait;
    AwardedTitles? enough(AwardedTitles titles) =>
        titles.items.length < _fewest ? null : titles;
    return [
      ExploreShelf(
        ExploreShelfKind.awards,
        const [],
        movies: enough(movies),
        series: enough(series),
      ),
    ];
  }

  /// Reads what's behind a genre, a page at a time.
  Future<List<AggregatedItem>> Function(int start) readerOf(HomeTile genre) =>
      _catalog.reader(genre: genre.name);

  Future<List<ExploreShelf>> _becauseYouWatched() async {
    final watched = await _catalog.ask(
      sortBy: 'DatePlayed',
      filters: const ['IsPlayed'],
      limit: 1,
    );
    final subject = watched.firstOrNull;
    if (subject == null) return const [];
    final similar = await _catalog.similarTo(
      subject.id,
      limit: _shelfSize * 2,
    );
    return [
      ExploreShelf(
        ExploreShelfKind.becauseYouWatched,
        [
          for (final item in similar)
            if (!item.isPlayed && item.id != subject.id) item,
        ].take(_shelfSize).toList(),
        subject: subject,
      ),
    ];
  }

  Future<List<ExploreShelf>> _newHere() async => [
    ExploreShelf(
      ExploreShelfKind.newHere,
      await _catalog.ask(
        sortBy: 'DateCreated,SortName',
        limit: _shelfSize,
      ),
    ),
  ];

  void setQuery(String text, {bool now = false}) {
    final query = text.trim();
    _typing?.cancel();
    if (query == _query) return;
    if (now || query.isEmpty) {
      _startSearch(query);
      return;
    }
    _typing = Timer(searchDelay, () => _startSearch(query));
  }

  void _startSearch(String query) {
    final search = ++_search;
    _query = query;
    _results = const [];
    _read = 0;
    _more = false;
    _searching = query.isNotEmpty;
    _notify();
    if (query.isNotEmpty) unawaited(_loadResults(search));
  }

  Future<void> loadMore() async {
    if (_searching || !_more) return;
    _searching = true;
    _notify();
    await _loadResults(_search);
  }

  /// What Arabic words find by TMDB's names, out of what this server has.
  Future<List<AggregatedItem>> _byArabicName(String words) async {
    try {
      final (:movies, :series) = await Tmdb.instance.numbersFor(words);
      final (films, shows) = await (
        _catalog.byTmdb('Movie', movies),
        _catalog.byTmdb('Series', series),
      ).wait;
      return [...films, ...shows];
    } catch (error) {
      debugPrint('[Explore] Arabic names did not get through: $error');
      return const [];
    }
  }

  Future<void> _loadResults(int search) async {
    final named = _read == 0 ? _byArabicName(_query) : null;
    try {
      final response = await _client.itemsApi.getItems(
        includeItemTypes: const ['Movie', 'Series'],
        recursive: true,
        searchTerm: _query,
        fields: AmberCatalog.fields,
        startIndex: _read,
        limit: pageSize,
      );
      final byName = await named ?? const <AggregatedItem>[];
      if (_disposed || search != _search) return;
      final raw = response['Items'] as List? ?? const [];
      _read += raw.length;
      final total = response['TotalRecordCount'] as int?;
      _more =
          raw.isNotEmpty &&
          (total != null && total > 0
              ? _read < total
              : raw.length >= pageSize);
      final seen = {for (final item in _results) item.id};
      _results = [
        ..._results,
        for (final item in [...byName, ..._catalog.parse(response)])
          if (seen.add(item.id)) item,
      ];
    } catch (error) {
      if (_disposed || search != _search) return;
      debugPrint('[Explore] Search did not get through: $error');
      _more = false;
    }
    _searching = false;
    _notify();
  }

  void _onUserDataChanged() {
    var changed = false;
    for (final MapEntry(:key, value: shelf) in _shelves.entries.toList()) {
      final patched = userDataSync.applyAll(shelf.items);
      if (identical(patched, shelf.items)) continue;
      _shelves[key] = shelf.withItems(patched);
      changed = true;
    }
    final results = userDataSync.applyAll(_results);
    if (!identical(results, _results)) {
      _results = results;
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
    _typing?.cancel();
    userDataSync.removeListener(_onUserDataChanged);
    super.dispose();
  }
}
