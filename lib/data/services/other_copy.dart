import 'package:flutter/foundation.dart';
import 'package:server_core/server_core.dart';

import '../../playback/playback_info_sections.dart' show playbackResolutionName;
import '../../util/media_source_summary.dart' show mediaSourceStreams;
import '../models/aggregated_item.dart';
import '../utils/quality_marks.dart';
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
  final type = item.type;
  if (type != 'Movie' && type != 'Episode') return null;
  await for (final copy in _Copies(client, item.serverId).of(item)) {
    // Another file of the same item is as close as it gets, and so on out.
    if (found.isNotEmpty && found.last.$1.id == item.id) break;
    for (final source in copy.mediaSources) {
      if (source['Id'] != refusedSourceId &&
          canStandIn(source, refused: refused, reasons: reasons)) {
        found.add((copy, source));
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

/// Goes through the copies of a title on one server.
class _Copies {
  final MediaServerClient client;
  final String serverId;

  const _Copies(this.client, this.serverId);

  List<AggregatedItem> read(Map<String, dynamic> response) => [
    for (final raw in response['Items'] as List? ?? const [])
      if (raw is Map && raw['Id'] != null)
        AggregatedItem(
          id: '${raw['Id']}',
          serverId: serverId,
          rawData: raw.cast<String, dynamic>(),
        ),
  ];

  Future<AggregatedItem> whole(String id) async => AggregatedItem(
    id: id,
    serverId: serverId,
    rawData: await client.itemsApi.getItem(id),
  );

  /// Everything else the server has that's the same title as [one]. Libraries
  /// often fill in different numbers for it, or none, and then it's known by
  /// its name and year.
  Future<List<AggregatedItem>> others(AggregatedItem one, String type) async {
    const fields = 'ProviderIds,OriginalTitle,MediaSources,MediaStreams';
    List<AggregatedItem> same(
      Map<String, dynamic> response,
      bool Function(AggregatedItem one, AggregatedItem other) isSame,
    ) => [
      for (final other in read(response))
        if (other.id != one.id && isSame(one, other)) other,
    ];
    if (_idsOf(one) case final ids?) {
      final found = same(
        await client.itemsApi.getItems(
          recursive: true,
          includeItemTypes: [type],
          collapseBoxSetItems: false,
          anyProviderIdEquals: ids,
          limit: 12,
          fields: fields,
          enableTotalRecordCount: false,
        ),
        _isSame,
      );
      if (found.isNotEmpty) return found;
    }
    // By the name it has there, and not the one it's shown under here.
    final name = '${one.rawData['Name'] ?? ''}'.trim();
    final year = one.productionYear;
    // An episode's name says little by itself.
    if (type == 'Episode' || name.isEmpty || year == null) return const [];
    return same(
      await client.itemsApi.getItems(
        recursive: true,
        includeItemTypes: [type],
        collapseBoxSetItems: false,
        searchTerm: name,
        years: [year],
        limit: 12,
        fields: fields,
        enableTotalRecordCount: false,
      ),
      _isNamedSame,
    );
  }

  /// [item] as the server has it, and then what other libraries have of it.
  Stream<AggregatedItem> of(AggregatedItem item) async* {
    final self = await whole(item.id);
    yield self;
    final type = item.type!;
    final found = await others(self, type);
    yield* Stream.fromIterable(found);
    // Episodes often have no numbers of their own, but their shows do.
    final show = self.seriesId;
    if (found.isNotEmpty || type != 'Episode' || show == null) return;
    final at = self.indexNumber, season = self.parentIndexNumber;
    if (at == null || season == null) return;
    for (final other in await others(await whole(show), 'Series')) {
      final found = read(await client.itemsApi.getSeasons(other.id))
          .where((one) => one.indexNumber == season)
          .firstOrNull;
      if (found == null) continue;
      final episode =
          read(
                await client.itemsApi.getEpisodes(
                  other.id,
                  seasonId: found.id,
                ),
              )
              .where((one) => one.indexNumber == at)
              .firstOrNull;
      if (episode != null) yield await whole(episode.id);
    }
  }
}

/// One of the files a title can be watched in.
@immutable
class TitleVersion {
  final AggregatedItem item;

  /// Null for a show, which has many.
  final String? sourceId;

  /// What tells it from the others: 4K, FHD, or 4K HDR10 beside another 4K.
  final String name;

  const TitleVersion({
    required this.item,
    required this.sourceId,
    required this.name,
  });
}

/// Every quality [item] is there in, the best first: its own files, and the
/// ones another library has of it. One of each is enough, and the file with
/// [current] goes before others as good as it. Empty for a title that's only
/// there in one.
Future<List<TitleVersion>> findVersions(
  MediaServerClient client,
  AggregatedItem item, {
  String? current,
}) async {
  final copies = _Copies(client, item.serverId);
  final found = <(AggregatedItem, String?, Map<String, dynamic>)>[];
  switch (item.type) {
    case 'Movie' || 'Episode':
      await for (final copy in copies.of(item)) {
        for (final source in copy.mediaSources) {
          if (_videoOf(source) != null) {
            found.add((copy, '${source['Id']}', source));
          }
        }
      }
    case 'Series':
      final shows = [await copies.whole(item.id)];
      shows.addAll(await copies.others(shows.first, 'Series'));
      if (shows.length < 2) return const [];
      // A show is in what its first episode is in.
      final firsts = await Future.wait([
        for (final show in shows)
          client.itemsApi
              .getItems(
                parentId: show.id,
                includeItemTypes: const ['Episode'],
                recursive: true,
                fields: 'MediaSources,MediaStreams',
                limit: 1,
                enableTotalRecordCount: false,
              )
              .then(copies.read),
      ]);
      for (final (index, show) in shows.indexed) {
        final source = firsts[index].firstOrNull?.mediaSources.firstOrNull;
        if (source != null && _videoOf(source) != null) {
          found.add((show, null, source));
        }
      }
    default:
      return const [];
  }
  bool isCurrent((AggregatedItem, String?, Map<String, dynamic>) one) =>
      one.$1.id == item.id && (current == null || one.$2 == current);
  final order = {for (final (index, one) in found.indexed) one: index};
  found.sort((a, b) {
    final (first, second) = (isCurrent(a), isCurrent(b));
    return first == second
        ? order[a]!.compareTo(order[b]!)
        : first
        ? -1
        : 1;
  });

  final byLook = <String, (AggregatedItem, String?, Map<String, dynamic>)>{};
  final sizes = <String, int>{};
  String sizeOf(Map<String, dynamic> source) =>
      switch (resolutionFromStreams(mediaSourceStreams(source))) {
        '1080p' => 'FHD',
        '720p' => 'HD',
        final other => other ?? '',
      };
  for (final one in found) {
    final size = sizeOf(one.$3);
    final range = videoRangeLabel(_videoOf(one.$3)!);
    if (size.isEmpty || byLook.containsKey('$size $range')) continue;
    byLook['$size $range'] = one;
    sizes[size] = (sizes[size] ?? 0) + 1;
  }
  if (byLook.length < 2) return const [];
  final best = byLook.entries.toList()
    ..sort((a, b) => _worthOf(b.value.$3).compareTo(_worthOf(a.value.$3)));
  return [
    for (final MapEntry(:key, value: (item, source, file)) in best)
      TitleVersion(
        item: item,
        sourceId: source,
        name: sizes[sizeOf(file)] == 1 ? sizeOf(file) : key,
      ),
  ];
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

/// Goes by what a title is called when the libraries don't number it alike.
/// Two that are numbered by the same place as different titles are different.
bool _isNamedSame(AggregatedItem one, AggregatedItem other) {
  final numbers = _numbersOf(other);
  if (_numbersOf(one).keys.any(numbers.containsKey)) return false;
  Set<String> namesOf(AggregatedItem item) => {
    for (final name in [item.rawData['Name'], item.rawData['OriginalTitle']])
      if (name is String)
        if (_plain(name) case final plain when plain.isNotEmpty) plain,
  };
  return one.productionYear == other.productionYear &&
      namesOf(one).intersection(namesOf(other)).isNotEmpty;
}

/// A name without what one library writes and another leaves out.
String _plain(String name) => name
    .toLowerCase()
    .replaceAll(RegExp(r'[\(\[](4k|uhd|hdr|1080p|2160p|\d{4})[\)\]]'), '')
    .replaceAll(RegExp(r'\b(4k|uhd|1080p|2160p)\b'), '')
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '');
