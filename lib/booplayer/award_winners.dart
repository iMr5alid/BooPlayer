import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The big awards, in the order they're shown.
enum Award {
  oscar(movies: true, best: 1, [
    'Q102427', 'Q106800', 'Q105304', 'Q111332', 'Q103618', 'Q103916', //
    'Q106291', 'Q106301', 'Q103360', 'Q41417', 'Q107258', 'Q131520',
    'Q281939', 'Q393686', 'Q277751', 'Q277536', 'Q487136', 'Q488651',
    'Q112243', 'Q830079',
  ]),
  bafta(movies: true, best: 1, [
    'Q139184', 'Q2663714', 'Q240201', 'Q2925687', 'Q511553', 'Q400007', //
    'Q687123', 'Q548389', 'Q787123', 'Q787131', 'Q41375', 'Q739694',
  ]),
  globe(movies: true, best: 2, [
    'Q1011509', 'Q670282', 'Q878902', 'Q387380', 'Q124316689', 'Q593098', //
    'Q463085', 'Q181883', 'Q1011564', 'Q586356',
  ]),
  critics(movies: true, best: 1, [
    'Q922299', 'Q922357', 'Q828289', 'Q922322', 'Q922263', //
  ]),
  palm(movies: true, best: 1, ['Q179808']),
  emmy(movies: false, best: 4, [
    'Q989438', 'Q2110156', 'Q13423511', 'Q20714679', 'Q337926', 'Q989439', //
    'Q989445', 'Q989442', 'Q1287335', 'Q989447', 'Q989453', 'Q1286639',
    'Q1285504', 'Q1285970', 'Q989450', 'Q583972', 'Q3123491', 'Q3045762',
    'Q1277961',
  ]),
  globeTv(movies: false, best: 3, [
    'Q1255198', 'Q596294', 'Q265435', 'Q1257493', 'Q1257501', 'Q138996', //
    'Q1255210', 'Q251542', 'Q673229',
  ]);

  const Award(this.prizes, {required this.movies, required this.best});

  /// Whether it's one for films, or else for shows.
  final bool movies;

  /// The numbers Wikidata gives its prizes. The first [best] of them are for
  /// the year's best title.
  final List<String> prizes;
  final int best;

  static List<Award> of({required bool movies}) => [
    for (final award in values)
      if (award.movies == movies) award,
  ];
}

/// A title that won, and when it last did.
@immutable
class AwardWinner {
  final String id;
  final int year;

  /// More for more prizes, and for the bigger ones.
  final int score;
  final List<Award> awards;

  const AwardWinner(this.id, this.year, this.score, this.awards);

  bool get isMovie => awards.first.movies;

  List<Object> toJson() => [
    id,
    year,
    score,
    awards.map((award) => award.name).join(' '),
  ];

  static AwardWinner? fromJson(Object? row) {
    if (row case [
      final String id,
      final num year,
      final num score,
      final String names,
    ]) {
      final won = names.split(' ');
      final awards = [
        for (final award in Award.values)
          if (won.contains(award.name)) award,
      ];
      if (awards.isNotEmpty) {
        return AwardWinner(id, year.toInt(), score.toInt(), awards);
      }
    }
    return null;
  }
}

