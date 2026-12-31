import '../data/models/aggregated_item.dart';

/// How much of a genre is in what was watched, from 0 to 1.
typedef GenreShare = ({String name, double share});

/// What a stretch of watching comes to.
class WatchSummary {
  final Duration time;
  final int movies;
  final int episodes;

  /// Films, and shows counted once however many episodes were seen.
  final int titles;

  /// The most watched first, adding up to one.
  final List<GenreShare> genres;

  /// The show most episodes were seen of, by its id.
  final ({String id, String name, int episodes})? topShow;

  /// The day with the most watching.
  final ({DateTime day, Duration time})? longestDay;

  /// The month with the most watching, 1 to 12.
  final int? busiestMonth;
  final AggregatedItem? first;

  const WatchSummary({
    required this.time,
    required this.movies,
    required this.episodes,
    required this.titles,
    required this.genres,
    required this.topShow,
    required this.longestDay,
    required this.busiestMonth,
    required this.first,
  });

  int get watched => movies + episodes;
  bool get isEmpty => watched == 0;

  /// Adds up [items], films and episodes that were watched. [genresOf] gives
  /// a show's genres, which its episodes often don't carry. With a [year],
  /// only what was last watched in it counts.
  ///
  /// A server keeps the last time a title was watched, not every time, so a
  /// second viewing moves it rather than counting it again.
  factory WatchSummary.of(
    Iterable<AggregatedItem> items, {
    Map<String, List<String>> genresOf = const {},
    int? year,
  }) {
    var time = Duration.zero;
    var movies = 0;
    var episodes = 0;
    final titles = <String>{};
    final shows = <String, ({String name, int count})>{};
    final byGenre = <String, double>{};
    final byDay = <DateTime, Duration>{};
    final byMonth = <int, Duration>{};
    AggregatedItem? first;
    DateTime? firstAt;
    for (final item in items) {
      final at = item.lastPlayedDate?.toLocal();
      if (year != null && at?.year != year) continue;
      final length = item.runtime ?? Duration.zero;
      final showId = item.seriesId;
      time += length;
      if (item.type == 'Episode') {
        episodes++;
        if (showId != null) {
          final so = shows[showId];
          shows[showId] = (
            name: so?.name ?? item.seriesName ?? '',
            count: (so?.count ?? 0) + 1,
          );
        }
      } else {
        movies++;
      }
      titles.add(showId ?? item.id);
      final genres = item.genres.isNotEmpty
          ? item.genres
          : genresOf[showId] ?? const <String>[];
      for (final genre in genres) {
        // Split between its genres, so one title counts as one.
        byGenre.update(
          genre,
          (sum) => sum + 1 / genres.length,
          ifAbsent: () => 1 / genres.length,
        );
      }
      if (at == null) continue;
      final day = DateTime(at.year, at.month, at.day);
      byDay.update(day, (sum) => sum + length, ifAbsent: () => length);
      byMonth.update(at.month, (sum) => sum + length, ifAbsent: () => length);
      if (firstAt == null || at.isBefore(firstAt)) {
        firstAt = at;
        first = item;
      }
    }

    MapEntry<K, V>? most<K, V>(Map<K, V> map, Comparable<dynamic> Function(V) by) =>
        map.entries.fold(
          null,
          (best, entry) =>
              best == null || by(entry.value).compareTo(by(best.value)) > 0
              ? entry
              : best,
        );

    final whole = byGenre.values.fold(0.0, (sum, share) => sum + share);
    final genres = [
      for (final MapEntry(:key, :value) in byGenre.entries)
        (name: key, share: value / whole),
    ]..sort((a, b) => b.share.compareTo(a.share));
    final show = most(shows, (value) => value.count);
    final day = most(byDay, (value) => value);
    return WatchSummary(
      time: time,
      movies: movies,
      episodes: episodes,
      titles: titles.length,
      genres: genres,
      topShow: show == null
          ? null
          : (
              id: show.key,
              name: show.value.name,
              episodes: show.value.count,
            ),
      longestDay: day == null ? null : (day: day.key, time: day.value),
      busiestMonth: most(byMonth, (value) => value)?.key,
      first: first,
    );
  }
}
