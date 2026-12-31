import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:server_core/server_core.dart';

import '../models/aggregated_item.dart';
import '../services/user_data_sync.dart';
import '../utils/blocked_ratings.dart';

enum ExploreKind {
  movies('Movie'),
  series('Series');

  const ExploreKind(this.itemType);

  final String itemType;
}

enum ExploreSort {
  recentlyAdded('DateCreated,SortName', 'Descending'),
  name('SortName', 'Ascending'),
  releaseDate('PremiereDate,ProductionYear,SortName', 'Descending'),
  rating('CommunityRating,SortName', 'Descending');

  const ExploreSort(this.sortBy, this.sortOrder);

  final String sortBy;
  final String sortOrder;
}

/// What the Explore screen shows: one kind of title from every library on the
/// active server, narrowed by a genre, a search and a couple of filters.
class AmberExploreViewModel extends ChangeNotifier {
  AmberExploreViewModel(
    this._client, {
    this.searchDelay = const Duration(milliseconds: 350),
  }) {
    userDataSync.addListener(_onUserDataChanged);
  }

  final MediaServerClient _client;

  /// How long typing has to pause before the server is asked.
  final Duration searchDelay;

  @visibleForTesting
  static const pageSize = 60;

  static const _fields =
      'Genres,ProductionYear,ProviderIds,OfficialRating,RecursiveItemCount,'
      'RunTimeTicks,UserData';

  ExploreKind _kind = ExploreKind.movies;
  ExploreSort _sort = ExploreSort.recentlyAdded;
  String? _genre;
  String _query = '';
  bool _unwatchedOnly = false;
  bool _favoritesOnly = false;

  ExploreKind get kind => _kind;
  ExploreSort get sort => _sort;

  /// The picked genre's name, or null for all of them.
  String? get genre => _genre;
  String get query => _query;
  bool get unwatchedOnly => _unwatchedOnly;
  bool get favoritesOnly => _favoritesOnly;
  bool get filtered => _unwatchedOnly || _favoritesOnly;

  List<AggregatedItem> _items = const [];
  List<AggregatedItem> get items => _items;

  final Map<ExploreKind, List<String>> _genres = {};
  List<String> get genres => _genres[_kind] ?? const [];

  bool _loading = false;
  bool get isLoading => _loading;

  bool _failed = false;

  /// The last load didn't get through, with nothing to show for it.
  bool get failed => _failed;

  // How far into the server's list has been read, which blocked titles
  // dropping out would put ahead of [items].
  int _read = 0;
  bool _more = false;
  bool get hasMore => _more;

  /// Bumped by every change of what's asked for, so an answer to the last
  /// question can't land on this one.
  int _generation = 0;
  Timer? _typing;
  bool _disposed = false;

  ImageApi get imageApi => _client.imageApi;

  Future<void> load() => Future.wait([_reload(), _loadGenres()]);

  Future<void> refresh() {
    _genres.remove(_kind);
    return load();
  }

  void setKind(ExploreKind kind) {
    if (kind == _kind) return;
    _kind = kind;
    // Shows and films don't share every genre.
    _genre = null;
    unawaited(load());
  }

  void setGenre(String? genre) {
    if (genre == _genre) return;
    _genre = genre;
    unawaited(_reload());
  }

  void setSort(ExploreSort sort) {
    if (sort == _sort) return;
    _sort = sort;
    unawaited(_reload());
  }

  void setFilters({required bool unwatchedOnly, required bool favoritesOnly}) {
    if (unwatchedOnly == _unwatchedOnly && favoritesOnly == _favoritesOnly) {
      return;
    }
    _unwatchedOnly = unwatchedOnly;
    _favoritesOnly = favoritesOnly;
    unawaited(_reload());
  }

  void setQuery(String text, {bool now = false}) {
    final query = text.trim();
    _typing?.cancel();
    if (query == _query) return;
    if (now || query.isEmpty) {
      _query = query;
      unawaited(_reload());
      return;
    }
    _typing = Timer(searchDelay, () {
      _query = query;
      unawaited(_reload());
    });
  }

  Future<void> _reload() async {
    final generation = ++_generation;
    _loading = true;
    _failed = false;
    _items = const [];
    _read = 0;
    _more = false;
    _notify();
    await _loadPage(generation);
  }

  Future<void> loadMore() async {
    if (_loading || !_more) return;
    _loading = true;
    _notify();
    await _loadPage(_generation);
  }

  Future<void> _loadPage(int generation) async {
    try {
      final response = await _client.itemsApi.getItems(
        includeItemTypes: [_kind.itemType],
        recursive: true,
        searchTerm: _query.isEmpty ? null : _query,
        genres: _genre == null ? null : [_genre!],
        sortBy: _sort.sortBy,
        sortOrder: _sort.sortOrder,
        filters: [
          if (_unwatchedOnly) 'IsUnplayed',
          if (_favoritesOnly) 'IsFavorite',
        ],
        fields: _fields,
        startIndex: _read,
        limit: pageSize,
      );
      if (_disposed || generation != _generation) return;
      final raw = response['Items'] as List? ?? const [];
      _read += raw.length;
      final total = response['TotalRecordCount'] as int?;
      _more =
          raw.isNotEmpty &&
          (total != null && total > 0
              ? _read < total
              : raw.length >= pageSize);
      final seen = {for (final item in _items) item.id};
      final page = [
        for (final entry in raw)
          if (entry is Map)
            AggregatedItem(
              id: entry['Id']?.toString() ?? '',
              serverId: entry['ServerId']?.toString() ?? '',
              rawData: Map<String, dynamic>.from(entry),
            ),
      ];
      _items = userDataSync.applyAll([
        ..._items,
        for (final item in withoutBlockedItems(page))
          if (seen.add(item.id)) item,
      ]);
    } catch (error) {
      if (_disposed || generation != _generation) return;
      debugPrint('[Explore] Could not load titles: $error');
      _more = false;
      _failed = _items.isEmpty;
    }
    _loading = false;
    _notify();
  }

  Future<void> _loadGenres() async {
    final kind = _kind;
    if (_genres.containsKey(kind)) return;
    try {
      final response = await _client.itemsApi.getGenres(
        sortBy: 'SortName',
        sortOrder: 'Ascending',
        recursive: true,
        includeItemTypes: [kind.itemType],
      );
      if (_disposed) return;
      _genres[kind] = [
        for (final entry in response['Items'] as List? ?? const [])
          if (entry is Map)
            if (entry['Name']?.toString().trim() case final name?
                when name.isNotEmpty)
              name,
      ];
      _notify();
    } catch (error) {
      // The rest of the screen works without them.
      debugPrint('[Explore] Could not load genres: $error');
    }
  }

  void _onUserDataChanged() {
    final patched = userDataSync.applyAll(_items);
    if (identical(patched, _items)) return;
    _items = patched;
    _notify();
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
