import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/film_series.dart';
import 'package:moonfin/booplayer/home_layout.dart';
import 'package:moonfin/booplayer/personal_marks.dart';
import 'package:moonfin/booplayer/trending_titles.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/services/user_data_sync.dart';
import 'package:moonfin/data/viewmodels/amber_home_view_model.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A server with thirty films, m0 to m29, the even ones from Netflix and the
/// odd ones from HBO, and every third a comedy.
class _Items extends Fake implements ItemsApi {
  final List<Map<Symbol, dynamic>> asked = [];
  String? watched;
  bool fails = false;
  Set<String> brokenSeeds = {};
  int similarCalls = 0;

  static Map<String, dynamic> film(int n, {bool played = false}) => {
    'Id': 'm$n',
    'Name': 'Film $n',
    'ServerId': 's',
    'Type': 'Movie',
    'BackdropImageTags': ['b'],
    'Genres': [n % 3 == 0 ? 'Comedy' : 'Drama'],
    'ProviderIds': {'Imdb': 'tt$n'},
    'UserData': {'Played': played},
  };

  /// Five Rambo films, one without a picture, and three of The Matrix.
  static final series = {
    for (final (index, id) in const [
      'tt0083944',
      'tt0089880',
      'tt0095956',
      'tt0462499',
      'tt1206885',
      'tt0133093',
      'tt0234215',
      'tt0242653',
    ].indexed)
      'imdb.$id': {
        'Id': id,
        'Name': id,
        'ServerId': 's',
        'Type': 'Movie',
        'BackdropImageTags': [if (index != 4) 'b'],
        'ProviderIds': {'Imdb': id},
      },
  };