/// Which films and shows won the big awards: a list that comes with the app,
/// and the last two years of it as Wikidata has them, read once a week.
class AwardWinners {
  AwardWinners({Dio? dio, DateTime Function()? clock, AssetBundle? bundle})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 15),
              // Wikimedia turns away who doesn't say what they are. A browser
              // says it by itself.
              headers: {
                if (!kIsWeb) 'User-Agent': 'MediaPlayer/1.0 (award winners)',
              },
            ),
          ),
      _clock = clock ?? DateTime.now,
      _bundle = bundle ?? rootBundle;

  static const maxAge = Duration(days: 7);

  /// How long the newest winners are waited for.
  static const patience = Duration(seconds: 3);
  static const shipped = 'assets/awards/winners.json';
  static const _source = 'https://query.wikidata.org/sparql';
  static const _keptKey = 'boo_award_winners_v1';

  final Dio _dio;
  final DateTime Function() _clock;
  final AssetBundle _bundle;
  Future<List<AwardWinner>>? _all;

  /// The films that won, or the shows: the newest first, and of a year the
  /// ones that won the most.
  Future<List<AwardWinner>> of({required bool movies}) async => [
    for (final winner in await (_all ??= _load()))
      if (winner.isMovie == movies) winner,
  ];

  Future<List<AwardWinner>> _load() async {
    final (base, newer) = await (
      _shippedList(),
      // A slow answer is kept for the next time.
      _lately().timeout(patience, onTimeout: () => const []),
    ).wait;
    return joined(base, newer);
  }

  Future<List<AwardWinner>> _shippedList() async {
    try {
      return _read(jsonDecode(await _bundle.loadString(shipped)));
    } catch (error) {
      debugPrint('[Awards] The list in the app could not be read: $error');
      return const [];
    }
  }

  static List<AwardWinner> _read(Object? rows) => [
    for (final row in rows is List ? rows : const [])
      ?AwardWinner.fromJson(row),
  ];

  Future<List<AwardWinner>> _lately() async {
    final prefs = await SharedPreferences.getInstance();
    final now = _clock();
    var kept = const <AwardWinner>[];
    try {
      if (prefs.getString(_keptKey) case final raw?) {
        final data = jsonDecode(raw) as Map;
        kept = _read(data['list']);
        final age = now.difference(
          DateTime.fromMillisecondsSinceEpoch((data['at'] as num).toInt()),
        );
        if (kept.isNotEmpty && !age.isNegative && age < maxAge) return kept;
      }
    } catch (_) {
      // Read anew.
    }
    try {
      final answer = await _dio.get<dynamic>(
        _source,
        queryParameters: {'format': 'json', 'query': question(now.year - 1)},
      );
      final data = answer.data is String
          ? jsonDecode(answer.data as String)
          : answer.data;
      final list = readWinners((data as Map)['results']['bindings'] as List);
      if (list.isEmpty) return kept;
      await prefs.setString(
        _keptKey,
        jsonEncode({'at': now.millisecondsSinceEpoch, 'list': list}),
      );
      return list;
    } catch (error) {
      debugPrint('[Awards] The newest winners could not be read: $error');
      return kept;
    }
  }

  /// Asks for every title that won since a year, itself or through someone's
  /// work in it.
  @visibleForTesting
  static String question(int since) {
    final prizes = [
      for (final award in Award.values) ...award.prizes,
    ].map((prize) => 'wd:$prize').join(' ');
    return 'SELECT ?i ?d ?a (MIN(?x) AS ?r) WHERE { VALUES ?a { $prizes } '
        '?s ps:P166 ?a; pq:P585 ?d. '
        'FILTER(?d >= "$since-01-01T00:00:00Z"^^xsd:dateTime) '
        '{ ?f p:P166 ?s } UNION { ?s pq:P1686 ?f } ?f wdt:P345 ?i. '
        'OPTIONAL { ?f wdt:P577 ?x } } GROUP BY ?i ?d ?a';
  }

  /// The titles in an answer.
  @visibleForTesting
  static List<AwardWinner> readWinners(List<dynamic> rows) {
    final found =
        <String, ({List<int> released, List<int> dated, Set<String> prizes})>{};
    String value(Object? row, String name) => row is Map && row[name] is Map
        ? '${(row[name] as Map)['value'] ?? ''}'
        : '';
    int year(String date) =>
        date.length < 4 ? 0 : int.tryParse(date.substring(0, 4)) ?? 0;
    for (final row in rows) {
      final id = value(row, 'i');
      final prize = value(row, 'a').split('/').last;
      if (!_imdbId.hasMatch(id) || !_awardOf.containsKey(prize)) continue;
      final title = found[id] ??= (released: [], dated: [], prizes: {});
      final released = year(value(row, 'r'));
      if (released > 0) title.released.add(released);
      title.dated.add(year(value(row, 'd')));
      title.prizes.add(prize);
    }
    int most(List<int> years) => years.fold(0, (a, b) => a > b ? a : b);
    return _inOrder([
      for (final MapEntry(key: id, value: title) in found.entries)
        () {
          final awards = {
            for (final prize in title.prizes) _awardOf[prize]!,
          }.toList()..sort((a, b) => a.index.compareTo(b.index));
          // Some are dated by the year the film is from. All but Cannes are
          // given the year after.
          final later =
              awards.first.movies && awards.any((one) => one != Award.palm);
          final dated = most(title.dated);
          final released = title.released.isEmpty
              ? 0
              : title.released.reduce((a, b) => a < b ? a : b);
          return AwardWinner(
            id,
            later && released + 1 > dated ? released + 1 : dated,
            title.prizes.fold(0, (sum, prize) {
              final award = _awardOf[prize]!;
              return sum +
                  (award.prizes.indexOf(prize) < award.best ? 4 : 1);
            }),
            awards,
          );
        }(),
    ]);
  }

  static final _imdbId = RegExp(r'^tt\d+$');
  static final _awardOf = {
    for (final award in Award.values)
      for (final prize in award.prizes) prize: award,
  };

  static List<AwardWinner> _inOrder(List<AwardWinner> list) => list
    ..sort((a, b) {
      final year = b.year.compareTo(a.year);
      if (year != 0) return year;
      final score = b.score.compareTo(a.score);
      return score != 0 ? score : a.id.compareTo(b.id);
    });

  /// Two lists in one. What the newer one says of a title goes, and no award
  /// is lost.
  @visibleForTesting
  static List<AwardWinner> joined(
    List<AwardWinner> older,
    List<AwardWinner> newer,
  ) {
    final all = {for (final one in older) one.id: one};
    for (final one in newer) {
      final known = all[one.id];
      all[one.id] = known == null
          ? one
          : AwardWinner(
              one.id,
              known.year > one.year ? known.year : one.year,
              known.score > one.score ? known.score : one.score,
              [
                for (final award in Award.values)
                  if (known.awards.contains(award) ||
                      one.awards.contains(award))
                    award,
              ],
            );
    }
    return _inOrder(all.values.toList());
  }
}
