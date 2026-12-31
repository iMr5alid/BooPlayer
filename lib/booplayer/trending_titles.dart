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

/// What people are watching, read from Cinemeta, the public catalog Stremio
/// runs. Only IMDb ids are kept, in order: names and pictures come from the
/// viewer's own server, which is also asked for nothing it doesn't have.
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
  static const _keyPrefix = 'boo_trending_v1_';

  final Dio _dio;
  final DateTime Function() _clock;

  /// The IMDb ids of [list], most watched first. Empty when it was never read
  /// and can't be now.
  Future<List<String>> load(TrendingList list, {bool refresh = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$_keyPrefix${list.name}';
    final kept = _decode(prefs.getString(key));
    final now = _clock();
    if (!refresh &&
        kept != null &&
        kept.ids.isNotEmpty &&
        now.difference(kept.at) < maxAge &&
        !kept.at.isAfter(now)) {
      return kept.ids;
    }
    try {
      final ids = await _fetch(list);
      if (ids.isEmpty) return kept?.ids ?? const [];
      await prefs.setString(
        key,
        jsonEncode({'at': now.millisecondsSinceEpoch, 'ids': ids}),
      );
      return ids;
    } catch (error) {
      debugPrint('[Trending] ${list.name} could not be read: $error');
      return kept?.ids ?? const [];
    }
  }

  Future<List<String>> _fetch(TrendingList list) async {
    final ids = <String>{};
    for (var page = 0; page < _pages; page++) {
      final before = ids.length;
      final path = '$host/catalog/${list.type}/${list.catalog}';
      final Response<dynamic> response;
      try {
        response = await _dio.get<dynamic>(
          page == 0 ? '$path.json' : '$path/skip=${ids.length}.json',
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
        if (_imdbId.hasMatch(id)) ids.add(id);
      }
      if (ids.length == before) break;
    }
    return ids.toList();
  }

  static final _imdbId = RegExp(r'^tt\d+$');

  static ({DateTime at, List<String> ids})? _decode(String? raw) {
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as Map;
      return (
        at: DateTime.fromMillisecondsSinceEpoch((data['at'] as num).toInt()),
        ids: [for (final id in data['ids'] as List) id.toString()],
      );
    } catch (_) {
      return null;
    }
  }
}
