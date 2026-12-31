import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/watch_summary.dart';
import 'package:moonfin/data/models/aggregated_item.dart';

AggregatedItem _film(
  String id,
  DateTime at, {
  int minutes = 100,
  List<String> genres = const ['Drama'],
}) => AggregatedItem(
  id: id,
  serverId: 's',
  rawData: {
    'Id': id,
    'Name': id,
    'Type': 'Movie',
    'Genres': genres,
    'RunTimeTicks': minutes * 600000000,
    'UserData': {'Played': true, 'LastPlayedDate': at.toIso8601String()},
  },
);

AggregatedItem _episode(String show, int number, DateTime at) => AggregatedItem(
  id: '$show-$number',
  serverId: 's',
  rawData: {
    'Id': '$show-$number',
    'Name': 'Part $number',
    'Type': 'Episode',
    'SeriesId': show,
    'SeriesName': 'Show $show',
    'RunTimeTicks': 50 * 600000000,
    'UserData': {'Played': true, 'LastPlayedDate': at.toIso8601String()},
  },
);

void main() {
  final items = [
    _film('old', DateTime(2025, 12, 31, 23)),
    _film('a', DateTime(2026, 2, 1, 20), genres: ['Drama', 'Crime']),
    _episode('one', 1, DateTime(2026, 3, 5, 20)),
    _episode('one', 2, DateTime(2026, 3, 5, 21)),
    _episode('one', 3, DateTime(2026, 3, 5, 22)),
    _episode('two', 1, DateTime(2026, 4, 1, 22)),
  ];
  const genresOf = {
    'one': ['Comedy'],
    'two': ['Drama'],
  };

  test('adds up films and episodes, a show counted once', () {
    final all = WatchSummary.of(items, genresOf: genresOf);
    expect(all.time, const Duration(minutes: 400));
    expect((all.movies, all.episodes, all.watched), (2, 4, 6));
    expect(all.titles, 4);
    expect(all.topShow, (id: 'one', name: 'Show one', episodes: 3));
    expect(all.first!.id, 'old');
  });

  test('a year holds only what was watched in it', () {
    final year = WatchSummary.of(items, genresOf: genresOf, year: 2026);
    expect(year.watched, 5);
    expect(year.first!.id, 'a');
    expect(year.longestDay, (
      day: DateTime(2026, 3, 5),
      time: const Duration(minutes: 150),
    ));
    expect(year.busiestMonth, 3);
    expect(WatchSummary.of(items, year: 2020).isEmpty, isTrue);
  });

  test('genres share a title and add up to one', () {
    final all = WatchSummary.of(items, genresOf: genresOf);
    expect(all.genres.map((genre) => genre.name), ['Comedy', 'Drama', 'Crime']);
    // Three of six, then one and a half and a share of one, then half.
    expect(all.genres[0].share, closeTo(3 / 6, 1e-9));
    expect(all.genres[1].share, closeTo(2.5 / 6, 1e-9));
    expect(all.genres[2].share, closeTo(0.5 / 6, 1e-9));
  });

  test('nothing watched has nothing to say', () {
    final none = WatchSummary.of(const []);
    expect(none.isEmpty, isTrue);
    expect(none.genres, isEmpty);
    expect(none.topShow, isNull);
    expect(none.longestDay, isNull);
  });
}
