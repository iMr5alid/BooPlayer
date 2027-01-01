import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/arabic_art.dart';
import 'package:moonfin/booplayer/artwork_choices.dart';
import 'package:moonfin/booplayer/tmdb.dart';
import 'package:moonfin/booplayer/work_titles.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/ui/widgets/amber/amber_cards.dart';
import 'package:server_emby/server_emby.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Answers the way TMDB does, English words included where it has no others.
class _Tmdb implements HttpClientAdapter {
  final List<Uri> asked = [];
  bool down = false;
  Duration takes = Duration.zero;

  Iterable<String> get paths => asked.map(
    (uri) => '${uri.path.substring(3)} ${uri.queryParameters['language'] ?? ''}'
        .trim(),
  );

  Object? _answer(Uri uri) {
    final arabic = uri.queryParameters['language'] == 'ar-SA';
    return switch (uri.path) {
      '/3/movie/1' => {
        'title': arabic ? 'كثيب' : 'Dune',
        'overview': arabic ? 'عن صحراء بعيدة' : 'About a far desert',
        'images': {
          'posters': [
            {'file_path': '/vector.svg', 'iso_639_1': 'ar'},
            {'file_path': '/dune-en.jpg', 'iso_639_1': 'en'},
            {'file_path': '/dune-ar.jpg', 'iso_639_1': 'ar'},
          ],
          'logos': <Object>[],
        },
      },
      // Nobody wrote of it in Arabic.
      '/3/movie/2' => {
        'title': 'Sintel',
        'overview': 'A girl and her dragon',
        'images': {'posters': <Object>[], 'logos': <Object>[]},
      },
      '/3/tv/7' => {
        'name': arabic ? 'صراع العروش' : 'Game of Thrones',
        'overview': arabic ? 'عن سبع ممالك' : 'About seven kingdoms',
        'images': {
          'posters': [
            {'file_path': '/got-ar.jpg', 'iso_639_1': 'ar'},
          ],
          'logos': <Object>[],
        },
      },
      '/3/find/tt7' => {
        'movie_results': <Object>[],
        'tv_results': [
          {'id': 7},
        ],
      },
      '/3/tv/7/season/2' => {
        'episodes': [
          {
            'episode_number': 1,
            'name': arabic ? 'الشمال يتذكر' : 'The North Remembers',
            'overview': arabic ? 'عن ملوك كثيرين' : 'About many kings',
          },
          {
            'episode_number': 2,
            'name': arabic ? 'الحلقة 2' : 'Episode 2',
            'overview': '',
          },
        ],
      },
      '/3/movie/1/credits' => {
        'cast': [
          {
            'original_name': 'Zendaya',
            'name': arabic ? 'زيندايا' : 'Zendaya',
          },
          {'original_name': 'Sharon Duncan', 'name': 'Sharon Duncan'},
        ],
      },
      '/3/search/multi' => {
        'results': [
          {'id': 1, 'media_type': 'movie'},
          {'id': 9, 'media_type': 'person'},
          {'id': 7, 'media_type': 'tv'},
        ],
      },
      _ => null,
    };
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked.add(options.uri);
    await Future<void>.delayed(takes);
    if (down) return ResponseBody.fromString('busy', 503);
    final answer = _answer(options.uri);
    return ResponseBody.fromString(
      jsonEncode(answer ?? {'status_message': 'none'}),
      answer == null ? 404 : 200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

AggregatedItem _item(
  String id, {
  String type = 'Movie',
  String name = 'Dune',
  String? overview = 'About a desert',
  Map<String, Object?> more = const {},
}) => AggregatedItem(
  id: id,
  serverId: 's',
  rawData: {
    'Id': id,
    'Name': name,
    'Type': type,
    'Overview': ?overview,
    ...more,
  },
);

const _dune = {
  'ProviderIds': {'Tmdb': '1'},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final tmdb = Tmdb.instance;
  final titles = WorkTitles.instance;
  final art = ArabicArt.instance;
  final api = EmbyImageApi(() => 'https://media.example');
  late _Tmdb source;
  var told = 0;
  void count() => told++;

  Future<void> settle() async {
    do {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    } while (tmdb.busy || titles.busy);
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    source = _Tmdb();
    told = 0;
    art.reset();
    ArtworkChoices.instance.reset();
    titles
      ..reset()
      ..active = true;
    tmdb
      ..reset()
      ..key = 'k'
      ..active = true
      ..languageOf = (() => 'ar')
      ..dio.httpClientAdapter = source
      ..addListener(count);
  });
  tearDown(() => tmdb.removeListener(count));
  tearDownAll(() {
    tmdb.reset();
    titles.reset();
    art.reset();
    ArtworkChoices.instance.reset();
  });

  group('what a title is about', () {
    test('is in the language of the app, and empty on the way there', () async {
      final item = _item('a', more: _dune);
      expect(item.overview, '');
      await settle();
      expect(item.overview, 'عن صحراء بعيدة');
      expect(told, 1);
      expect(source.paths, ['movie/1 ar-SA']);
      expect(item.name, 'Dune', reason: 'names have a switch of their own');
    });

    test('is left alone where the server has it in that language', () async {
      expect(
        _item('a', overview: 'عن صحراء', more: _dune).overview,
        'عن صحراء',
      );
      tmdb.languageOf = () => 'en';
      expect(_item('a', more: _dune).overview, 'About a desert');
      // French has the letters English has.
      tmdb.languageOf = () => 'fr';
      expect(
        _item('a', overview: 'عن صحراء', more: _dune).overview,
        'عن صحراء',
      );
      await settle();
      expect(source.asked, isEmpty);
    });

    test('comes in English on a server kept in Arabic', () async {
      tmdb.languageOf = () => 'en';
      final item = _item('a', overview: 'عن صحراء', more: _dune);
      expect(item.overview, '');
      await settle();
      expect(item.overview, 'About a far desert');
    });

    test("stays the server's where nobody translated it", () async {
      final item = _item(
        'b',
        overview: 'A dragon',
        more: {
          'ProviderIds': {'Tmdb': '2'},
        },
      );
      expect(item.overview, '');
      await settle();
      expect(item.overview, 'A dragon');
    });

    test('is not waited for longer than a moment', () async {
      source.takes = Tmdb.patience + const Duration(milliseconds: 600);
      final item = _item('a', more: _dune);
      expect(item.overview, '');
      await Future<void>.delayed(
        Tmdb.patience + const Duration(milliseconds: 300),
      );
      expect(item.overview, 'About a desert');
      expect(told, 1);
      await settle();
      expect(item.overview, 'عن صحراء بعيدة');
    });

    test('is the one of the server as soon as TMDB fails', () async {
      source.down = true;
      final item = _item('a', more: _dune);
      expect(item.overview, '');
      await settle();
      expect(item.overview, 'About a desert');
      await settle();
      expect(source.asked, hasLength(1), reason: 'not asked over and over');
    });

    test('needs an id, a key and our own interface', () async {
      expect(_item('a').overview, 'About a desert');
      tmdb.active = false;
      expect(_item('a', more: _dune).overview, 'About a desert');
      tmdb
        ..active = true
        ..key = '';
      expect(_item('a', more: _dune).overview, 'About a desert');
      await settle();
      expect(source.asked, isEmpty);
    });

    test('is found by an IMDb id as well, and asked about once', () async {
      final show = _item(
        'g',
        type: 'Series',
        more: {
          'ProviderIds': {'IMDB': 'tt7'},
        },
      );
      for (var i = 0; i < 3; i++) {
        expect(show.overview, '');
      }
      await settle();
      expect(show.overview, 'عن سبع ممالك');
      expect(source.paths, ['find/tt7', 'tv/7 ar-SA']);
    });
  });

  group('an episode', () {
    AggregatedItem episode(int number, {String name = 'One'}) => _item(
      'e$number',
      type: 'Episode',
      name: name,
      overview: 'About kings',
      more: {
        'SeriesId': 'g',
        'SeriesName': 'Game of Thrones',
        'ParentIndexNumber': 2,
        'IndexNumber': number,
        'ImageTags': const {'Primary': 'still'},
        'SeriesPrimaryImageTag': 'tag',
      },
    );

    setUp(() {
      titles.readShows = (server, ids) async => [
        {
          'Id': 'g',
          'Name': 'Game of Thrones',
          'Type': 'Series',
          'ProviderIds': {'Tmdb': '7'},
        },
      ];
    });

    test('is told of by its season, with one question for all of it', () async {
      // The show has to be read first.
      expect(episode(1).overview, 'About kings');
      await settle();
      expect(episode(1).overview, '');
      expect(episode(2).overview, '');
      await settle();
      expect(episode(1).overview, 'عن ملوك كثيرين');
      expect(episode(2).overview, 'About kings');
      expect(source.paths, ['tv/7/season/2 ar-SA']);
      expect(episode(1).name, 'One');
    });

    test('has its Arabic name for who asked for them', () async {
      await titles.setArabic(true);
      expect(episode(1).name, 'One');
      await settle();
      episode(1).name;
      await settle();
      expect(episode(1).name, 'الشمال يتذكر');
      expect(
        episode(2, name: 'Two').name,
        'Two',
        reason: '"Episode 2" is none',
      );
      episode(1).seriesName;
      await settle();
      expect(episode(1).seriesName, 'صراع العروش');
      // Its picture is its show's.
      await ArtworkChoices.instance.load();
      amberPosterUrl(episode(1), api);
      await settle();
      expect(
        amberPosterUrl(episode(1), api),
        'https://image.tmdb.org/t/p/w500/got-ar.jpg',
      );
    });
  });

  group('with Arabic titles on', () {
    setUp(() => titles.setArabic(true));

    test('the name and the poster come from one question', () async {
      await ArtworkChoices.instance.load();
      final item = _item(
        'a',
        more: {
          ..._dune,
          'ImageTags': const {'Primary': 'tag'},
        },
      );
      expect(item.name, 'Dune');
      expect(amberPosterUrl(item, api), contains('media.example'));
      await settle();
      expect(item.name, 'كثيب');
      expect(
        amberPosterUrl(item, api, width: 300),
        'https://image.tmdb.org/t/p/w300/dune-ar.jpg',
      );
      expect(source.paths, ['movie/1 ar-SA']);
    });

    test('who is in it goes by their Arabic names, where they have one', () async {
      final dune = _item('a', more: _dune);
      expect(dune.personName('Zendaya'), 'Zendaya');
      await settle();
      expect(dune.personName('Zendaya'), 'زيندايا');
      expect(dune.personName('Sharon Duncan'), 'Sharon Duncan');
      expect(source.paths.where((path) => path.contains('credits')), [
        'movie/1/credits ar-SA',
      ]);
      await titles.setArabic(false);
      expect(dune.personName('Zendaya'), 'Zendaya');
    });

    test('a poster drawn before its title was known comes after all', () async {
      await ArtworkChoices.instance.load();
      expect(api.getPrimaryImageUrl('a', tag: 't'), contains('media.example'));
      _item('a', more: _dune).name;
      await settle();
      expect(
        api.getPrimaryImageUrl('a', maxWidth: 300, tag: 't'),
        contains('dune-ar.jpg'),
      );
    });
  });

  test('Arabic words find titles by their numbers', () async {
    final found = await tmdb.numbersFor('كثيب');
    expect(found.movies, ['1']);
    expect(found.series, ['7']);
    source.asked.clear();
    expect((await tmdb.numbersFor('Dune')).movies, isEmpty);
    expect(source.asked, isEmpty);
  });
}