  static bool _is(int n, List<String>? genres, List<String>? studios) =>
      (genres == null || genres.contains(n % 3 == 0 ? 'Comedy' : 'Drama')) &&
      (studios == null || studios.contains(n.isEven ? 'Netflix' : 'HBO'));

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final args = invocation.namedArguments;
    if (fails) return Future<Map<String, dynamic>>.error(Exception('offline'));
    switch (invocation.memberName) {
      case #getGenres:
        return Future.value(<String, dynamic>{
          'Items': [
            {'Name': 'Comedy'},
            {'Name': 'Drama'},
          ],
        });
      case #getSimilarItems:
        similarCalls++;
        final id = invocation.positionalArguments.single as String;
        if (brokenSeeds.contains(id)) {
          return Future<Map<String, dynamic>>.error(Exception('gone'));
        }
        return Future.value(<String, dynamic>{
          'Items': [
            film(int.parse(id.substring(1))),
            film(20, played: true),
            for (var n = 21; n < 30; n++) film(n),
          ],
        });
      case #getItems:
        asked.add(args);
        final types = args[#includeItemTypes] as List<String>;
        final filters = args[#filters] as List<String>? ?? const [];
        if (filters.contains('IsPlayed')) {
          return Future.value(<String, dynamic>{
            'Items': [
              if (watched != null)
                film(int.parse(watched!.substring(1)), played: true),
            ],
          });
        }
        final ids = args[#anyProviderIdEquals] as String?;
        if (ids != null && ids.split(',').any(_Items.series.containsKey)) {
          final wanted = ids.split(',').toSet();
          return Future.value(<String, dynamic>{
            'Items': [
              // Any order, with one nobody asked for.
              for (final MapEntry(:key, :value)
                  in series.entries.toList().reversed)
                if (wanted.contains(key)) value,
              film(0),
            ],
          });
        }
        final all = [
          for (var n = 0; n < 30; n++)
            if (_is(
                  n,
                  args[#genres] as List<String>?,
                  args[#studios] as List<String>?,
                ) &&
                types.contains('Movie') &&
                (ids == null || ids.split(',').contains('imdb.tt$n')))
              film(n),
        ];
        final start = args[#startIndex] as int? ?? 0;
        return Future.value(<String, dynamic>{
          'TotalRecordCount': all.length,
          'Items': all.skip(start).take(args[#limit] as int).toList(),
        });
      default:
        return super.noSuchMethod(invocation);
    }
  }
}

class _Client extends Fake implements MediaServerClient {
  _Client(this.itemsApi);

  @override
  final ItemsApi itemsApi;
}

class _Trending extends Fake implements TrendingTitles {
  @override
  Future<OutsideList> load(
    TrendingList list, {
    String? genre,
    bool refresh = false,
  }) async => OutsideList(
    list.type != 'movie'
        ? ['tt500']
        : genre == 'Drama'
        ? ['tt28', 'tt404', 'tt2']
        : ['tt9', 'tt404', 'tt3', 'tt7', 'tt1'],
  );
}

void main() {
  late _Items items;
  late DateTime now;

  AmberHomeViewModel home() {
    final made = AmberHomeViewModel(
      _Client(items),
      trending: _Trending(),
      clock: () => now,
    );
    addTearDown(made.dispose);
    return made;
  }

  List<String> ids(HomeShelf? shelf) => [
    for (final item in shelf?.items ?? const <AggregatedItem>[]) item.id,
  ];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await HomeLayout.instance.reset();
    await PersonalMarks.instance.open('viewer');
    items = _Items();
    now = DateTime(2026, 12, 31, 9);
  });

  test('films of the week keep the outside order and what the server has', () async {
    final vm = home();
    expect(vm.isPending(HomeSection.topMovies), isTrue);
    await vm.load();
    expect(ids(vm.shelf(HomeSection.topMovies)), ['m9', 'm3', 'm7', 'm1']);
    expect(vm.shelf(HomeSection.topSeries), isNull, reason: 'none are here');
    expect(vm.isPending(HomeSection.topSeries), isFalse);
  });

  test('rows of the day hold still all day and change with it', () async {
    final first = home();
    await first.load();
    now = DateTime(2026, 12, 31, 23, 59);
    final sameDay = home();
    await sameDay.load();
    now = DateTime(2027, 1, 1, 0, 1);
    final nextDay = home();
    await nextDay.load();

    for (final section in [
      HomeSection.forYou,
      HomeSection.genre,
      HomeSection.platform,
    ]) {
      expect(ids(sameDay.shelf(section)), ids(first.shelf(section)));
      expect(ids(nextDay.shelf(section)), isNot(ids(first.shelf(section))));
    }
    expect(
      nextDay.shelf(HomeSection.genre)!.today!.name,
      isNot(first.shelf(HomeSection.genre)!.today!.name),
    );
    expect(
      nextDay.shelf(HomeSection.platform)!.today!.name,
      isNot(first.shelf(HomeSection.platform)!.today!.name),
    );
  });

  test('an app left open overnight fills again once', () async {
    final vm = home();
    await vm.load();
    final before = items.asked.length;
    vm.refreshIfStale();
    expect(items.asked, hasLength(before));
    now = now.add(const Duration(days: 1));
    vm.refreshIfStale();
    await pumpEventQueue();
    expect(items.asked.length, greaterThan(before));
  });

  test('an app left open for a while asks for what was added again', () async {
    final vm = home();
    await vm.load();
    now = now.add(const Duration(minutes: 20));
    final before = items.asked.length;
    vm.refreshIfStale();
    await pumpEventQueue();
    expect(items.asked, hasLength(before));
    now = now.add(const Duration(minutes: 20));
    vm.refreshIfStale();
    expect(vm.shelf(HomeSection.newMovies), isNotNull, reason: 'stays shown');
    await pumpEventQueue();
    expect(items.asked.length, greaterThan(before));
    expect(items.asked.length, lessThan(before + 8), reason: 'only those');
  });

  test('the list of the viewer follows what is saved', () async {
    await HomeLayout.instance.setShown(HomeSection.myList, true);
    addTearDown(HomeLayout.instance.reset);
    final vm = home();
    await vm.load();
    int reads() => items.asked
        .where((one) => '${one[#filters]}'.contains('IsFavorite'))
        .length;
    final before = reads();
    userDataSync.requestFavorite('m4', true);
    userDataSync.confirmFavorite('m4', true);
    userDataSync.publish('m4', {'Played': true});
    await Future<void>.delayed(const Duration(milliseconds: 2100));
    expect(reads(), before + 1);
    userDataSync.publish('m5', {'Played': true});
    await Future<void>.delayed(const Duration(milliseconds: 2100));
    expect(reads(), before + 1, reason: 'watched, not saved');
  });

  test('picks say what they are like and leave out what was seen', () async {
    items.watched = 'm5';
    final vm = home();
    await vm.load();
    final shelf = vm.shelf(HomeSection.forYou)!;
    expect(ids(shelf), isNot(contains('m5')));
    expect(ids(shelf), isNot(contains('m20')), reason: 'watched');
    expect(shelf.because['m21'], 'Film 5');
  });

  test('a title that is gone does not empty the picks', () async {
    items.watched = 'm5';
    items.brokenSeeds = {'m5'};
    final vm = home();
    await vm.load();
    expect(vm.shelf(HomeSection.forYou)!.items, isNotEmpty);
    expect(vm.shelf(HomeSection.forYou)!.because, isEmpty);
  });

  test('platforms are the ones the server has something from', () async {
    final vm = home();
    await vm.load();
    final tiles = vm.shelf(HomeSection.platforms)!.tiles;
    expect([for (final tile in tiles) tile.name], ['Netflix', 'HBO Max']);
    expect(tiles.first.count, 15);
    final titles = await vm.readerOf(tiles.last)(0);
    expect(titles.every((item) => int.parse(item.id.substring(1)).isOdd), isTrue);
  });

  test('the top turns through what is trending and here', () async {
    final vm = home();
    expect(vm.hero, isNull, reason: 'not known yet');
    await vm.load();
    expect([for (final item in vm.hero!) item.id], ['m9', 'm3', 'm7', 'm1']);
    items.fails = true;
    await vm.load(refresh: true);
    expect(vm.hero, hasLength(4), reason: 'what was up there stays');
  });

  test('a server with nothing trending leaves the top empty', () async {
    items.fails = true;
    final vm = home();
    await vm.load();
    expect(vm.hero, isEmpty);
  });

  test('series are real ones with more than three films here', () async {
    final vm = home();
    await vm.load();
    final tile = vm.shelf(HomeSection.collections)!.tiles.single;
    expect((tile.name, tile.count), ('Rambo', 5));
    // In the order they came out, behind the newest that has a picture.
    final films = await vm.readerOf(tile)(0);
    expect(films.first.id, 'tt0083944');
    expect(films.last.id, 'tt1206885');
    expect(tile.face!.id, 'tt0462499');
    expect(await vm.readerOf(tile)(5), isEmpty);
  });

  test('every known series is long enough and says each film once', () {
    for (final series in FilmSeries.known) {
      expect(series.films.length, greaterThanOrEqualTo(FilmSeries.fewest));
      expect(series.films.toSet(), hasLength(series.films.length));
      expect(series.films.every(RegExp(r'^tt\d{7,8}$').hasMatch), isTrue);
      expect(series.arabic, matches(RegExp('[\u0600-\u06FF]')));
    }
    expect({
      for (final series in FilmSeries.known) series.english,
    }, hasLength(FilmSeries.known.length));
  });

  test('a genre opens on what is watched of it, then all the rest', () async {
    final vm = home();
    final read = vm.readerOf(
      const HomeTile(name: 'Drama', face: null, isGenre: true),
    );
    final first = await read(0);
    expect([for (final item in first.take(3)) item.id], ['m28', 'm2', 'm1']);
    final all = {for (final item in first) item.id};
    expect(all, hasLength(first.length));
    expect(all, hasLength(20));
    expect(await read(first.length), isEmpty);
  });

  test('a hidden row is not asked for until it is shown', () async {
    await HomeLayout.instance.setShown(HomeSection.collections, false);
    final vm = home();
    await vm.load();
    bool askedForSeries() => items.asked.any(
      (args) => '${args[#anyProviderIdEquals]}'.contains('imdb.tt0083944'),
    );
    expect(askedForSeries(), isFalse);
    await HomeLayout.instance.setShown(HomeSection.collections, true);
    await pumpEventQueue();
    expect(askedForSeries(), isTrue);
    expect(vm.shelf(HomeSection.collections), isNotNull);
  });

  test('a refresh that fails leaves what was there', () async {
    final vm = home();
    await vm.load();
    items.fails = true;
    await vm.load(refresh: true);
    expect(vm.shelf(HomeSection.genre), isNotNull);
    expect(vm.shelf(HomeSection.platforms), isNotNull);
  });
}
