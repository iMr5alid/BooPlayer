import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/home_layout.dart';
import 'package:moonfin/booplayer/personal_marks.dart';
import 'package:moonfin/booplayer/trending_titles.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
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
        if (types.contains('BoxSet')) {
          return Future.value(<String, dynamic>{
            'Items': [
              {
                'Id': 'c1',
                'Name': 'Trilogy',
                'ServerId': 's',
                'Type': 'BoxSet',
                'ChildCount': 3,
              },
            ],
          });
        }
        if (filters.contains('IsPlayed')) {
          return Future.value(<String, dynamic>{
            'Items': [
              if (watched != null)
                film(int.parse(watched!.substring(1)), played: true),
            ],
          });
        }
        final ids = args[#anyProviderIdEquals] as String?;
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
  Future<List<String>> load(TrendingList list, {bool refresh = false}) async =>
      list.type == 'movie'
      ? ['tt9', 'tt404', 'tt3', 'tt7', 'tt1']
      : ['tt500'];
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
    vm.refreshIfNewDay();
    expect(items.asked, hasLength(before));
    now = now.add(const Duration(days: 1));
    vm.refreshIfNewDay();
    await pumpEventQueue();
    expect(items.asked.length, greaterThan(before));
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
    final titles = await vm.titlesOf(tiles.last);
    expect(titles.every((item) => int.parse(item.id.substring(1)).isOdd), isTrue);
  });

  test('collections say how many titles are in them', () async {
    final vm = home();
    await vm.load();
    final tile = vm.shelf(HomeSection.collections)!.tiles.single;
    expect((tile.name, tile.count, tile.collection!.id), ('Trilogy', 3, 'c1'));
  });

  test('a hidden row is not asked for until it is shown', () async {
    await HomeLayout.instance.setShown(HomeSection.collections, false);
    final vm = home();
    await vm.load();
    bool askedForSets() => items.asked.any(
      (args) => (args[#includeItemTypes] as List).contains('BoxSet'),
    );
    expect(askedForSets(), isFalse);
    await HomeLayout.instance.setShown(HomeSection.collections, true);
    await pumpEventQueue();
    expect(askedForSets(), isTrue);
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
