import 'dart:math' as math;

import 'package:server_core/server_core.dart';

import '../../booplayer/award_winners.dart';
import '../../booplayer/trending_titles.dart';
import '../models/aggregated_item.dart';
import '../utils/blocked_ratings.dart';
import '../utils/merged_copies.dart' show titleMatchKeys;
import '../utils/quality_marks.dart';
import 'user_data_sync.dart';

/// Winners, in order, and what each of them won, by its id.
class AwardedTitles {
  final List<AggregatedItem> items;
  final Map<String, List<Award>> won;

  const AwardedTitles(this.items, this.won);

  List<Award> awardsOf(AggregatedItem item) => won[item.id] ?? const [];
}

/// A title with the people in it, and how good its file is.
class WholeTitle {
  final AggregatedItem item;
  final List<String> marks;

  const WholeTitle(this.item, this.marks);

  /// The first few who act in it, by the names they go by in the app.
  List<String> cast(int most) => [
    for (final person in item.people)
      if (person['Type'] == 'Actor' && '${person['Name'] ?? ''}'.isNotEmpty)
        item.personName('${person['Name']}'),
  ].take(most).toList();
}

/// The questions Home and Explore ask one server about its films and shows.
class AmberCatalog {
  AmberCatalog(
    this._client, {
    TrendingTitles? trending,
    AwardWinners? winners,
  }) : _trending = trending ?? TrendingTitles(),
       _winners = winners ?? AwardWinners();

