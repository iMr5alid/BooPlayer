import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/trending_titles.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Source implements HttpClientAdapter {
  final asked = <Uri>[];
  Map<String, List<Object>> pages = {};
  bool offline = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? body,
    Future<void>? cancel,
  ) async {
    asked.add(options.uri);
    if (offline) throw Exception('offline');
    return ResponseBody.fromString(
      jsonEncode({'metas': pages[options.uri.path] ?? const []}),
      200,
      headers: {
        'content-type': ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// The lists from outside: read once, kept two days, and never needed.
void main() {
  late _Source source;
  late DateTime now;
  late TrendingTitles titles;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    source = _Source()
      ..pages = {
        '/catalog/movie/top.json': [
          {'imdb_id': 'tt1', 'name': 'One'},
          {'id': 'tt2'},
          {'id': 'kitsu:3'},
          'junk',
          {'imdb_id': 'tt1'},
        ],
        '/catalog/movie/top/skip=2.json': [
          {'id': 'tt4'},
        ],
      };
    now = DateTime(2026, 5, 1);
    titles = TrendingTitles(
      dio: Dio()..httpClientAdapter = source,
      clock: () => now,
    );
  });

  test('reads the ids in order, page after page', () async {
    expect((await titles.load(TrendingList.movies)).ids, ['tt1', 'tt2', 'tt4']);
    expect(source.asked.map((uri) => uri.host).toSet(), {
      'v3-cinemeta.strem.io',
    });
    // Nothing about the viewer goes along.
    expect(source.asked.every((uri) => uri.query.isEmpty), isTrue);
  });

  test('asks again only after two days, or when told to', () async {
    await titles.load(TrendingList.movies);
    final first = source.asked.length;
    now = now.add(const Duration(days: 1));
    await titles.load(TrendingList.movies);
    expect(source.asked, hasLength(first));
    await titles.load(TrendingList.movies, refresh: true);
    expect(source.asked.length, greaterThan(first));
    final second = source.asked.length;
    now = now.add(const Duration(days: 2, minutes: 1));
    await titles.load(TrendingList.movies);
    expect(source.asked.length, greaterThan(second));
  });

  test('an old list stands in while there is no internet', () async {
    await titles.load(TrendingList.movies);
    source.offline = true;
    now = now.add(const Duration(days: 30));
    expect((await titles.load(TrendingList.movies)).ids, ['tt1', 'tt2', 'tt4']);
    expect((await titles.load(TrendingList.series)).ids, isEmpty);
  });

  test('ratings come along and are kept', () async {
    source.pages['/catalog/movie/imdbRating.json'] = [
      {'imdb_id': 'tt1', 'imdbRating': '7.5'},
      {'imdb_id': 'tt2', 'imdbRating': ''},
      {'imdb_id': 'tt3'},
    ];
    await titles.load(TrendingList.bestMovies);
    source.offline = true;
    final kept = await titles.load(TrendingList.bestMovies);
    expect(kept.ids, ['tt1', 'tt2', 'tt3']);
    expect(kept.ratings, {'tt1': 7.5});
  });

  test('a genre has a list of its own, by any name a server gives it', () async {
    source.pages['/catalog/movie/top/genre=Sci-Fi.json'] = [
      {'imdb_id': 'tt7'},
    ];
    for (final name in ['Science Fiction', 'Sci-Fi & Fantasy', 'خيال علمي']) {
      final list = await titles.load(TrendingList.movies, genre: name);
      expect(list.ids, ['tt7'], reason: name);
    }
    expect((await titles.load(TrendingList.movies)).ids, contains('tt1'));
    final asked = source.asked.length;
    expect((await titles.load(TrendingList.movies, genre: 'Indie')).ids, isEmpty);
    expect((await titles.load(TrendingList.movies, genre: 'Reality')).ids, isEmpty);
    expect(source.asked, hasLength(asked), reason: 'it has no such lists');
  });

  test('genres are told apart where one name is part of another', () {
    String? of(String name) => outsideGenre(name, TrendingList.series);
    expect(of('خيال'), 'Fantasy');
    expect(of('War & Politics'), 'War');
    expect(of('Award'), isNull);
    expect(of('Action & Adventure'), 'Action');
    expect(of('Reality'), 'Reality-TV');
    expect(outsideGenre('Reality', TrendingList.movies), isNull);
  });

  test('two rows after the same list ask for it once', () async {
    await Future.wait([
      titles.load(TrendingList.movies),
      titles.load(TrendingList.movies),
    ]);
    expect(
      source.asked.where((uri) => uri.path == '/catalog/movie/top.json'),
      hasLength(1),
    );
  });
}
