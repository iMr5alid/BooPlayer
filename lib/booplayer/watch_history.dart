import '../data/models/aggregated_item.dart';

/// A film, or what was watched of one season of a show, as one line.
class WatchedStretch {
  /// The film or the show. An episode of a show the server no longer has
  /// stands for itself.
  final AggregatedItem title;
  final int? season;

  /// The numbers of the episodes, each once, lowest first. Ones the server
  /// has no number for are only in [count].
  final List<int> episodes;
  final int count;

  /// When the last of it was watched.
  final DateTime? at;

  const WatchedStretch({
    required this.title,
    required this.season,
    required this.episodes,
    required this.count,
    required this.at,
  });

  bool get isFilm => count == 0;

  /// Whether the episodes follow on from each other with none missed.
  bool get isRun =>
      episodes.isNotEmpty &&
      episodes.length == count &&
      episodes.last - episodes.first == episodes.length - 1;
}

/// Puts the episodes in [watched], the newest first, together by their season.
/// A season stands where the last of it was watched. [shows] are by their id.
List<WatchedStretch> historyOf(
  Iterable<AggregatedItem> watched, {
  Map<String, AggregatedItem> shows = const {},
}) {
  final found = <Object, List<AggregatedItem>>{};
  for (final item in watched) {
    final key = item.type == 'Episode'
        ? (item.seriesId ?? item.seriesName, item.parentIndexNumber)
        : item.id;
    (found[key] ??= []).add(item);
  }
  return [
    for (final items in found.values)
      if (items.first case final newest)
        newest.type == 'Episode'
            ? WatchedStretch(
                title: shows[newest.seriesId] ?? newest,
                season: newest.parentIndexNumber,
                episodes: {for (final item in items) ?item.indexNumber}.toList()
                  ..sort(),
                count: items.length,
                at: newest.lastPlayedDate?.toLocal(),
              )
            : WatchedStretch(
                title: newest,
                season: null,
                episodes: const [],
                count: 0,
                at: newest.lastPlayedDate?.toLocal(),
              ),
  ];
}
