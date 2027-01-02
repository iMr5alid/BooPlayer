import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/services/other_copy.dart';
import 'package:moonfin/ui/screens/playback/player_quality.dart';

TitleVersion _file(String name, String item, [String? source]) => TitleVersion(
  item: AggregatedItem(id: item, serverId: 's', rawData: const {}),
  sourceId: source ?? item,
  name: name,
);

/// The list as it reads, with what's on in brackets.
List<String> _read(List<PlayerQuality> list) => [
  for (final one in list)
    '${one.current ? '[${one.name}]' : one.name}'
        '${one.version != null
            ? ' file'
            : one.limitMbps != null
            ? ' ${one.limitMbps}'
            : ''}',
];

void main() {
  List<PlayerQuality> of(
    String? playing, {
    int? rate,
    int? limit,
    List<TitleVersion> versions = const [],
    String item = 'a',
  }) => playerQualities(
    playing: playing,
    itemId: item,
    sourceId: item,
    rateBps: rate,
    limitMbps: limit,
    versions: versions,
  );

  test('one file is offered as it is, and smaller', () {
    expect(_read(of('4K', rate: 60000000)), ['[4K]', 'FHD 10', 'HD 4', 'SD 2']);
    expect(_read(of('FHD', rate: 8000000)), ['[FHD]', 'HD 4', 'SD 2']);
    expect(_read(of('HD', rate: 3000000)), ['[HD]', 'SD 2']);
    expect(_read(of('SD', rate: 1000000)), ['[SD]']);
  });

  test('a file the server has is changed to, and not made', () {
    final versions = [_file('4K', 'a'), _file('FHD', 'b')];
    expect(_read(of('4K', rate: 60000000, versions: versions)), [
      '[4K]',
      'FHD file',
      'HD 4',
      'SD 2',
    ]);
    expect(_read(of('FHD', rate: 9000000, versions: versions, item: 'b')), [
      '4K file',
      '[FHD]',
      'HD 4',
      'SD 2',
    ]);
  });

  test('a file as good as one in the list stands for it', () {
    final versions = [_file('4K', 'x'), _file('FHD', 'b')];
    expect(_read(of('4K', rate: 60000000, versions: versions)), [
      '[4K]',
      'FHD file',
      'HD 4',
      'SD 2',
    ]);
  });

  test('marks what the server was asked to bring it down to', () {
    expect(_read(of('4K', rate: 60000000, limit: 4)), [
      '4K',
      'FHD 10',
      '[HD] 4',
      'SD 2',
    ]);
    // The small step offered to a slow connection is none of these.
    expect(
      _read(of('4K', rate: 60000000, limit: 40)).join(),
      isNot(contains('[')),
    );
  });

  test('a file that says nothing of its size can still be made smaller', () {
    expect(_read(of(null)), ['[]', 'HD 4', 'SD 2']);
  });

  group('an episode in another quality', () {
    AggregatedItem episode(
      String id,
      String series, {
      String type = 'Episode',
    }) => AggregatedItem(
      id: id,
      serverId: 's',
      rawData: {
        'Id': id,
        'Type': type,
        'SeriesId': series,
        'SeasonId': '$series-1',
      },
    );

    test('keeps to the show it was opened from', () {
      final shown = standIn(episode('fhd', 'small'), episode('4k', 'big'));
      expect(shown.id, 'fhd');
      expect(shown.seriesId, 'big');
      expect(shown.seasonId, 'big-1');
      expect(asListed(shown).id, '4k');
    });

    test('is the listed one again after going back', () {
      final first = episode('4k', 'big');
      final back = standIn(first, standIn(episode('fhd', 'small'), first));
      expect(back.id, '4k');
      expect(asListed(back).id, '4k');
    });

    test('a film is only itself', () {
      final film = episode('fhd', 'x', type: 'Movie');
      expect(standIn(film, episode('4k', 'x', type: 'Movie')), same(film));
      expect(asListed(film), same(film));
    });
  });
}
