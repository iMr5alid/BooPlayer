import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/award_winners.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object> _row(String id, String date, String prize, [String? out]) =>
    {
      'i': {'value': id},
      'd': {'value': date},
      'a': {'value': 'http://www.wikidata.org/entity/$prize'},
      if (out != null) 'r': {'value': out},
    };

class _Wikidata implements HttpClientAdapter {
  List<Object> rows = [];
  bool down = false;
  int asked = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked++;
    if (down) throw Exception('offline');
    return ResponseBody.fromString(
      jsonEncode({
        'results': {'bindings': rows},
      }),
      200,
      headers: {
        'content-type': ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Shipped extends CachingAssetBundle {
  final List<Object> rows;

  _Shipped(this.rows);

  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    Uint8List.fromList(utf8.encode(jsonEncode(rows))),
  );
}

void main() {
  late _Wikidata source;
  var now = DateTime(2030, 3, 1);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    source = _Wikidata();
    now = DateTime(2030, 3, 1);
  });

  AwardWinners winners([List<Object> shipped = const []]) => AwardWinners(
    dio: Dio()..httpClientAdapter = source,
    clock: () => now,
    bundle: _Shipped(shipped),
  );

  test('a prize dated by the year of the film goes to the year after', () {
    final list = AwardWinners.readWinners([
      _row('tt1', '2029-01-01T00:00:00Z', 'Q102427', '2029-09-01T00:00:00Z'),
      _row('tt2', '2029-05-20T00:00:00Z', 'Q179808', '2029-05-20T00:00:00Z'),
      _row('tt3', '2029-01-01T00:00:00Z', 'Q989438', '2020-01-01T00:00:00Z'),
      _row('nobody', '2029-01-01T00:00:00Z', 'Q102427'),
      _row('tt4', '2029-01-01T00:00:00Z', 'Q1'),
    ]);
    expect(
      {for (final one in list) one.id: one.year},
      {'tt1': 2030, 'tt2': 2029, 'tt3': 2029},
    );
    expect(list.first.awards, [Award.oscar]);
    expect(list.last.isMovie, isFalse);
  });

  test('the newest first, and of a year the one that won the most', () async {
    source.rows = [
      _row('tt9', '2030-02-01T00:00:00Z', 'Q139184'),
      _row('tt8', '2030-02-01T00:00:00Z', 'Q139184'),
      _row('tt8', '2030-02-01T00:00:00Z', 'Q106800'),
    ];
    final list = await winners([
      ['tt5', 2020, 9, 'oscar'],
      ['tt9', 2029, 1, 'globe'],
      ['ttS', 2028, 1, 'emmy'],
    ]).of(movies: true);
    expect(list.map((one) => one.id), ['tt8', 'tt9', 'tt5']);
    // No award of the older list is lost.
    expect(list[1].awards, [Award.bafta, Award.globe]);
  });

  test('is read once a week, and the kept one stands in for it', () async {
    source.rows = [_row('tt9', '2030-02-01T00:00:00Z', 'Q139184')];
    await winners().of(movies: true);
    now = now.add(const Duration(days: 6));
    await winners().of(movies: true);
    expect(source.asked, 1);
    now = now.add(const Duration(days: 2));
    source.down = true;
    final list = await winners().of(movies: true);
    expect(source.asked, 2);
    expect(list.single.id, 'tt9');
  });

  test('the list in the app is enough by itself', () async {
    source.down = true;
    final list = await winners([
      ['tt5', 2020, 9, 'oscar'],
      ['broken'],
    ]).of(movies: true);
    expect(list.single.id, 'tt5');
  });
}
