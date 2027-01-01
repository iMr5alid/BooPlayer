import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The lists people elsewhere keep for us, each in its own order.
enum TrendingList {
  movies('movie', 'top'),
  series('series', 'top'),

  /// Titles that are out now, which the source calls its rating lists. They
  /// hold unrated ones too and come in no order of rating.
  bestMovies('movie', 'imdbRating'),
  bestSeries('series', 'imdbRating');

  const TrendingList(this.type, this.catalog);

  final String type;
  final String catalog;
}

/// One list as it was read: IMDb ids in its order, and how IMDb's viewers
/// rate the ones that are rated.
class OutsideList {
  final List<String> ids;
  final Map<String, double> ratings;

  const OutsideList(this.ids, [this.ratings = const {}]);

  static const empty = OutsideList([]);
}

/// What people are watching, read from Cinemeta, the public catalog Stremio
/// runs. Only IMDb ids and ratings are kept, in order: names and pictures come
/// from the viewer's own server, which is also asked for nothing it doesn't
/// have.
///
/// Each list is kept for two days, and an old one stands in while there's no
/// way out to the internet.
class TrendingTitles {
  TrendingTitles({Dio? dio, DateTime Function()? clock})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 12),
            ),
          ),
      _clock = clock ?? DateTime.now;

  static const maxAge = Duration(days: 2);
  static const host = 'https://v3-cinemeta.strem.io';

  /// Enough of a list for a library that only has some of it.
  static const _pages = 3;
  static const _keyPrefix = 'boo_trending_v2_';

  final Dio _dio;
  final DateTime Function() _clock;

  /// Lists on their way, by key. Rows that want the same one share it.
  final Map<String, Future<OutsideList>> _coming = {};

  /// [list] as people have it now, or only its titles of [genre], which goes
  /// by any name [outsideGenre] knows. Empty when it was never read and can't
  /// be now.
  Future<OutsideList> load(
    TrendingList list, {
    String? genre,
    bool refresh = false,
  }) {
    final named = genre == null ? null : outsideGenre(genre, list);
    if (genre != null && named == null) return Future.value(OutsideList.empty);
    final key = '$_keyPrefix${list.name}${named == null ? '' : '_$named'}';
    return _coming[key] ??= _load(key, list, named, refresh).whenComplete(() {
      // In braces: handing back what's removed would have it wait for itself.
      _coming.remove(key);
    });
  }

  Future<OutsideList> _load(
    String key,
    TrendingList list,
    String? genre,
    bool refresh,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final kept = _decode(prefs.getString(key));
    final now = _clock();
    if (!refresh &&
        kept != null &&
        kept.list.ids.isNotEmpty &&
        now.difference(kept.at) < maxAge &&
        !kept.at.isAfter(now)) {
      return kept.list;
    }
    try {
      final read = await _fetch(list, genre);
      if (read.ids.isEmpty) return kept?.list ?? OutsideList.empty;
      await prefs.setString(
        key,
        jsonEncode({
          'at': now.millisecondsSinceEpoch,
          'ids': read.ids,
          'ratings': read.ratings,
        }),
      );
      return read;
    } catch (error) {
      debugPrint('[Trending] ${list.name} could not be read: $error');
      return kept?.list ?? OutsideList.empty;
    }
  }

  Future<OutsideList> _fetch(TrendingList list, String? genre) async {
    final ids = <String>{};
    final ratings = <String, double>{};
    for (var page = 0; page < _pages; page++) {
      final before = ids.length;
      final wanted = [
        if (genre != null) 'genre=${Uri.encodeComponent(genre)}',
        if (page > 0) 'skip=$before',
      ].join('&');
      final path = '$host/catalog/${list.type}/${list.catalog}';
      final Response<dynamic> response;
      try {
        response = await _dio.get<dynamic>(
          wanted.isEmpty ? '$path.json' : '$path/$wanted.json',
        );
      } catch (_) {
        // The first page is the part that matters.
        if (page == 0) rethrow;
        break;
      }
      final data = response.data is String
          ? jsonDecode(response.data as String)
          : response.data;
      final metas = data is Map ? data['metas'] : null;
      for (final meta in metas is List ? metas : const []) {
        if (meta is! Map) continue;
        final id = (meta['imdb_id'] ?? meta['id'])?.toString() ?? '';
        if (!_imdbId.hasMatch(id) || !ids.add(id)) continue;
        final rating = double.tryParse('${meta['imdbRating'] ?? ''}');
        if (rating != null) ratings[id] = rating;
      }
      if (ids.length == before) break;
    }
    return OutsideList(ids.toList(), ratings);
  }

  static final _imdbId = RegExp(r'^tt\d+$');

  static ({DateTime at, OutsideList list})? _decode(String? raw) {
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as Map;
      return (
        at: DateTime.fromMillisecondsSinceEpoch((data['at'] as num).toInt()),
        list: OutsideList(
          [for (final id in data['ids'] as List) id.toString()],
          {
            for (final MapEntry(:key, :value)
                in (data['ratings'] as Map? ?? const {}).entries)
              '$key': (value as num).toDouble(),
          },
        ),
      );
    } catch (_) {
      return null;
    }
  }
}

/// What the outside source calls the genre a server files as [name], in
/// English or in Arabic. Null for one it has no list of.
String? outsideGenre(String name, TrendingList list) {
  final said = name.toLowerCase();
  for (final (words, genre) in _genres) {
    if (!words.hasMatch(said)) continue;
    return list.type == 'movie' && _seriesOnly.contains(genre) ? null : genre;
  }
  return null;
}

const _seriesOnly = {'Reality-TV', 'Talk-Show', 'Game-Show'};

// Two in one, like "War & Politics", go by the first that matches, and a name
// inside another, like Fantasy in the Arabic for science fiction, comes after.
final _genres = [
  for (final (words, genre) in const [
    (r'sci-?fi|science.?fiction|خيال علمي', 'Sci-Fi'),
    (r'reality|واقع', 'Reality-TV'),
    (r'talk|حواري', 'Talk-Show'),
    (r'game.?show|مسابقات', 'Game-Show'),
    (r'animation|anime|أنيم|انيم|أنمي|انمي|رسوم', 'Animation'),
    (r'documentary|وثائقي', 'Documentary'),
    (r'action|أكشن|اكشن|حركة', 'Action'),
    (r'adventure|مغامر', 'Adventure'),
    (r'biograph|سيرة', 'Biography'),
    (r'comedy|كوميد', 'Comedy'),
    (r'crime|جريم|جرائم', 'Crime'),
    (r'family|kids|children|عائل|أطفال|اطفال', 'Family'),
    (r'fantasy|فانتاز|خيال', 'Fantasy'),
    (r'histor|تاريخ', 'History'),
    (r'horror|رعب', 'Horror'),
    (r'myster|غموض', 'Mystery'),
    (r'romance|romantic|رومانس', 'Romance'),
    (r'sport|رياض', 'Sport'),
    (r'thriller|suspense|إثارة|اثارة|تشويق', 'Thriller'),
    (r'\bwar\b|حرب', 'War'),
    (r'western|غرب', 'Western'),
    (r'drama|دراما', 'Drama'),
  ])
    (RegExp(words), genre),
];
