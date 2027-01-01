import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/aggregated_item.dart';
import '../data/services/amber_catalog.dart';
import '../data/utils/bounded_concurrency.dart';
import 'personal_marks.dart';
import 'trending_titles.dart';

/// One episode of a show the viewer follows, on the day it comes out.
class EpisodeDate {
  final AggregatedItem show;
  final int season;
  final int episode;
  final String? name;

  /// In the viewer's own time.
  final DateTime airs;

  /// The episode on the server, once it's there.
  final AggregatedItem? here;

  const EpisodeDate({
    required this.show,
    required this.season,
    required this.episode,
    required this.name,
    required this.airs,
    this.here,
  });

  bool get startsSeason => episode == 1;

  /// Whether the hour is known and not only the day.
  bool get hasHour => airs.hour != 0 || airs.minute != 0;

  DateTime get day => DateTime(airs.year, airs.month, airs.day);

  EpisodeDate withEpisode(AggregatedItem? here) => EpisodeDate(
    show: show,
    season: season,
    episode: episode,
    name: name,
    airs: airs,
    here: here,
  );
}

/// A season that's coming without a day yet.
typedef ComingSeason = ({AggregatedItem show, int season});

/// The dates of the shows a viewer follows: the ones on their list, the ones
/// they liked and the ones they've been watching.
///
/// The server only knows the episodes it has, so the dates come from the same
/// public catalog as the trending lists. It's asked for one show at a time by
/// its IMDb id, and nothing about the viewer goes along.
class ShowCalendar extends ChangeNotifier {
  ShowCalendar(
    MediaServerClient client, {
    PersonalMarks? marks,
    Dio? dio,
    DateTime Function()? clock,
  }) : _client = client,
       _catalog = AmberCatalog(client),
       _marks = marks ?? PersonalMarks.instance,
       _clock = clock ?? DateTime.now,
       _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 8),
               receiveTimeout: const Duration(seconds: 15),
             ),
           );

  final MediaServerClient _client;
  final AmberCatalog _catalog;
  final PersonalMarks _marks;
  final Dio _dio;
  final DateTime Function() _clock;

  /// As far back as the first week of last month's page can start.
  static const daysBack = 70;
  static const daysAhead = 130;

  /// How long a show's dates are kept before they're read again.
  static const maxAge = Duration(hours: 12);
  static const _keyPrefix = 'boo_dates_v2_';
  static const _oldPrefix = 'boo_dates_v1_';
  static const _mostShows = 60;

  bool _disposed = false;
  bool _loading = false;
  bool get isLoading => _loading;

  bool _failed = false;

  /// Nothing got through and there's nothing kept to show.
  bool get failed => _failed;

  int _followed = 0;

  /// How many shows the calendar is about.
  int get followed => _followed;

  List<EpisodeDate> _dates = const [];

  /// Every date, first to last.
  List<EpisodeDate> get dates => _dates;

  List<ComingSeason> _coming = const [];
  List<ComingSeason> get comingSeasons => _coming;

  ImageApi get imageApi => _client.imageApi;

  DateTime get now => _clock();

  DateTime get today {
    final now = _clock();
    return DateTime(now.year, now.month, now.day);
  }

  /// Out already and not watched, newest first.
  List<EpisodeDate> get waiting {
    final now = _clock();
    return [
      for (final date in _dates.reversed)
        if (!date.airs.isAfter(now) &&
            now.difference(date.airs).inDays < 7 &&
            !(date.here?.isPlayed ?? false))
          date,
    ];
  }

  List<EpisodeDate> get upcoming {
    final now = _clock();
    return [
      for (final date in _dates)
        if (date.airs.isAfter(now)) date,
    ];
  }

  /// Each show once, at its next date.
  List<EpisodeDate> get nextOfEach {
    final seen = <String>{};
    return [
      for (final date in upcoming)
        if (seen.add(date.show.id)) date,
    ];
  }

  List<EpisodeDate> on(DateTime day) => [
    for (final date in _dates)
      if (CalendarDays.isSameDate(date.day, day)) date,
  ];

  Future<void> load({bool refresh = false}) async {
    if (_loading) return;
    _loading = true;
    _failed = false;
    _notify();
    try {
      final shows = await _shows();
      _followed = shows.length;
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys().toList()) {
        if (key.startsWith(_oldPrefix)) await prefs.remove(key);
      }
      var reached = shows.isEmpty;
      final dates = <EpisodeDate>[];
      final coming = <ComingSeason>[];
      await mapBounded(shows, 4, (show) async {
        final plan = await _plan(show, prefs, refresh);
        if (plan == null) return;
        reached = true;
        dates.addAll(await _withServerEpisodes(show, plan.dates));
        if (plan.coming case final season?) {
          coming.add((show: show, season: season));
        }
      });
      if (_disposed) return;
      dates.sort((a, b) {
        final by = a.airs.compareTo(b.airs);
        return by != 0 ? by : a.show.name.compareTo(b.show.name);
      });
      coming.sort((a, b) => a.show.name.compareTo(b.show.name));
      _dates = dates;
      _coming = coming;
      _failed = !reached;
    } catch (error) {
      debugPrint('[Calendar] Did not load: $error');
      _failed = _dates.isEmpty;
    }
    _loading = false;
    _notify();
  }

  /// The shows that are followed, the ones most recently watched first.
  Future<List<AggregatedItem>> _shows() async {
    final [watched, started, saved] = await Future.wait([
      _catalog.ask(
        types: const ['Episode'],
        sortBy: 'DatePlayed',
        filters: const ['IsPlayed'],
        limit: 300,
      ),
      _catalog.ask(
        types: const ['Episode'],
        sortBy: 'DatePlayed',
        filters: const ['IsResumable'],
        limit: 50,
      ),
      _catalog.ask(
        types: const ['Series'],
        sortBy: 'SortName',
        sortOrder: 'Ascending',
        filters: const ['IsFavorite'],
        limit: 100,
      ),
    ]);
    final ids = <String>{
      for (final show in saved) show.id,
      for (final item in _marks.liked)
        if (item.type == 'Series') item.id,
      for (final episode in [...started, ...watched]) ?episode.seriesId,
    }.take(_mostShows).toList();
    if (ids.isEmpty) return const [];
    final found = _catalog.parse(
      await _client.itemsApi.getItems(
        ids: ids,
        fields: '${AmberCatalog.fields},Status',
        enableTotalRecordCount: false,
      ),
    );
    return [
      for (final show in found)
        if (show.type == 'Series' && _imdbId.hasMatch(show.imdbId ?? '')) show,
    ];
  }

  static final _imdbId = RegExp(r'^tt\d+$');

  Future<({List<EpisodeDate> dates, int? coming})?> _plan(
    AggregatedItem show,
    SharedPreferences prefs,
    bool refresh,
  ) async {
    final key = '$_keyPrefix${show.imdbId}';
    final now = _clock();
    Map<String, dynamic>? kept;
    try {
      kept =
          jsonDecode(prefs.getString(key) ?? 'null') as Map<String, dynamic>?;
    } catch (_) {
      // Read again below.
    }
    final readAt = DateTime.fromMillisecondsSinceEpoch(
      (kept?['at'] as num?)?.toInt() ?? 0,
    );
    if (refresh || kept == null || now.difference(readAt).abs() > maxAge) {
      try {
        kept = _digest(
          await _dio.get<dynamic>(
            '${TrendingTitles.host}/meta/series/${show.imdbId}.json',
          ),
          now,
        );
        await prefs.setString(key, jsonEncode(kept));
      } catch (error) {
        debugPrint('[Calendar] ${show.imdbId} could not be read: $error');
        if (kept == null) return null;
      }
    }
    return (
      dates: [
        for (final entry in kept['eps'] as List? ?? const [])
          if (entry is List && entry.length >= 4)
            EpisodeDate(
              show: show,
              season: (entry[0] as num).toInt(),
              episode: (entry[1] as num).toInt(),
              airs: DateTime.fromMillisecondsSinceEpoch(
                (entry[2] as num).toInt(),
              ),
              name: entry[3]?.toString(),
            ),
      ],
      coming: (kept['next'] as num?)?.toInt(),
    );
  }

  /// Keeps only the days around now out of a show's whole history.
  static Map<String, dynamic> _digest(
    Response<dynamic> response,
    DateTime now,
  ) {
    final data = response.data is String
        ? jsonDecode(response.data as String)
        : response.data;
    final meta = data is Map ? data['meta'] : null;
    final videos = meta is Map ? meta['videos'] : null;
    final episodes = <List<Object?>>[];
    var lastDated = 0;
    var last = 0;
    for (final video in videos is List ? videos : const []) {
      if (video is! Map) continue;
      final season = _int(video['season']);
      final episode = _int(video['episode'] ?? video['number']);
      // Season 0 holds extras, which come out on no schedule.
      if (season == null || episode == null || season < 1) continue;
      if (season > last) last = season;
      final airs = _airs(video['released'] ?? video['firstAired']);
      if (airs == null) continue;
      if (season > lastDated) lastDated = season;
      final days = airs.difference(now).inDays;
      if (days < -daysBack || days > daysAhead) continue;
      episodes.add([
        season,
        episode,
        airs.millisecondsSinceEpoch,
        _name(video['name'] ?? video['title']),
      ]);
    }
    return {
      'at': now.millisecondsSinceEpoch,
      'eps': episodes,
      if (last > lastDated) 'next': last,
    };
  }

  /// The source writes TBA for an episode that hasn't been named yet.
  static String? _name(Object? value) {
    final name = '${value ?? ''}'.trim();
    return name.isEmpty || const {'TBA', 'TBD'}.contains(name.toUpperCase())
        ? null
        : name;
  }

  /// A show whose hour isn't known is listed at midnight UTC. That's a day
  /// and not a moment, so it stays the same day wherever the viewer is.
  static DateTime? _airs(Object? value) {
    final at = DateTime.tryParse('${value ?? ''}');
    if (at == null) return null;
    return at.isUtc && at.hour == 0 && at.minute == 0
        ? DateTime(at.year, at.month, at.day)
        : at.toLocal();
  }

  static int? _int(Object? value) =>
      value is num ? value.toInt() : int.tryParse('$value');

  /// Finds the ones that are out on the server, so they can be played.
  Future<List<EpisodeDate>> _withServerEpisodes(
    AggregatedItem show,
    List<EpisodeDate> dates,
  ) async {
    final now = _clock();
    if (!dates.any((date) => !date.airs.isAfter(now))) return dates;
    try {
      final here = <(int, int), AggregatedItem>{
        for (final episode in _catalog.parse(
          await _client.itemsApi.getEpisodes(show.id, fields: 'UserData'),
        ))
          if ((episode.parentIndexNumber, episode.indexNumber) case (
            final season?,
            final number?,
          ))
            (season, number): episode,
      };
      return [
        for (final date in dates)
          date.withEpisode(here[(date.season, date.episode)]),
      ];
    } catch (error) {
      debugPrint('[Calendar] Episodes of ${show.id} did not load: $error');
      return dates;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Day arithmetic that isn't thrown off by a clock change.
abstract final class CalendarDays {
  static bool isSameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static DateTime addDays(DateTime day, int days) =>
      DateTime(day.year, day.month, day.day + days);

  /// The weeks a month's page shows, Sunday to Saturday, with the days of its
  /// neighbors that fill the first and the last.
  static List<List<DateTime>> weeksOf(DateTime month) {
    final first = DateTime(month.year, month.month);
    final start = addDays(first, -(first.weekday % 7));
    final last = DateTime(month.year, month.month + 1, 0);
    return [
      for (
        var sunday = start;
        !sunday.isAfter(last);
        sunday = addDays(sunday, 7)
      )
        [for (var n = 0; n < 7; n++) addDays(sunday, n)],
    ];
  }
}
