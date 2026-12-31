import 'dart:math' as math;

import 'package:server_core/server_core.dart';

import '../../booplayer/trending_titles.dart';
import '../models/aggregated_item.dart';
import '../utils/blocked_ratings.dart';
import 'user_data_sync.dart';

/// The questions Home and Explore ask one server about its films and shows.
class AmberCatalog {
  AmberCatalog(this._client, {TrendingTitles? trending})
    : _trending = trending ?? TrendingTitles();

  final MediaServerClient _client;
  final TrendingTitles _trending;

  static const titles = ['Movie', 'Series'];

  /// How many ids one lookup asks for, to keep the address short.
  static const _batch = 100;

  static const fields =
      'Genres,ProductionYear,ProviderIds,OfficialRating,RecursiveItemCount,'
      'RunTimeTicks,UserData,Overview,OriginalTitle,CommunityRating';

  ImageApi get imageApi => _client.imageApi;

  Future<List<AggregatedItem>> ask({
    List<String> types = titles,
    required String sortBy,
    String sortOrder = 'Descending',
    required int limit,
    int? start,
    List<String>? filters,
    List<String>? genres,
    List<String>? studios,
    String extraFields = '',
  }) async => parse(
    await _client.itemsApi.getItems(
      includeItemTypes: types,
      recursive: true,
      collapseBoxSetItems: false,
      sortBy: sortBy,
      sortOrder: sortOrder,
      filters: filters,
      genres: genres,
      studios: studios,
      fields: extraFields.isEmpty ? fields : '$fields,$extraFields',
      startIndex: start,
      limit: limit,
      enableTotalRecordCount: false,
    ),
  );

  /// Every film and episode that was watched, the last one first.
  Future<List<AggregatedItem>> watched({int most = 10000}) async {
    const page = 500;
    final found = <AggregatedItem>[];
    for (var start = 0; start < most; start += page) {
      final response = await _client.itemsApi.getItems(
        includeItemTypes: const ['Movie', 'Episode'],
        recursive: true,
        collapseBoxSetItems: false,
        sortBy: 'DatePlayed,SortName',
        sortOrder: 'Descending',
        filters: const ['IsPlayed'],
        fields: 'Genres,ProductionYear,RunTimeTicks,UserData',
        startIndex: start,
        limit: page,
        enableTotalRecordCount: false,
      );
      found.addAll(parse(response));
      // Counted before anything is left out, or a page could look short.
      if ((response['Items'] as List? ?? const []).length < page) break;
    }
    return found;
  }

  /// One title of a kind to stand for all of them, and how many there are.
  Future<({AggregatedItem? face, int count})> glance({
    List<String>? genres,
    List<String>? studios,
    int start = 0,
  }) async {
    final response = await _client.itemsApi.getItems(
      includeItemTypes: titles,
      recursive: true,
      collapseBoxSetItems: false,
      sortBy: 'CommunityRating,SortName',
      sortOrder: 'Descending',
      genres: genres,
      studios: studios,
      fields: 'ProviderIds',
      startIndex: start,
      limit: 6,
      enableTotalRecordCount: true,
    );
    final found = parse(response);
    return (
      face:
          found.where((item) => item.backdropImageTags.isNotEmpty).firstOrNull ??
          found.firstOrNull,
      count: (response['TotalRecordCount'] as num?)?.toInt() ?? found.length,
    );
  }

  Future<List<String>> genreNames() async {
    final response = await _client.itemsApi.getGenres(
      includeItemTypes: titles,
      recursive: true,
      sortBy: 'SortName',
    );
    return [
      for (final genre in response['Items'] as List? ?? const [])
        if (genre is Map && '${genre['Name'] ?? ''}'.isNotEmpty)
          '${genre['Name']}',
    ];
  }

  Future<List<AggregatedItem>> similarTo(String id, {int limit = 20}) async =>
      parse(await _client.itemsApi.getSimilarItems(id, limit: limit));

  /// The titles of an outside [list] this server has, still in its order.
  /// Stops looking once it has [enough].
  Future<List<AggregatedItem>> trending(
    TrendingList list, {
    bool refresh = false,
    int enough = 30,
  }) async {
    final ids = await _trending.load(list, refresh: refresh);
    final byId = <String, AggregatedItem>{};
    for (var start = 0; start < ids.length; start += _batch) {
      final batch = ids.skip(start).take(_batch).toList();
      final response = await _client.itemsApi.getItems(
        recursive: true,
        includeItemTypes: [list.type == 'movie' ? 'Movie' : 'Series'],
        collapseBoxSetItems: false,
        anyProviderIdEquals: [for (final id in batch) 'imdb.$id'].join(','),
        // Bounds the answer from a server that ignores the filter.
        limit: batch.length * 2,
        fields: fields,
        enableTotalRecordCount: false,
      );
      final asked = batch.toSet();
      for (final item in parse(response)) {
        final id = item.imdbId?.toLowerCase();
        if (id != null && asked.contains(id)) byId.putIfAbsent(id, () => item);
      }
      if (byId.length >= enough) break;
    }
    return [for (final id in ids) ?byId[id]];
  }

  List<AggregatedItem> parse(Map<String, dynamic> response) =>
      userDataSync.applyAll(
        withoutBlockedItems([
          for (final entry in response['Items'] as List? ?? const [])
            if (entry is Map)
              AggregatedItem(
                id: entry['Id']?.toString() ?? '',
                serverId: entry['ServerId']?.toString() ?? '',
                rawData: Map<String, dynamic>.from(entry),
              ),
        ]).toList(),
      );
}

/// Takes from each list in turn, so none of them fills a row alone.
List<T> takingTurns<T>(List<List<T>> lists) {
  final longest = lists.fold(0, (most, list) => math.max(most, list.length));
  return [
    for (var i = 0; i < longest; i++)
      for (final list in lists)
        if (i < list.length) list[i],
  ];
}
