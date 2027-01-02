import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/services/other_copy.dart';
import 'package:server_core/server_core.dart';

Map<String, dynamic> _file(
  String id, {
  String codec = 'hevc',
  int width = 3840,
  int height = 2160,
  String range = 'SDR',
  int bits = 10,
  int bitrate = 60000000,
}) => {
  'Id': id,
  'Bitrate': bitrate,
  'MediaStreams': [
    {
      'Type': 'Video',
      'Codec': codec,
      'Width': width,
      'Height': height,
      'VideoRange': range,
      'BitDepth': bits,
    },
    {'Type': 'Audio', 'Codec': 'truehd'},
  ],
};

Map<String, dynamic> _fullHd(String id, {int bitrate = 8000000}) => _file(
  id,
  codec: 'h264',
  width: 1920,
  height: 1080,
  bits: 8,
  bitrate: bitrate,
);

List<Map<String, dynamic>> _streamsOf(Map<String, dynamic> file) =>
    (file['MediaStreams'] as List).cast<Map<String, dynamic>>();

class _Items extends Fake implements ItemsApi {
  final Map<String, Map<String, dynamic>> all;
  final asked = <String>[];

  /// A server that knows nothing of the question gives back anything it has.
  bool deaf = false;

  _Items(List<Map<String, dynamic>> items)
    : all = {for (final item in items) item['Id'] as String: item};

  @override
  Future<Map<String, dynamic>> getItem(
    String itemId, {
    String? mediaSourceId,
    String? fields,
  }) async => all[itemId]!;

