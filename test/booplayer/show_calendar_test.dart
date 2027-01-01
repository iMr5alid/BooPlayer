import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/personal_marks.dart';
import 'package:moonfin/booplayer/show_calendar.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Catalog implements HttpClientAdapter {
  final List<Uri> asked = [];
  Map<String, List<Map<String, Object?>>> videos = {};
  bool down = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked.add(options.uri);
    expect(
      options.headers.keys.map((key) => key.toLowerCase()),
      isNot(anyElement(contains('emby'))),
    );
    final id = options.uri.pathSegments.last.split('.').first;
    if (down || !videos.containsKey(id)) {
      return ResponseBody.fromString('no', 503);
    }
    return ResponseBody.fromString(
      jsonEncode({
        'meta': {'id': id, 'videos': videos[id]},
      }),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Items extends Fake implements ItemsApi {
  List<String> saved = ['one'];
  List<String> watched = [];
  Map<String, List<(int, int, bool)>> episodes = {};
  int episodeCalls = 0;

  static const imdb = {'one': 'tt1', 'two': 'tt2', 'three': 'tt3'};

  Map<String, dynamic> _show(String id) => {
    'Id': id,
    'Name': 'Show $id',
    'ServerId': 's',
    'Type': 'Series',
    'ProviderIds': {'Imdb': ?imdb[id]},
  };

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final args = invocation.namedArguments;
    if (invocation.memberName == #getEpisodes) {
      episodeCalls++;
      final show = invocation.positionalArguments.single as String;
      return Future.value(<String, dynamic>{
        'Items': [
          for (final (season, number, played) in episodes[show] ?? const [])
            <String, dynamic>{
              'Id': '$show-$season-$number',
              'Name': 'Part',
              'ServerId': 's',
              'Type': 'Episode',
              'ParentIndexNumber': season,
              'IndexNumber': number,
              'UserData': {'Played': played},
            },
        ],
      });
    }
    if (invocation.memberName != #getItems) {
      return super.noSuchMethod(invocation);
    }
    final ids = args[#ids] as List<String>?;
    final filters = args[#filters] as List<String>? ?? const [];
    return Future.value(<String, dynamic>{
      'Items': [
        if (ids != null)
          for (final id in ids) _show(id)
        else if (filters.contains('IsFavorite'))
          for (final id in saved) _show(id)
        else if (filters.contains('IsPlayed'))
          for (final id in watched)
            <String, dynamic>{
              'Id': 'e-$id',
              'Name': 'Part',
              'ServerId': 's',
              'Type': 'Episode',
              'SeriesId': id,
            },
      ],
    });
  }
}

class _Client extends Fake implements MediaServerClient {
  _Client(this.itemsApi);

  @override
  final ItemsApi itemsApi;
}

Map<String, Object?> _video(int season, int episode, DateTime? at) => {
  'season': season,
  'episode': episode,
  'name': 'S$season E$episode',
  if (at != null) 'released': at.toUtc().toIso8601String(),
};

void main() {
  late _Items items;
  late _Catalog catalog;
  late DateTime now;

  ShowCalendar calendar() {
    final made = ShowCalendar(
      _Client(items),
      marks: PersonalMarks.instance,
      dio: Dio()..httpClientAdapter = catalog,
      clock: () => now,
    );
    addTearDown(made.dispose);
    return made;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PersonalMarks.instance.open('viewer');
    items = _Items();
    catalog = _Catalog();
    now = DateTime(2026, 12, 31, 21);
    catalog.videos['tt1'] = [
      _video(0, 1, now.add(const Duration(days: 1))),
      _video(1, 1, now.subtract(const Duration(days: 400))),
      _video(2, 1, now.subtract(const Duration(days: 2))),
      _video(2, 2, now.add(const Duration(days: 5))),
      _video(2, 3, now.add(const Duration(days: 12))),
      _video(3, 1, null),
    ];
  });

  test('lists a saved show from the days around now', () async {
    items.episodes['one'] = [(2, 1, false)];
    final page = calendar();
    await page.load();

    expect(page.followed, 1);
    expect(
      [for (final date in page.dates) (date.season, date.episode)],
      [(2, 1), (2, 2), (2, 3)],
      reason: 'extras and last year are left out',
    );
    expect(page.waiting.single.here!.id, 'one-2-1');
    expect(page.waiting.single.startsSeason, isTrue);
    expect(page.upcoming.map((date) => date.episode), [2, 3]);
    expect(page.nextOfEach.single.episode, 2);
    expect(page.comingSeasons.single.season, 3);
    expect(page.on(DateTime(2027, 1, 5)).single.episode, 2);
  });

  test('a watched episode is not waiting', () async {
    items.episodes['one'] = [(2, 1, true)];
    final page = calendar();
    await page.load();
    expect(page.waiting, isEmpty);
  });

  test('follows what was watched and liked too, each show once', () async {
    items.watched = ['two', 'two', 'one'];
    catalog.videos['tt2'] = [_video(1, 4, now.add(const Duration(days: 1)))];
    final page = calendar();
    await page.load();
    expect(page.followed, 2);
    expect(page.upcoming.first.show.id, 'two');
    expect(catalog.asked, hasLength(2));
  });

  test('asks about a show by its public id and nothing else', () async {
    await calendar().load();
    expect(
      catalog.asked.single.toString(),
      'https://v3-cinemeta.strem.io/meta/series/tt1.json',
    );
  });

  test('keeps the dates for half a day, and when the source is down', () async {
    await calendar().load();
    now = now.add(const Duration(hours: 6));
    await calendar().load();
    expect(catalog.asked, hasLength(1));

    now = now.add(const Duration(hours: 7));
    catalog.down = true;
    final later = calendar();
    await later.load();
    expect(catalog.asked, hasLength(2));
    expect(later.failed, isFalse);
    expect(later.dates, isNotEmpty);
  });

  test('says so when nothing gets through', () async {
    catalog.down = true;
    final page = calendar();
    await page.load();
    expect(page.failed, isTrue);
    expect(page.dates, isEmpty);
  });

  test('following nothing is not a failure', () async {
    items.saved = [];
    final page = calendar();
    await page.load();
    expect((page.failed, page.followed), (false, 0));
    expect(catalog.asked, isEmpty);
  });

  test('an episode that has no name yet shows none', () async {
    catalog.videos['tt1'] = [
      {..._video(2, 1, now.add(const Duration(days: 1))), 'name': 'TBA'},
      _video(2, 2, now.add(const Duration(days: 8))),
    ];
    final page = calendar();
    await page.load();
    expect([for (final date in page.dates) date.name], [null, 'S2 E2']);
  });

  test('a day without an hour stays that day', () async {
    catalog.videos['tt1'] = [
      {'season': 1, 'episode': 1, 'released': '2027-01-07T00:00:00.000Z'},
      {'season': 1, 'episode': 2, 'released': '2027-01-14T17:45:00.000Z'},
    ];
    final page = calendar();
    await page.load();
    expect(page.dates.first.day, DateTime(2027, 1, 7));
    expect(page.dates.first.hasHour, isFalse);
    expect(page.dates.last.hasHour, isTrue);
  });

  test("a month's weeks are whole ones, from Sunday to Saturday", () {
    for (var month = 1; month <= 12; month++) {
      final weeks = CalendarDays.weeksOf(DateTime(2027, month));
      final days = [for (final week in weeks) ...week];
      expect(weeks.every((week) => week.length == 7), isTrue);
      expect(
        weeks.every((week) => week.first.weekday == DateTime.sunday),
        isTrue,
      );
      expect(
        days.where((day) => day.month == month).length,
        DateTime(2027, month + 1, 0).day,
      );
      expect(weeks.first.any((day) => day.month == month), isTrue);
      expect(weeks.last.any((day) => day.month == month), isTrue);
      expect(days.toSet().length, days.length);
    }
    // February 2026 starts on a Sunday and ends on a Saturday.
    expect(CalendarDays.weeksOf(DateTime(2026, 2)).length, 4);
  });
}
