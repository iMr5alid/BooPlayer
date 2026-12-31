import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:server_core/server_core.dart';

import '../../booplayer/trending_titles.dart';
import '../models/aggregated_item.dart';
import '../services/amber_catalog.dart';
import '../services/user_data_sync.dart';

/// The rows of the Explore screen, in the order they're shown.
enum ExploreShelfKind {
  /// Films and shows together, numbered.
  trending,
  movies,
  series,

  /// Close to the title in [ExploreShelf.subject].
  becauseYouWatched,
  best,
  newHere,
}

class ExploreShelf {
  final ExploreShelfKind kind;
  final List<AggregatedItem> items;

  /// The title the row is built around, when it's built around one.
  final AggregatedItem? subject;

  const ExploreShelf(this.kind, this.items, {this.subject});
}

/// What the Explore screen shows: ready rows of what people are watching now,
/// kept to titles on the active server, and a search over all of it. Nothing
/// has to be picked first.
class AmberExploreViewModel extends ChangeNotifier {
  AmberExploreViewModel(
    this._client, {
    TrendingTitles? trending,
    this.searchDelay = const Duration(milliseconds: 350),
  }) : _catalog = AmberCatalog(_client, trending: trending) {
    userDataSync.addListener(_onUserDataChanged);
  }

  final MediaServerClient _client;
  final AmberCatalog _catalog;

  /// How long typing has to pause before the server is asked.
  final Duration searchDelay;

  @visibleForTesting
  static const pageSize = 60;

  static const _shelfSize = 20;
  static const _trendingSize = 10;

  /// More than a list holds, for a row that's put in order here.
  static const _all = 1000;

  /// What a title has to be rated to stand in the best row.
  static const _good = 7.0;

  /// A row with fewer than this says nothing.
  static const _fewest = 3;

  final Map<ExploreShelfKind, ExploreShelf> _shelves = {};

  /// The rows with something in them.
  List<ExploreShelf> get shelves => [
    for (final kind in ExploreShelfKind.values) ?_shelves[kind],
  ];

  /// The title at the top: the most watched one with a wide picture.
  AggregatedItem? get lead => _shelves[ExploreShelfKind.trending]?.items
      .where((item) => item.backdropImageTags.isNotEmpty)
      .firstOrNull;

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
        // What's on the screen is better than a gap.
        return;
      }
      if (_disposed || load != _load) return;
      for (final kind in kinds) {
        _shelves.remove(kind);
      }
      for (final shelf in built) {
        if (shelf.items.length >= _fewest) _shelves[shelf.kind] = shelf;
      }
      _notify();
    }

    await Future.wait([
      shelf(const [
        ExploreShelfKind.trending,
        ExploreShelfKind.movies,
        ExploreShelfKind.series,
      ], () => _popular(refresh)),
      shelf(const [ExploreShelfKind.best], () => _best(refresh)),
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

  Future<List<ExploreShelf>> _popular(bool refresh) async {
    final (movies, series) = await (
      _catalog.trending(TrendingList.movies, refresh: refresh),
      _catalog.trending(TrendingList.series, refresh: refresh),
    ).wait;
    return [
      ExploreShelf(
        ExploreShelfKind.trending,
        takingTurns([movies, series]).take(_trendingSize).toList(),
      ),
      // The first few are up in the numbered row already.
      ExploreShelf(
        ExploreShelfKind.movies,
        movies.skip(_trendingSize ~/ 2).take(_shelfSize).toList(),
      ),
      ExploreShelf(
        ExploreShelfKind.series,
        series.skip(_trendingSize ~/ 2).take(_shelfSize).toList(),
      ),
    ];
  }

  Future<List<ExploreShelf>> _best(bool refresh) async {
    final (movies, series) = await (
      _catalog.trending(
        TrendingList.bestMovies,
        refresh: refresh,
        enough: _all,
      ),
      _catalog.trending(
        TrendingList.bestSeries,
        refresh: refresh,
        enough: _all,
      ),
    ).wait;
    double rating(AggregatedItem item) => item.communityRating ?? 0;
    List<AggregatedItem> best(Iterable<AggregatedItem> items) =>
        items.where((item) => rating(item) >= _good).toList()
          ..sort((a, b) => rating(b).compareTo(rating(a)));
    // Cut to size with both kinds in, then the best of them first.
    return [
      ExploreShelf(
        ExploreShelfKind.best,
        best(takingTurns([best(movies), best(series)]).take(_shelfSize)),
      ),
    ];
  }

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

  Future<void> _loadResults(int search) async {
    try {
      final response = await _client.itemsApi.getItems(
        includeItemTypes: const ['Movie', 'Series'],
        recursive: true,
        searchTerm: _query,
        fields: AmberCatalog.fields,
        startIndex: _read,
        limit: pageSize,
      );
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
        for (final item in _catalog.parse(response))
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
      _shelves[key] = ExploreShelf(key, patched, subject: shelf.subject);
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