  @override
  dynamic noSuchMethod(Invocation call) {
    final named = call.namedArguments;
    if (call.memberName == #getItems) {
      final ids = named[#anyProviderIdEquals] as String?;
      final types = named[#includeItemTypes] as List<String>;
      if (named[#searchTerm] case final String words) {
        asked.add(words);
        return Future<Map<String, dynamic>>.value({
          'Items': [
            for (final item in all.values)
              if (types.contains(item['Type']) &&
                  '${item['Name']}'.startsWith(words) &&
                  (named[#years] as List<int>).contains(item['ProductionYear']))
                item,
          ],
        });
      }
      asked.add('$ids');
      final wanted = ids!.split(',').toSet();
      return Future<Map<String, dynamic>>.value({
        'Items': [
          for (final item in all.values)
            if (types.contains(item['Type']) &&
                (deaf ||
                    (item['ProviderIds'] as Map? ?? const {}).entries.any(
                      (id) => wanted.contains(
                        '${id.key}.${id.value}'.toLowerCase(),
                      ),
                    )))
              item,
        ],
      });
    }
    if (call.memberName == #getSeasons) {
      return Future<Map<String, dynamic>>.value({
        'Items': [
          for (final item in all.values)
            if (item['Type'] == 'Season' &&
                item['SeriesId'] == call.positionalArguments.first)
              item,
        ],
      });
    }
    if (call.memberName == #getEpisodes) {
      return Future<Map<String, dynamic>>.value({
        'Items': [
          for (final item in all.values)
            if (item['Type'] == 'Episode' &&
                item['SeasonId'] == named[#seasonId])
              // A list doesn't say what files there are.
              {...item}..remove('MediaSources'),
        ],
      });
    }
    return super.noSuchMethod(call);
  }
}

class _Client extends Fake implements MediaServerClient {
  @override
  final _Items itemsApi;

  _Client(this.itemsApi);
}

void main() {
  const dolby = {'videorangetypenotsupported'};
  final fourK = _file('4k', range: 'DolbyVision');

  Future<OtherCopy?> find(
    List<Map<String, dynamic>> items, {
    Set<String> reasons = dolby,
    bool deaf = false,
  }) => findOtherCopy(
    _Client(_Items(items)..deaf = deaf),
    AggregatedItem(id: 'it', serverId: 's', rawData: items.first),
    refusedSourceId: '4k',
    refused: _streamsOf(fourK),
    reasons: reasons,
  );

  Map<String, dynamic> film(
    String id,
    List<Map<String, dynamic>> files, {
    String tmdb = '10',
  }) => {
    'Id': id,
    'Type': 'Movie',
    'ProviderIds': {'Tmdb': tmdb},
    'MediaSources': files,
  };

  group('what can stand in', () {
    bool fits(Map<String, dynamic> file, Set<String> reasons) =>
        canStandIn(file, refused: _streamsOf(fourK), reasons: reasons);

    test('has none of what was turned down', () {
      expect(fits(_fullHd('a'), dolby), isTrue);
      expect(fits(_file('a', range: 'HDR10'), dolby), isFalse);
      expect(fits(_file('a'), {'videocodecnotsupported'}), isFalse);
      expect(fits(_fullHd('a'), {'videocodecnotsupported'}), isTrue);
      expect(fits(_file('a'), {'videoresolutionnotsupported'}), isFalse);
      expect(fits(_fullHd('a'), {'videoresolutionnotsupported'}), isTrue);
      expect(fits(_file('a', bits: 8), {'videobitdepthnotsupported'}), isTrue);
    });

    test('has to free of every one of them', () {
      expect(
        fits(_file('a', codec: 'h264', range: 'HDR10'), {
          ...dolby,
          'videocodecnotsupported',
        }),
        isFalse,
      );
    });

    test('isn\'t a file with no picture', () {
      expect(fits({'Id': 'a', 'MediaStreams': const []}, dolby), isFalse);
    });
  });

  test('another file of the same title, the best there is', () async {
    final copy = await find([
      film('it', [
        fourK,
        _fullHd('small', bitrate: 4000000),
        _fullHd('good', bitrate: 12000000),
        _file('hdr', range: 'HDR10'),
      ]),
    ]);
    expect(copy?.item.id, 'it');
    expect(copy?.sourceId, 'good');
    expect(copy?.quality, 'Full HD');
  });

  test('the same title in another library', () async {
    final copy = await find([
      film('it', [fourK]),
      film('there', [_fullHd('fhd')]),
    ]);
    expect(copy?.item.id, 'there');
    expect(copy?.item.serverId, 's');
  });

  test('nothing, rather than another title', () async {
    final items = [
      film('it', [fourK]),
      film('other', [_fullHd('fhd')], tmdb: '99'),
    ];
    expect(await find(items), isNull);
    expect(await find(items, deaf: true), isNull);
  });

  test('the same episode of the show in another library', () async {
    Map<String, dynamic> show(String id) => {
      'Id': id,
      'Type': 'Series',
      'ProviderIds': {'Tvdb': '7'},
    };
    Map<String, dynamic> episode(
      String id,
      String series,
      int at,
      Map<String, dynamic> file,
    ) => {
      'Id': id,
      'Type': 'Episode',
      'SeriesId': series,
      'SeasonId': 'season-$series',
      'ParentIndexNumber': 2,
      'IndexNumber': at,
      'MediaSources': [file],
    };
    final copy = await find([
      episode('it', 'a', 5, fourK),
      show('a'),
      show('b'),
      {'Id': 'season-b', 'Type': 'Season', 'SeriesId': 'b', 'IndexNumber': 2},
      episode('b4', 'b', 4, _fullHd('four')),
      episode('b5', 'b', 5, _fullHd('five')),
    ]);
    expect(copy?.item.id, 'b5');
    expect(copy?.sourceId, 'five');
  });

  group('the versions of a title', () {
    Future<List<(String, String?, String)>> versions(
      List<Map<String, dynamic>> items, {
      String? current,
      bool deaf = false,
    }) async => [
      for (final version in await findVersions(
        _Client(_Items(items)..deaf = deaf),
        AggregatedItem(id: 'it', serverId: 's', rawData: items.first),
        current: current,
      ))
        (version.item.id, version.sourceId, version.name),
    ];

    test('are its files and the ones in another library', () async {
      expect(
        await versions([
          film('it', [_fullHd('fhd')]),
          film('there', [_file('4k', range: 'HDR10')]),
        ]),
        [('there', '4k', '4K'), ('it', 'fhd', 'FHD')],
      );
      expect(
        await versions([
          film('it', [_fullHd('fhd'), fourK]),
        ]),
        [('it', '4k', '4K'), ('it', 'fhd', 'FHD')],
      );
    });

    test('are none for a title there in one', () async {
      expect(
        await versions([
          film('it', [_fullHd('a'), _fullHd('b')]),
          film('there', [_fullHd('c')]),
          film('other', [fourK], tmdb: '99'),
        ], deaf: true),
        isEmpty,
      );
    });

    test('leave out a copy as good as the one that is open', () async {
      expect(
        await versions([
          film('it', [_fullHd('a'), _fullHd('b')]),
          film('there', [_fullHd('c'), fourK]),
        ], current: 'b'),
        [('there', '4k', '4K'), ('it', 'b', 'FHD')],
      );
    });

    test('are known by name and year where the numbers do not help', () async {
      Map<String, dynamic> named(
        String id,
        String name,
        Map<String, dynamic> file, {
        Map<String, String> ids = const {},
        int year = 2019,
      }) => {
        'Id': id,
        'Type': 'Movie',
        'Name': name,
        'ProductionYear': year,
        'ProviderIds': ids,
        'MediaSources': [file],
      };
      final it = named('it', 'The Film', _fullHd('fhd'), ids: {'Imdb': 'tt1'});
      const both = [('there', '4k', '4K'), ('it', 'fhd', 'FHD')];
      expect(await versions([it, named('there', 'The Film', fourK)]), both);
      expect(
        await versions([
          it,
          named('there', 'The Film (4K)', fourK, ids: {'Tmdb': '5'}),
        ]),
        both,
      );
      for (final another in [
        named('there', 'The Film', fourK, ids: {'Imdb': 'tt2'}),
        named('there', 'The Film', fourK, year: 1981),
        named('there', 'The Film Returns', fourK),
      ]) {
        expect(await versions([it, another]), isEmpty);
      }
    });

    test('say how two in 4K differ', () async {
      final found = await versions([
        film('it', [fourK, _file('hdr', range: 'HDR10'), _fullHd('fhd')]),
      ]);
      expect(found, hasLength(3));
      expect({for (final (_, _, name) in found) name}, hasLength(3));
      expect(found.last.$3, 'FHD');
      expect(found.first.$3, startsWith('4K '));
    });
  });
}
