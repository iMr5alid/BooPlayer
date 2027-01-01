import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/watch_history.dart';
import 'package:moonfin/data/models/aggregated_item.dart';

AggregatedItem _episode(String show, int? season, int? number, String at) =>
    AggregatedItem(
      id: '$show-$season-$number-$at',
      serverId: 's',
      rawData: {
        'Id': '$show-$season-$number-$at',
        'Name': 'Episode',
        'Type': 'Episode',
        'SeriesId': show,
        'SeriesName': show,
        'ParentIndexNumber': ?season,
        'IndexNumber': ?number,
        'UserData': {'LastPlayedDate': at},
      },
    );

AggregatedItem _title(String id, String type, [String? at]) => AggregatedItem(
  id: id,
  serverId: 's',
  rawData: {
    'Id': id,
    'Name': id,
    'Type': type,
    if (at != null) 'UserData': {'LastPlayedDate': at},
  },
);

void main() {
  test('a season is one line, where the last of it was watched', () {
    final history = historyOf(
      [
        _episode('a', 1, 3, '2027-01-03T20:00:00Z'),
        _title('film', 'Movie', '2027-01-02T20:00:00Z'),
        _episode('a', 1, 2, '2027-01-01T20:00:00Z'),
        _episode('a', 1, 1, '2026-12-31T20:00:00Z'),
        _episode('a', 2, 1, '2026-12-30T20:00:00Z'),
      ],
      shows: {'a': _title('a', 'Series')},
    );
    expect([for (final h in history) h.title.id], ['a', 'film', 'a']);
    expect(history.first.title.type, 'Series');
    expect(history.first.season, 1);
    expect(history.first.episodes, [1, 2, 3]);
    expect(history.first.isRun, isTrue);
    expect(history.first.at!.toUtc(), DateTime.utc(2027, 1, 3, 20));
    expect(history[1].isFilm, isTrue);
    expect(history.last.season, 2);
  });

  test('episodes with one missed are counted, not named as a run', () {
    final stretch = historyOf([
      _episode('a', 1, 1, '2027-01-03T20:00:00Z'),
      _episode('a', 1, 4, '2027-01-02T20:00:00Z'),
    ]).single;
    expect(stretch.isRun, isFalse);
    expect(stretch.count, 2);
    // The show is gone from the server, so the episode stands for it.
    expect(stretch.title.seriesName, 'a');
  });

  test('episodes without a number still count', () {
    final stretch = historyOf([
      _episode('a', 1, 1, '2027-01-03T20:00:00Z'),
      _episode('a', 1, null, '2027-01-02T20:00:00Z'),
    ]).single;
    expect(stretch.count, 2);
    expect(stretch.isRun, isFalse);
  });
}
