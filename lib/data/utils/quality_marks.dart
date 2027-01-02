import '../../util/media_source_summary.dart';
import '../models/aggregated_item.dart';
import 'video_range_label.dart';

/// The size of a file's picture by the name it goes by, or null when the
/// server didn't say.
String? resolutionFromStreams(List<Map<String, dynamic>> streams) {
  final video = streams.where((s) => s['Type'] == 'Video').firstOrNull;
  if (video == null) {
    return null;
  }
  final width = video['Width'] as int?;
  final height = video['Height'] as int?;
  if (width == null || height == null || width <= 0 || height <= 0) {
    return null;
  }

  final interlaced = video['IsInterlaced'] == true;
  final suffix = interlaced ? 'i' : 'p';

  if (width >= 7600 || height >= 4300) return '8K';
  if (width >= 3800 || height >= 2000) return '4K';
  if (width >= 2500 || height >= 1400) return '1440$suffix';
  if (width >= 1800 || height >= 1000) return '1080$suffix';
  if (width >= 1200 || height >= 700) return '720$suffix';
  if (width >= 600 || height >= 400) return '480$suffix';
  return 'SD';
}

/// The size of a file's picture by the short name the app gives it.
String? qualitySizeOf(List<Map<String, dynamic>> streams) =>
    _shortSize(resolutionFromStreams(streams));

String? _shortSize(String? resolution) => switch (resolution) {
  '1080p' => 'FHD',
  '720p' => 'HD',
  _ => resolution,
};

/// How good a file is, as the marks it's known by: the size of the picture,
/// its range and its sound. Plain stereo and a plain range go unsaid.
List<String> amberQualityOf({
  required String? resolution,
  Map<String, dynamic>? video,
  Map<String, dynamic>? audio,
}) {
  final range = video == null ? 'SDR' : videoRangeLabel(video);
  final size = _shortSize(resolution);
  return [?size, if (range != 'SDR') range, ?_soundOf(audio)];
}

/// The marks of the first file of [item], or none when the server didn't say.
List<String> amberQualityOfItem(AggregatedItem item) {
  final source = item.mediaSources.firstOrNull;
  if (source == null) return const [];
  final streams = mediaSourceStreams(source);
  final audio = streams.where((s) => s['Type'] == 'Audio');
  return amberQualityOf(
    resolution: resolutionFromStreams(streams),
    video: streams.where((s) => s['Type'] == 'Video').firstOrNull,
    audio:
        audio
            .where((s) => s['Index'] == source['DefaultAudioStreamIndex'])
            .firstOrNull ??
        audio.firstOrNull,
  );
}

String? _soundOf(Map<String, dynamic>? stream) {
  if (stream == null) return null;
  final named = [
    stream['Profile'],
    stream['DisplayTitle'],
    stream['Title'],
  ].join(' ').toLowerCase();
  if (named.contains('atmos')) return 'Dolby Atmos';
  if (named.contains('dts:x') || named.contains('dts-x')) return 'DTS:X';
  final channels = (stream['Channels'] as num?)?.toInt() ?? 0;
  return channels >= 8
      ? '7.1'
      : channels >= 6
      ? '5.1'
      : null;
}

/// Where a row keeps the marks of each of its titles.
const cardQualityKey = 'CardQuality';

/// A row's [response] with the streams of each title turned into the marks for
/// its picture. The streams themselves are left behind: a title can have dozens
/// of subtitles, which a card never shows. The maps that came in aren't
/// touched, since a download's own are handed out as they're kept.
Map<String, dynamic> withCardQuality(Map<String, dynamic> response) {
  final items = response['Items'];
  if (items is! List) return response;
  return {
    ...response,
    'Items': [
      for (final item in items)
        item is Map<String, dynamic> && item['MediaStreams'] is List
            ? _marked(item)
            : item,
    ],
  };
}

Map<String, dynamic> _marked(Map<String, dynamic> item) {
  final streams = (item['MediaStreams'] as List)
      .whereType<Map<String, dynamic>>()
      .toList();
  final marks = amberQualityOf(
    resolution: resolutionFromStreams(streams),
    video: streams.where((s) => s['Type'] == 'Video').firstOrNull,
  );
  return {
    for (final MapEntry(:key, :value) in item.entries)
      if (key != 'MediaStreams') key: value,
    if (marks.isNotEmpty) cardQualityKey: marks,
  };
}
