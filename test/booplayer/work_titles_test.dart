import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/work_titles.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Wikidata implements HttpClientAdapter {
  final List<Uri> asked = [];
  bool down = false;
  final labels = <String, (String?, String?)>{
    'tt1': ('صراع العروش (مسلسل)', 'Game of Thrones'),
    'tt2': ('Dune', 'Dune'),
    'tt3': ('هجوم العمالقة', 'Attack on Titan (TV series)'),
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked.add(options.uri);
    if (down) return ResponseBody.fromString('busy', 429);
    final query = options.uri.queryParameters['query']!;
    return ResponseBody.fromString(
      jsonEncode({
        'results': {
          'bindings': [
            for (final MapEntry(:key, value: (ar, en)) in labels.entries)
              if (query.contains('"$key"'))
                {
                  'i': {'value': key},
                  if (ar != null) 'a': {'value': ar},
                  if (en != null) 'e': {'value': en},
                },
          ],
        },
      }),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/sparql-results+json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

AggregatedItem _work(
  String name, {
  String? original,
  String? imdb,
  String type = 'Movie',
  String id = 'x',
}) => AggregatedItem(
  id: id,
  serverId: 's',
  rawData: {
    'Id': id,
    'Name': name,
    'Type': type,
    'OriginalTitle': ?original,
    'ProviderIds': {'Imdb': ?imdb},
  },
);

/// Waits for everything that was asked to be answered and kept.
Future<void> _settle() async {
  do {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  } while (WorkTitles.instance.busy);
}

void main() {
  final titles = WorkTitles.instance;
  late _Wikidata wikidata;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    wikidata = _Wikidata();
    titles
      ..reset()
      ..active = true
      ..dio.httpClientAdapter = wikidata;
  });
  tearDownAll(titles.reset);

  test('off, a title in its own language is left alone and not asked about', () async {
    expect(_work('Game of Thrones', imdb: 'tt1').name, 'Game of Thrones');
    await _settle();
    expect(wikidata.asked, isEmpty);
  });

  test('on, titles get their Arabic names in one question', () async {
    await titles.setArabic(true);
    var told = 0;
    void onTold() => told++;
    titles.addListener(onTold);
    addTearDown(() => titles.removeListener(onTold));
    final show = _work('Game of Thrones', imdb: 'tt1', type: 'Series');
    final film = _work('Dune', imdb: 'tt2');
    expect((show.name, film.name), ('Game of Thrones', 'Dune'));
    await _settle();
    expect(wikidata.asked, hasLength(1));
    expect(told, 1);
    expect(show.name, 'صراع العروش', reason: 'without what the label adds');
    expect(film.name, 'Dune', reason: 'its Arabic label is not in Arabic');
    await _settle();
    expect(wikidata.asked, hasLength(1), reason: 'known not to have one');
  });

  test('off, one filed in Arabic gets its own name back', () async {
    expect(_work('الكثيب', original: 'Dune').name, 'Dune');
    // Its own name is in letters few here read.
    final anime = _work('هجوم العمالقة', original: '進撃の巨人', imdb: 'tt3');
    expect(anime.name, 'هجوم العمالقة');
    await _settle();
    expect(anime.name, 'Attack on Titan');
  });

  test('an Arabic work is Arabic either way', () async {
    final film = _work('Theeb', original: 'ذيب', imdb: 'tt9');
    expect(film.name, 'Theeb');
    expect(_work('ذيب', original: 'ذيب').name, 'ذيب');
    await titles.setArabic(true);
    expect(film.name, 'ذيب');
    await _settle();
    expect(wikidata.asked, isEmpty);
  });

  test('an episode shows its show by the same name', () async {
    final asked = <(String, List<String>)>[];
    titles.readShows = (server, ids) async {
      asked.add((server, ids));
      return [
        _work('Game of Thrones', imdb: 'tt1', type: 'Series', id: 'got').rawData,
      ];
    };
    await titles.setArabic(true);
    final episode = AggregatedItem(
      id: 'e',
      serverId: 's',
      rawData: const {
        'Id': 'e',
        'Name': 'Winter Is Coming',
        'Type': 'Episode',
        'SeriesId': 'got',
        'SeriesName': 'Game of Thrones',
      },
    );
    expect(episode.seriesName, 'Game of Thrones');
    await _settle();
    expect(episode.seriesName, 'صراع العروش');
    expect(episode.name, 'Winter Is Coming');
    expect(asked.single.$2, ['got']);
  });

  test('libraries and collections keep their names', () async {
    await titles.setArabic(true);
    for (final type in ['CollectionFolder', 'BoxSet', 'Person', 'Playlist']) {
      expect(_work('Movies', type: type, imdb: 'tt1').name, 'Movies');
    }
    await _settle();
    expect(wikidata.asked, isEmpty);
  });

  test('names and the switch are kept', () async {
    await titles.setArabic(true);
    _work('Game of Thrones', imdb: 'tt1').name;
    await _settle();
    titles.reset();
    titles.active = true;
    await titles.load();
    expect(titles.arabic, isTrue);
    expect(_work('Game of Thrones', imdb: 'tt1').name, 'صراع العروش');
  });

  test('no answer leaves the names and asks again later', () async {
    wikidata.down = true;
    await titles.setArabic(true);
    final show = _work('Game of Thrones', imdb: 'tt1');
    show.name;
    await _settle();
    expect(show.name, 'Game of Thrones');
    wikidata.down = false;
    show.name;
    await _settle();
    await _settle();
    expect(show.name, 'صراع العروش');
  });

  test('asks with public ids only', () async {
    await titles.setArabic(true);
    _work('Private Home Video', imdb: 'tt1').name;
    await _settle();
    final uri = wikidata.asked.single.toString();
    expect(uri, isNot(contains('Private')));
    expect(wikidata.asked.single.host, 'query.wikidata.org');
  });
}
