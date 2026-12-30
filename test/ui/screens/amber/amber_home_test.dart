import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/models/home_row.dart';
import 'package:moonfin/ui/screens/amber/amber_genre_look.dart';
import 'package:moonfin/ui/screens/amber/amber_home.dart';
import 'package:moonfin/ui/widgets/amber/amber_cards.dart';

AggregatedItem _item(String id, {String type = 'Movie', Map<String, dynamic>? more}) =>
    AggregatedItem(
      id: id,
      serverId: 's',
      rawData: {
        'Type': type,
        'Name': id,
        'BackdropImageTags': ['b'],
        ...?more,
      },
    );

HomeRow _row(String id, HomeRowType type, List<AggregatedItem> items) =>
    HomeRow(id: id, title: id, rowType: type, items: items);

void main() {
  group('the titles at the top', () {
    test('take turns between libraries', () {
      final rows = [
        _row('resume', HomeRowType.resume, [_item('half')]),
        _row('a', HomeRowType.latestMedia, [_item('a1'), _item('a2')]),
        _row('b', HomeRowType.latestMedia, [_item('b1')]),
      ];
      expect([for (final i in amberHeroItems(rows)) i.id], ['a1', 'b1', 'a2']);
      expect(amberHeroItems(rows, limit: 2), hasLength(2));
    });

    test('show a series once and skip what has no picture', () {
      final rows = [
        _row('a', HomeRowType.latestMedia, [
          _item('e1', type: 'Episode', more: {'SeriesId': 'show'}),
          _item('e2', type: 'Episode', more: {'SeriesId': 'show'}),
          _item('album', type: 'MusicAlbum'),
          _item('bare', more: {'BackdropImageTags': <String>[]}),
          _item('film'),
        ]),
      ];
      expect([for (final i in amberHeroItems(rows)) i.id], ['e1', 'film']);
    });

    test('fall back on Continue Watching in a library with nothing new', () {
      final rows = [
        _row('resume', HomeRowType.resume, [_item('half')]),
        _row('a', HomeRowType.latestMedia, const []),
      ];
      expect([for (final i in amberHeroItems(rows)) i.id], ['half']);
      expect(amberHeroItems(const []), isEmpty);
    });
  });

  test('progress shows on films and episodes, never on a whole show', () {
    AggregatedItem watched(String type, double percent) => _item(
      'x',
      type: type,
      more: {
        'UserData': {'PlayedPercentage': percent},
      },
    );
    expect(amberProgress(watched('Movie', 40)), closeTo(0.4, 1e-9));
    expect(amberProgress(watched('Movie', 0)), isNull);
    expect(amberProgress(watched('Series', 40)), isNull);
  });

  test('genres find their icon in English and Arabic', () {
    expect(genreLook('Action'), genreLook('أكشن'));
    expect(genreLook('Science Fiction'), genreLook('خيال علمي'));
    // Not fantasy, whose Arabic name is part of it.
    expect(genreLook('خيال علمي'), isNot(genreLook('خيال')));
    expect(genreLook('Animation'), isNot(genreLook('Action')));
    expect(genreLook('Something else'), isNull);
  });
}