  final MediaServerClient _client;
  final TrendingTitles _trending;
  final AwardWinners _winners;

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
    List<String>? ids,
    DateTime? releasedSince,
  }) async => parse(
    await _client.itemsApi.getItems(
      includeItemTypes: types,
      recursive: true,
      collapseBoxSetItems: false,
      ids: ids,
      minPremiereDate: releasedSince,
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

  final Map<String, Future<WholeTitle>> _whole = {};

  /// All there is to say about [item]. A show goes by the file of its first
  /// episode.
  Future<WholeTitle> whole(AggregatedItem item) =>
      _whole[item.id] ??= _askWhole(item).onError<Object>((error, stack) {
        _whole.remove(item.id);
        Error.throwWithStackTrace(error, stack);
      });

  Future<WholeTitle> _askWhole(AggregatedItem item) async {
    final show = item.type == 'Series';
    final (raw, episodes) = await (
      _client.itemsApi.getItem(item.id),
      show
          ? _client.itemsApi
                .getItems(
                  parentId: item.id,
                  includeItemTypes: const ['Episode'],
                  recursive: true,
                  fields: 'MediaSources,MediaStreams',
                  limit: 1,
                  enableTotalRecordCount: false,
                )
                .then(parse)
                .onError((_, _) => const [])
          : Future.value(const <AggregatedItem>[]),
    ).wait;
    final whole = AggregatedItem(
      id: item.id,
      serverId: item.serverId,
      rawData: raw,
    );
    final file = show ? episodes.firstOrNull : whole;
    return WholeTitle(
      whole,
      file == null ? const [] : amberQualityOfItem(file),
    );
  }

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
    String? genre,
    bool refresh = false,
    int enough = 30,
  }) async => _here(
    list,
    (await _trending.load(list, genre: genre, refresh: refresh)).ids,
    enough,
  );

  /// The titles of an outside [list] this server has and that are rated at
  /// least [least] there, the best first.
  Future<List<({AggregatedItem item, double rating})>> best(
    TrendingList list, {
    bool refresh = false,
    required double least,
  }) async {
    final OutsideList(:ids, :ratings) = await _trending.load(
      list,
      refresh: refresh,
    );
    double of(String id) => ratings[id] ?? 0;
    final good = ids.where((id) => of(id) >= least).toList()
      ..sort((a, b) => of(b).compareTo(of(a)));
    return [
      for (final item in await _here(list, good, good.length))
        (item: item, rating: of(item.imdbId!.toLowerCase())),
    ];
  }

  Future<List<AggregatedItem>> _here(
    TrendingList list,
    List<String> ids,
    int enough,
  ) async {
    final type = list.type == 'movie' ? 'Movie' : 'Series';
    final byId = <String, AggregatedItem>{};
    for (var start = 0; start < ids.length; start += _batch) {
      byId.addAll(await _byImdb(type, ids.skip(start).take(_batch).toSet()));
      if (byId.length >= enough) break;
    }
    return [for (final id in ids) ?byId[id]];
  }

  /// The films of [ids] this server has, by their IMDb ids.
  Future<Map<String, AggregatedItem>> filmsByImdb(Set<String> ids) async {
    final all = ids.toList();
    final found = <String, AggregatedItem>{};
    for (var start = 0; start < all.length; start += _batch) {
      found.addAll(
        await _byImdb('Movie', all.skip(start).take(_batch).toSet()),
      );
    }
    return found;
  }

  Future<Map<String, AggregatedItem>> _byImdb(
    String type,
    Set<String> ids,
  ) async {
    final response = await _client.itemsApi.getItems(
      recursive: true,
      includeItemTypes: [type],
      collapseBoxSetItems: false,
      anyProviderIdEquals: [for (final id in ids) 'imdb.$id'].join(','),
      // Bounds the answer from a server that ignores the filter.
      limit: ids.length * 2,
      fields: fields,
      enableTotalRecordCount: false,
    );
    final found = <String, AggregatedItem>{};
    for (final item in parse(response)) {
      final id = item.imdbId?.toLowerCase();
      if (id != null && ids.contains(id)) found.putIfAbsent(id, () => item);
    }
    return found;
  }

  /// The films or the shows of [numbers] this server has, by the numbers TMDB
  /// gives them.
  Future<List<AggregatedItem>> byTmdb(String type, List<String> numbers) async {
    if (numbers.isEmpty) return const [];
    final response = await _client.itemsApi.getItems(
      recursive: true,
      includeItemTypes: [type],
      collapseBoxSetItems: false,
      anyProviderIdEquals: [for (final id in numbers) 'tmdb.$id'].join(','),
      limit: numbers.length * 2,
      fields: fields,
      enableTotalRecordCount: false,
    );
    final wanted = numbers.toSet();
    return [
      // A server that ignores the filter would answer with anything.
      for (final item in parse(response))
        if (wanted.contains(item.tmdbId)) item,
    ];
  }

  /// The newest winners of the big awards this server has, and what each of
  /// them won, by its id.
  Future<AwardedTitles> awarded({required bool movies, int most = 50}) async {
    final list = await _winners.of(movies: movies);
    final byId = {for (final winner in list) winner.id: winner.awards};
    final items = (await _here(
      movies ? TrendingList.movies : TrendingList.series,
      [for (final winner in list) winner.id],
      most,
    )).take(most).toList();
    return AwardedTitles(items, {
      for (final item in items) item.id: byId[item.imdbId!.toLowerCase()]!,
    });
  }

  /// How long ago something may have come out and still be new.
  static const _newFor = Duration(days: 540);

  /// Reads the films or the shows that came out lately, the last ones added
  /// first, a page at a time, and then everything else by when it was added.
  /// A title that's in two libraries, such as in 4K and in Full HD, is there
  /// once. An empty page is the end.
  Future<List<AggregatedItem>> Function(int start) newest({
    required bool movies,
    DateTime? now,
  }) {
    final since = (now ?? DateTime.now()).subtract(_newFor);
    final seen = <String>{};
    var read = 0;
    var old = false;
    var ended = false;
    List<AggregatedItem> once(List<AggregatedItem> items) => [
      for (final item in items)
        if (_firstOf(item, seen)) item,
    ];
    return (start) async {
      if (start == 0) {
        seen.clear();
        read = 0;
        old = ended = false;
      }
      final page = <AggregatedItem>[];
      while (!ended && page.length < _page ~/ 3) {
        if (!old && !movies) {
          page.addAll(once(await _showsGoingOn(since)));
          old = true;
          continue;
        }
        final more = await ask(
          types: [movies ? 'Movie' : 'Series'],
          sortBy: movies
              ? 'DateCreated,SortName'
              : 'DateLastContentAdded,SortName',
          releasedSince: old ? null : since,
          start: read,
          limit: _page,
        );
        read += _page;
        page.addAll(once(more));
        if (more.length >= _page) continue;
        ended = old;
        old = true;
        read = 0;
      }
      return page;
    };
  }

  /// Whether [item] is the first of its title, going by [seen].
  static bool _firstOf(AggregatedItem item, Set<String> seen) {
    final keys = {item.id, ...titleMatchKeys(item)};
    final first = !keys.any(seen.contains);
    // The ids a second copy has beside the one they share lead on to a third.
    seen.addAll(keys);
    return first;
  }

  /// The shows with episodes that came out [since], the last one added first.
  /// A show that's been on for years is as new as its last episode.
  Future<List<AggregatedItem>> _showsGoingOn(DateTime since) async {
    final episodes = parse(
      await _client.itemsApi.getItems(
        includeItemTypes: const ['Episode'],
        recursive: true,
        collapseBoxSetItems: false,
        minPremiereDate: since,
        sortBy: 'DateCreated,SortName',
        sortOrder: 'Descending',
        fields: '',
        limit: 300,
        enableTotalRecordCount: false,
        enableUserData: false,
      ),
    );
    final ids = {for (final episode in episodes) ?episode.seriesId};
    final wanted = ids.take(_page).toList();
    if (wanted.isEmpty) return const [];
    final shows = {
      for (final show in await ask(
        types: const ['Series'],
        ids: wanted,
        sortBy: 'SortName',
        limit: wanted.length,
      ))
        show.id: show,
    };
    return [for (final id in wanted) ?shows[id]];
  }

  static const _page = 60;

  /// Reads every film and show of a [genre] or of [studios], a page at a time:
  /// for a genre what people are watching of it first, and then the rest from
  /// the newest down. An empty page is the end.
  Future<List<AggregatedItem>> Function(int start) reader({
    String? genre,
    List<String>? studios,
  }) {
    final seen = <String>{};
    var read = 0;
    var ended = false;
    return (start) async {
      if (start == 0) {
        seen.clear();
        read = 0;
        ended = false;
      }
      final page = <AggregatedItem>[];
      if (start == 0 && genre != null) {
        final popular = await Future.wait([
          for (final list in const [TrendingList.movies, TrendingList.series])
            trending(list, genre: genre, enough: _page),
        ]);
        page.addAll(takingTurns(popular).where((item) => seen.add(item.id)));
      }
      while (!ended && page.length < _page ~/ 3) {
        final more = await ask(
          sortBy: 'PremiereDate,SortName',
          genres: genre == null ? null : [genre],
          studios: studios,
          start: read,
          limit: _page,
        );
        read += _page;
        ended = more.isEmpty;
        page.addAll(more.where((item) => seen.add(item.id)));
      }
      return page;
    };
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

/// Counts the days on the viewer's own clock.
int dayOf(DateTime now) =>
    DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

/// [list] in the same order all of [day], and in another one the next. Lists
/// of one page go by a [salt] of their own.
List<T> shuffledOn<T>(int day, List<T> list, int salt) =>
    [...list]..shuffle(math.Random(day * 31 + salt));

/// Takes from each list in turn, so none of them fills a row alone.
List<T> takingTurns<T>(List<List<T>> lists) {
  final longest = lists.fold(0, (most, list) => math.max(most, list.length));
  return [
    for (var i = 0; i < longest; i++)
      for (final list in lists)
        if (i < list.length) list[i],
  ];
}
