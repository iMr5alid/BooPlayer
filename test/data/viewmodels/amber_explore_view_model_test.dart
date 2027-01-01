import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/trending_titles.dart';
import 'package:moonfin/data/viewmodels/amber_explore_view_model.dart';
import 'package:server_core/server_core.dart';

Map<String, dynamic> _title(
  String id, {
  bool played = false,
  String? imdb,
  double? rating,
}) => {
  'Id': id,
  'Name': id,
  'ServerId': 's',
  'Type': id.startsWith('s') ? 'Series' : 'Movie',
  'BackdropImageTags': ['b'],
  if (imdb != null) 'ProviderIds': {'Imdb': imdb},
  'CommunityRating': ?rating,
  'UserData': {'Played': played},
};

/// A server with films m1, m2… and shows s1, s2…, known by the IMDb ids
/// tt1001, tt1002… and tt2001, tt2002….
class _Items extends Fake implements ItemsApi {
  final List<Map<Symbol, dynamic>> asked = [];
  int library = 40;
  Map<String, double> ratings = {'m9': 7.4, 'm7': 9.1, 's8': 8.2};
  int matches = 40;
  bool fails = false;
  String? watched;
  Completer<void>? hold;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final args = invocation.namedArguments;
    if (invocation.memberName == #getSimilarItems) {
      return Future.value(<String, dynamic>{
        'Items': [
          _title(watched!),
          _title('m30', played: true),
          for (var i = 31; i < 36; i++) _title('m$i'),
        ],
      });
    }
    if (invocation.memberName != #getItems) {
      return super.noSuchMethod(invocation);
    }
    asked.add(args);
    final gate = hold?.future;
    return () async {
      await gate;
      if (fails) throw Exception('offline');
      final ids = args[#anyProviderIdEquals] as String?;
      if (ids != null) {
        final wanted = ids.split(',').map((id) => id.split('.').last).toSet();
        final type = (args[#includeItemTypes] as List<String>).single;
        final (letter, base) = type == 'Movie' ? ('m', 1000) : ('s', 2000);
        return <String, dynamic>{
          // Backwards, to show whose order the row keeps.
          'Items': [
            for (var i = library; i > 0; i--)
              if (wanted.contains('tt${base + i}'))
                _title(
                  '$letter$i',
                  imdb: 'tt${base + i}',
                  rating: ratings['$letter$i'],
                ),
          ],
        };
      }
      if (args[#sortBy] == 'DatePlayed') {
        return <String, dynamic>{
          'Items': [if (watched != null) _title(watched!, played: true)],
        };
      }
      final start = args[#startIndex] as int? ?? 0;
      final end = (start + (args[#limit] as int)).clamp(0, matches);
      final search = args[#searchTerm] as String?;
      return <String, dynamic>{
        'TotalRecordCount': matches,
        'Items': [
          for (var i = start; i < end; i++) _title('${search ?? 'm-new'}-$i'),
        ],
      };
    }();
  }
}

class _Client extends Fake implements MediaServerClient {
  _Client(this.itemsApi);

  @override
  final ItemsApi itemsApi;
}

class _Trending extends Fake implements TrendingTitles {
  Map<TrendingList, List<String>> lists = {
    TrendingList.movies: [for (var i = 1; i <= 30; i++) 'tt${1000 + i}'],
    TrendingList.series: [for (var i = 1; i <= 30; i++) 'tt${2000 + i}'],
    TrendingList.bestMovies: ['tt1009', 'tt9999', 'tt1007'],
    TrendingList.bestSeries: ['tt2008'],
  };
  Map<String, double> ratings = {'tt1007': 9.1, 'tt2008': 8.5, 'tt1009': 7.2};
  final refreshed = <TrendingList>[];

  @override
  Future<OutsideList> load(
    TrendingList list, {
    String? genre,
    bool refresh = false,
  }) async {
    if (refresh) refreshed.add(list);
    return OutsideList(lists[list] ?? const [], ratings);
  }
}

void main() {
  late _Items api;
  late _Trending trending;
  late AmberExploreViewModel vm;

  setUp(() {
    api = _Items();
    trending = _Trending();
    vm = AmberExploreViewModel(
      _Client(api),
      trending: trending,
      searchDelay: Duration.zero,
    );
  });
  tearDown(() => vm.dispose());

  List<String>? ids(ExploreShelfKind kind) => vm.shelves
      .where((shelf) => shelf.kind == kind)
      .firstOrNull
      ?.items
      .map((item) => item.id)
      .toList();

  test('opens on ready rows in the order of the outside list', () async {
    await vm.load();
    expect(ids(ExploreShelfKind.trending), [
      'm1', 's1', 'm2', 's2', 'm3', 's3', 'm4', 's4', 'm5', 's5', //
    ]);
    expect(ids(ExploreShelfKind.movies)!.first, 'm6');
    expect(ids(ExploreShelfKind.series)!.first, 's6');
    expect(vm.lead!.id, 'm1');
    expect(vm.isLoading, isFalse);
  });

  test('a title the server does not have is left out', () async {
    api.library = 2;
    await vm.load();
    expect(ids(ExploreShelfKind.trending), ['m1', 's1', 'm2', 's2']);
    // Nothing left past the numbered row.
    expect(ids(ExploreShelfKind.movies), isNull);
    // One match out of four isn't a row.
    expect(ids(ExploreShelfKind.best), isNull);
  });

  test('the best row goes by the outside rating, whatever the server says', () async {
    api.ratings = {'m9': 9.9, 'm7': 1};
    await vm.load();
    expect(ids(ExploreShelfKind.best), ['m7', 's8', 'm9']);
  });

  test('the best row leaves out what is unrated or not that good', () async {
    // The source lists both, so its own order can't be trusted.
    trending.lists[TrendingList.bestMovies] = [
      for (var i = 1; i <= 30; i++) 'tt${1000 + i}',
    ];
    trending.ratings = {...trending.ratings, 'tt1001': 5.8, 'tt1030': 9.4};
    await vm.load();
    expect(ids(ExploreShelfKind.best), ['m30', 'm7', 's8', 'm9']);
  });

  test('a row grows around the last title watched, without seen ones', () async {
    api.watched = 'm3';
    await vm.load();
    final shelf = vm.shelves.firstWhere(
      (shelf) => shelf.kind == ExploreShelfKind.becauseYouWatched,
    );
    expect(shelf.subject!.id, 'm3');
    expect(shelf.items.map((i) => i.id), ['m31', 'm32', 'm33', 'm34', 'm35']);
  });

  test('without the outside lists the server still fills the page', () async {
    trending.lists = {};
    await vm.load();
    expect(vm.shelves.map((shelf) => shelf.kind), [ExploreShelfKind.newHere]);
    expect(vm.failed, isFalse);
  });

  test('nothing getting through says so, and a retry recovers', () async {
    api.fails = true;
    await vm.load();
    expect(vm.failed, isTrue);
    expect(vm.shelves, isEmpty);
    api.fails = false;
    await vm.refresh();
    expect(vm.failed, isFalse);
    expect(vm.shelves, isNotEmpty);
    expect(trending.refreshed.toSet(), TrendingList.values.toSet());
  });

  test('a failed refresh keeps what is on the screen', () async {
    await vm.load();
    api.fails = true;
    await vm.refresh();
    expect(vm.failed, isFalse);
    expect(ids(ExploreShelfKind.trending), hasLength(10));
  });

  test('search pages on from where the last one stopped, then stops', () async {
    api.matches = AmberExploreViewModel.pageSize + 5;
    vm.setQuery('dune');
    await pumpEventQueue();
    expect(vm.results, hasLength(AmberExploreViewModel.pageSize));
    expect(vm.hasMore, isTrue);
    await vm.loadMore();
    expect(api.asked.last[#startIndex], AmberExploreViewModel.pageSize);
    expect(vm.results, hasLength(api.matches));
    expect(vm.hasMore, isFalse);
    final asked = api.asked.length;
    await vm.loadMore();
    expect(api.asked, hasLength(asked));
  });

  test('an old answer never lands on a newer search', () async {
    api.hold = Completer();
    vm.setQuery('old', now: true);
    final slow = api.hold!;
    api.hold = null;
    vm.setQuery('new', now: true);
    await pumpEventQueue();
    slow.complete();
    await pumpEventQueue();
    expect(vm.results.first.id, 'new-0');
    vm.setQuery('');
    await pumpEventQueue();
    expect(vm.results, isEmpty);
    expect(vm.isSearching, isFalse);
  });
}
