import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/services/amber_catalog.dart';
import 'package:server_core/server_core.dart';

/// A server that sorts by when something was added, as Emby does.
class _Items extends Fake implements ItemsApi {
  final List<Map<String, dynamic>> all;
  int asked = 0;

  _Items(this.all);

  @override
  dynamic noSuchMethod(Invocation call) {
    if (call.memberName != #getItems) return super.noSuchMethod(call);
    asked++;
    final named = call.namedArguments;
    final types = named[#includeItemTypes] as List<String>;
    final since = named[#minPremiereDate] as DateTime?;
    final ids = named[#ids] as List<String>?;
    final found = [
      for (final item in all)
        if (types.contains(item['Type']) &&
            (ids == null || ids.contains(item['Id'])) &&
            (since == null ||
                DateTime.parse('${item['PremiereDate']}').isAfter(since)))
          item,
    ]..sort((a, b) => '${b['DateCreated']}'.compareTo('${a['DateCreated']}'));
    return Future<Map<String, dynamic>>.value({
      'Items': found
          .skip(named[#startIndex] as int? ?? 0)
          .take(named[#limit] as int? ?? 1000)
          .toList(),
    });
  }
}

class _Client extends Fake implements MediaServerClient {
  @override
  final _Items itemsApi;

  _Client(this.itemsApi);

  @override
  String get baseUrl => 'https://media.example';
}

String _day(DateTime at) => at.toIso8601String();

Map<String, dynamic> _title(
  String id, {
  String type = 'Movie',
  required DateTime out,
  required DateTime added,
  Map<String, String> ids = const {},
  String? series,
}) => {
  'Id': id,
  'Name': id,
  'ServerId': 's',
  'Type': type,
  'SeriesId': ?series,
  'PremiereDate': _day(out),
  'DateCreated': _day(added),
  'ProviderIds': ids,
};

void main() {
  final now = DateTime.utc(2027, 1, 1);
  DateTime ago(int days) => now.subtract(Duration(days: days));

  Future<List<String>> read(
    _Items items, {
    bool movies = true,
    int pages = 1,
  }) async {
    final load = AmberCatalog(_Client(items)).newest(movies: movies, now: now);
    final all = <String>[];
    for (var i = 0; i < pages; i++) {
      all.addAll([for (final item in await load(all.length)) item.id]);
    }
    return all;
  }

  test('a film that just came out is not lost among old ones', () async {
    final items = _Items([
      for (var n = 0; n < 50; n++)
        _title('old$n', out: ago(9000 + n), added: ago(1)),
      _title('new', out: ago(30), added: ago(20)),
      _title('newer', out: ago(10), added: ago(5)),
    ]);
    final found = await read(items);
    expect(found.take(2), ['newer', 'new']);
    expect(found, hasLength(52), reason: 'the rest come after');
  });

  test('a film in 4K and in Full HD is there once', () async {
    final items = _Items([
      _title('4k', out: ago(9), added: ago(1), ids: {'Tmdb': '5'}),
      _title('fhd', out: ago(9), added: ago(2), ids: {'Tmdb': '5'}),
      _title('other', out: ago(9), added: ago(3), ids: {'Tmdb': '6'}),
      _title('bare', out: ago(9), added: ago(4)),
    ]);
    expect(await read(items), ['4k', 'other', 'bare']);
  });

  test('the pages go on to the end, with nothing twice', () async {
    final items = _Items([
      for (var n = 0; n < 130; n++)
        _title('m$n', out: ago(n * 10), added: ago(n)),
    ]);
    final found = await read(items, pages: 6);
    expect(found.toSet(), hasLength(130));
    expect(found, hasLength(130));
    final asked = items.asked;
    expect(asked, lessThan(10));
  });

  test('a show is as new as its last episode', () async {
    Map<String, dynamic> show(String id, int out, int added, [String? tmdb]) =>
        _title(
          id,
          type: 'Series',
          out: ago(out),
          added: ago(added),
          ids: {'Tmdb': ?tmdb},
        );
    Map<String, dynamic> episode(String id, String of, int out, int added) =>
        _title(id, type: 'Episode', out: ago(out), added: ago(added), series: of);
    final items = _Items([
      show('long', 4000, 900, '1'),
      show('long4k', 4000, 800, '1'),
      show('fresh', 20, 19, '2'),
      show('over', 6000, 0, '3'),
      episode('e1', 'long', 2, 1),
      episode('e2', 'long4k', 2, 3),
      episode('e3', 'fresh', 20, 19),
      episode('e4', 'over', 5900, 0),
    ]);
    expect(await read(items, movies: false), ['long', 'fresh', 'over']);
  });
}
