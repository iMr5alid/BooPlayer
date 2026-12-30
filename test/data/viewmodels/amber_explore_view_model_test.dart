import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/viewmodels/amber_explore_view_model.dart';
import 'package:server_core/server_core.dart';

typedef _Query = ({
  List<String>? types,
  String? search,
  List<String>? genres,
  List<String>? filters,
  String? sortBy,
  int? start,
});

class _Items extends Fake implements ItemsApi {
  final List<_Query> queries = [];
  int total = 3;
  bool fails = false;
  Completer<void>? hold;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final args = invocation.namedArguments;
    if (invocation.memberName == #getGenres) {
      final type = (args[#includeItemTypes] as List<String>).single;
      return Future.value(<String, dynamic>{
        'Items': [
          {'Name': type == 'Movie' ? 'Action' : 'Drama'},
          {'Name': ''},
        ],
      });
    }
    if (invocation.memberName != #getItems) {
      return super.noSuchMethod(invocation);
    }
    final start = args[#startIndex] as int? ?? 0;
    final search = args[#searchTerm] as String?;
    queries.add((
      types: args[#includeItemTypes] as List<String>?,
      search: search,
      genres: args[#genres] as List<String>?,
      filters: args[#filters] as List<String>?,
      sortBy: args[#sortBy] as String?,
      start: start,
    ));
    final gate = hold?.future;
    return () async {
      await gate;
      if (fails) throw Exception('offline');
      final end = (start + (args[#limit] as int)).clamp(0, total);
      return <String, dynamic>{
        'TotalRecordCount': total,
        'Items': [
          for (var i = start; i < end; i++)
            {'Id': '${search ?? 'title'}-$i', 'ServerId': 's', 'Type': 'Movie'},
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

void main() {
  late _Items api;
  late AmberExploreViewModel vm;

  setUp(() {
    api = _Items();
    vm = AmberExploreViewModel(_Client(api), searchDelay: Duration.zero);
  });
  tearDown(() => vm.dispose());

  test('opens on every film, newest first, with the genres films have', () async {
    await vm.load();
    expect(api.queries.single.types, ['Movie']);
    expect(api.queries.single.genres, isNull);
    expect(api.queries.single.sortBy, startsWith('DateCreated'));
    expect(vm.items, hasLength(3));
    expect(vm.hasMore, isFalse);
    expect(vm.genres, ['Action']);
  });

  test('switching to shows drops a genre only films were picked by', () async {
    await vm.load();
    vm.setGenre('Action');
    await pumpEventQueue();
    expect(api.queries.last.genres, ['Action']);
    vm.setKind(ExploreKind.series);
    await pumpEventQueue();
    expect(api.queries.last.types, ['Series']);
    expect(api.queries.last.genres, isNull);
    expect(vm.genres, ['Drama']);
  });

  test('filters and sorting reach the server', () async {
    await vm.load();
    vm.setFilters(unwatchedOnly: true, favoritesOnly: true);
    vm.setSort(ExploreSort.rating);
    await pumpEventQueue();
    expect(api.queries.last.filters, ['IsUnplayed', 'IsFavorite']);
    expect(api.queries.last.sortBy, startsWith('CommunityRating'));
  });

  test('pages on from where the last one stopped, and then stops', () async {
    api.total = AmberExploreViewModel.pageSize + 5;
    await vm.load();
    expect(vm.items, hasLength(AmberExploreViewModel.pageSize));
    expect(vm.hasMore, isTrue);
    await vm.loadMore();
    expect(api.queries.last.start, AmberExploreViewModel.pageSize);
    expect(vm.items, hasLength(api.total));
    final asked = api.queries.length;
    await vm.loadMore();
    expect(api.queries, hasLength(asked));
  });

  test('a late answer to the last search never lands on the new one', () async {
    await vm.load();
    final slow = api.hold = Completer<void>();
    vm.setQuery('old', now: true);
    api.hold = null;
    vm.setQuery('new', now: true);
    await pumpEventQueue();
    expect(vm.items.first.id, startsWith('new'));
    slow.complete();
    await pumpEventQueue();
    expect(vm.items.first.id, startsWith('new'));
    expect(vm.isLoading, isFalse);
  });

  test('typing asks once it pauses, not on every letter', () async {
    await vm.load();
    vm.setQuery('a');
    vm.setQuery('ab');
    vm.setQuery('abc ');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(
      [for (final q in api.queries) ?q.search],
      ['abc'],
    );
  });

  test('a load that fails says so, and a refresh gets past it', () async {
    api.fails = true;
    await vm.load();
    expect(vm.failed, isTrue);
    expect(vm.isLoading, isFalse);
    api.fails = false;
    await vm.refresh();
    expect(vm.failed, isFalse);
    expect(vm.items, hasLength(3));
  });
}
