import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:server_core/server_core.dart';

import '../../booplayer/personal_marks.dart';
import '../../booplayer/show_calendar.dart';
import '../../booplayer/watch_history.dart';
import '../../booplayer/watch_summary.dart';
import '../models/aggregated_item.dart';
import '../services/amber_catalog.dart';

/// What the viewer's own page shows about them. It's all read from their own
/// server as the page opens, and none of it is kept or sent anywhere.
class AmberMeViewModel extends ChangeNotifier {
  AmberMeViewModel(
    MediaServerClient client, {
    ShowCalendar? calendar,
    PersonalMarks? marks,
    DateTime Function()? clock,
  }) : _client = client,
       catalog = AmberCatalog(client),
       calendar = calendar ?? ShowCalendar(client, marks: marks),
       _clock = clock ?? DateTime.now {
    this.calendar.addListener(_notify);
  }

  final MediaServerClient _client;
  final AmberCatalog catalog;
  final ShowCalendar calendar;
  final DateTime Function() _clock;

  bool _disposed = false;
  bool _loading = false;
  bool get isLoading => _loading;
  bool _failed = false;
  bool get failed => _failed;

  WatchSummary? _all;
  WatchSummary? get all => _all;

  WatchSummary? _year;

  /// This year so far.
  WatchSummary? get year => _year;

  int get yearNumber => _clock().year;

  /// The year is summed up in its last month, and not before.
  bool get isYearEnd => _clock().month == DateTime.december;

  List<WatchedStretch> _history = const [];

  /// Everything that was watched, the newest first, a season as one.
  List<WatchedStretch> get history => _history;

  List<AggregatedItem> _recent = const [];

  /// What was watched last, a show once.
  List<AggregatedItem> get recent => _recent;

  /// The show or film the year's summary puts behind its words.
  AggregatedItem? _face;
  AggregatedItem? get face => _face;

  Future<void> load({bool refresh = false}) async {
    if (_loading) return;
    _loading = true;
    _failed = false;
    _notify();
    unawaited(calendar.load(refresh: refresh));
    try {
      final watched = await catalog.watched();
      if (_disposed) return;
      final shows = await _shows({
        for (final item in watched) ?item.seriesId,
      }.toList());
      if (_disposed) return;
      final genresOf = {for (final show in shows.values) show.id: show.genres};
      _all = WatchSummary.of(watched, genresOf: genresOf);
      _year = WatchSummary.of(watched, genresOf: genresOf, year: yearNumber);
      _history = historyOf(watched, shows: shows);
      final seen = <String>{};
      _recent = [
        for (final item in watched)
          if (seen.add(item.seriesId ?? item.id))
            shows[item.seriesId] ?? item,
      ].take(20).toList();
      _face =
          shows[_year?.topShow?.id] ??
          _recent
              .where((item) => item.backdropImageTags.isNotEmpty)
              .firstOrNull;
    } catch (error) {
      debugPrint('[Me] Did not load: $error');
      _failed = _all == null;
    }
    _loading = false;
    _notify();
  }

  Future<Map<String, AggregatedItem>> _shows(List<String> ids) async {
    final shows = <String, AggregatedItem>{};
    for (var start = 0; start < ids.length; start += 100) {
      final found = catalog.parse(
        await _client.itemsApi.getItems(
          ids: ids.skip(start).take(100).toList(),
          fields: AmberCatalog.fields,
          enableTotalRecordCount: false,
        ),
      );
      for (final show in found) {
        shows[show.id] = show;
      }
    }
    return shows;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    calendar
      ..removeListener(_notify)
      ..dispose();
    super.dispose();
  }
}
