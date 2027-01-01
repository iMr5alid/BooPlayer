import 'package:flutter/foundation.dart';
import 'package:server_core/server_core.dart';

import '../../playback/playback_info_sections.dart' show playbackResolutionName;
import '../../util/media_source_summary.dart' show mediaSourceStreams;
import '../models/aggregated_item.dart';
import '../utils/video_range_label.dart';

/// The same title in a file this device can play: another file of the item, or
/// the item another library has of it.
@immutable
class OtherCopy {
  final AggregatedItem item;
  final String sourceId;

  /// What it's in, such as Full HD.
  final String quality;

  const OtherCopy({
    required this.item,
    required this.sourceId,
    required this.quality,
  });
}

/// Looks for a file of [item] without what the device turned down in
/// [refused], the streams of the one that was going to play. [reasons] are the
/// server's, in small letters.
Future<OtherCopy?> findOtherCopy(
  MediaServerClient client,
  AggregatedItem item, {
  required String? refusedSourceId,
  required List<Map<String, dynamic>> refused,
  required Set<String> reasons,
}) async {
  final found = <(AggregatedItem, Map<String, dynamic>)>[];
  void take(AggregatedItem item) {
    for (final source in item.mediaSources) {
      if (source['Id'] != refusedSourceId &&
          canStandIn(source, refused: refused, reasons: reasons)) {
        found.add((item, source));
      }
    }
  }

  List<AggregatedItem> read(Map<String, dynamic> response) => [
    for (final raw in response['Items'] as List? ?? const [])
      if (raw is Map && raw['Id'] != null)
        AggregatedItem(
          id: '${raw['Id']}',
          serverId: item.serverId,
          rawData: raw.cast<String, dynamic>(),
        ),
  ];
  Future<AggregatedItem> all(String id) async => AggregatedItem(
    id: id,
    serverId: item.serverId,
    rawData: await client.itemsApi.getItem(id),
  );
  Future<List<AggregatedItem>> by(String ids, String type) async => read(
    await client.itemsApi.getItems(
      recursive: true,
      includeItemTypes: [type],
      collapseBoxSetItems: false,
      anyProviderIdEquals: ids,
      limit: 12,
      fields: 'ProviderIds,MediaSources,MediaStreams',
      enableTotalRecordCount: false,
    ),
  );

  final type = item.type;
  if (type != 'Movie' && type != 'Episode') return null;
  final whole = await all(item.id);
  take(whole);
  if (_idsOf(whole) case final ids? when found.isEmpty) {
    for (final other in await by(ids, type!)) {
      if (other.id != item.id && _isSame(whole, other)) take(other);
    }
  }
  // Episodes often have no numbers of their own, but their shows do.
  final show = whole.seriesId;
  if (found.isEmpty && type == 'Episode' && show != null) {
    final series = await all(show);
    final at = whole.indexNumber, of = whole.parentIndexNumber;
    if (_idsOf(series) case final ids? when at != null && of != null) {
      for (final other in await by(ids, 'Series')) {
        if (other.id == show || !_isSame(series, other)) continue;
        final seasons = read(await client.itemsApi.getSeasons(other.id));
        final season = seasons
            .where((one) => one.indexNumber == of)
            .firstOrNull;
        if (season == null) continue;
        final episodes = read(
          await client.itemsApi.getEpisodes(other.id, seasonId: season.id),
        );
        final episode = episodes
            .where((one) => one.indexNumber == at)
            .firstOrNull;
        if (episode != null) take(await all(episode.id));
      }
    }
  }
  if (found.isEmpty) return null;
  found.sort((a, b) => _worthOf(b.$2).compareTo(_worthOf(a.$2)));
  final (copy, source) = found.first;
  final video = _videoOf(source)!;
  return OtherCopy(
    item: copy,
    sourceId: '${source['Id']}',
    quality: switch (playbackResolutionName(
      _number(video['Width']),
      _number(video['Height']),
    )) {
      '1080p' => 'Full HD',
      '720p' => 'HD',
      final other => other,
    },
  );
}

/// Whether the file in [source] is free of every one of [reasons].
@visibleForTesting
bool canStandIn(
  Map<String, dynamic> source, {
  required List<Map<String, dynamic>> refused,
  required Set<String> reasons,
}) {
  final video = _videoOf(source);
  final was = refused.where((s) => s['Type'] == 'Video').firstOrNull;
  if (video == null || was == null) return false;
  bool same(String field) =>
      '${video[field]}'.toLowerCase() == '${was[field]}'.toLowerCase();
  final smaller = _sizeOf(video) < _sizeOf(was);
  return reasons.every(
    (reason) => switch (reason) {
      'videorangetypenotsupported' ||
      'videorangenotsupported' => videoRangeLabel(video) == 'SDR',
      'videocodecnotsupported' || 'videocodectagnotsupported' => !same('Codec'),
      'videoprofilenotsupported' || 'videobitdepthnotsupported' =>
        !same('Codec') || _number(video['BitDepth']) < _number(was['BitDepth']),
      'videolevelnotsupported' ||
      'videoresolutionnotsupported' ||
      'refframesnotsupported' => smaller,
      'videoframeratenotsupported' =>
        smaller || _rateOf(video) < _rateOf(was) - 1,
      'interlacedvideonotsupported' => video['IsInterlaced'] != true,
      'anamorphicvideonotsupported' => video['IsAnamorphic'] != true,
      // Sound and size don't cost the picture anything.
      _ => true,
    },
  );
}

Map<String, dynamic>? _videoOf(Map<String, dynamic> source) =>
    mediaSourceStreams(source).where((s) => s['Type'] == 'Video').firstOrNull;

int _number(Object? value) => value is num ? value.toInt() : 0;

int _sizeOf(Map<String, dynamic> video) =>
    _number(video['Width']) * _number(video['Height']);

double _rateOf(Map<String, dynamic> video) =>
    ((video['RealFrameRate'] ?? video['AverageFrameRate']) as num?)
        ?.toDouble() ??
    0;

/// The larger picture first, and of the same size the one with more to it.
int _worthOf(Map<String, dynamic> source) {
  final video = _videoOf(source);
  return (video == null ? 0 : _sizeOf(video) ~/ 1000) * 1000000 +
      _number(source['Bitrate']) ~/ 1000;
}

Map<String, String> _numbersOf(AggregatedItem item) => {
  for (final MapEntry(:key, :value)
      in (item.rawData['ProviderIds'] as Map? ?? const {}).entries)
    if (const {'imdb', 'tmdb', 'tvdb'}.contains('$key'.toLowerCase()) &&
        '${value ?? ''}'.isNotEmpty)
      '$key'.toLowerCase(): '$value'.toLowerCase(),
};

String? _idsOf(AggregatedItem item) {
  final numbers = _numbersOf(item);
  if (numbers.isEmpty) return null;
  return numbers.entries.map((one) => '${one.key}.${one.value}').join(',');
}

/// A server that ignores the question would answer with anything.
bool _isSame(AggregatedItem one, AggregatedItem other) {
  final numbers = _numbersOf(other);
  return _numbersOf(one).entries.any((id) => numbers[id.key] == id.value);
}
