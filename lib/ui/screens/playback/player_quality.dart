import 'package:flutter/foundation.dart';
import 'package:playback_core/playback_core.dart';
import 'package:server_core/server_core.dart';

import '../../../data/models/aggregated_item.dart';
import '../../../data/services/other_copy.dart';
import '../../../util/episode_playability.dart';
import '../../../util/season_queue_context.dart';

/// One line of the quality list in the player.
@immutable
class PlayerQuality {
  /// 4K, FHD and so on.
  final String name;

  /// A file of its own to change to, or null for the one that's playing.
  final TitleVersion? version;

  /// What the server brings the playing file down to, in Mbps, or null for the
  /// file as it is.
  final int? limitMbps;

  /// Whether this is what's on now.
  final bool current;

  const PlayerQuality({
    required this.name,
    required this.current,
    this.version,
    this.limitMbps,
  });

  bool get isOriginal => version == null && limitMbps == null;
}

/// The sizes a file can be brought down to, with what each needs in Mbps.
const _sizes = [('FHD', 10), ('HD', 4), ('SD', 2)];

/// How a size compares with the others, and the smallest for one that isn't
/// known by name.
int _rankOf(String name) => switch (name.split(' ').first) {
  '8K' => 6,
  '4K' => 5,
  '1440p' || '1440i' => 4,
  'FHD' || '1080i' => 3,
  'HD' || '720i' => 2,
  _ => 1,
};

/// What a viewer can watch in: the title's own files in [versions], the one
/// that's playing among them, and then the smaller sizes none of them has.
/// Sizes are all it says, since a rate means nothing to most.
///
/// [playing] is the size of the file that plays, [itemId] and [sourceId] say
/// which one it is, [rateBps] what it needs, and [limitMbps] the limit on it.
List<PlayerQuality> playerQualities({
  required String? playing,
  required String itemId,
  required String? sourceId,
  required int? rateBps,
  required int? limitMbps,
  List<TitleVersion> versions = const [],
}) {
  var own = versions.indexWhere(
    (one) => one.item.id == itemId && one.sourceId == sourceId,
  );
  // One that's as good as another was left out of the list.
  if (own < 0) own = versions.indexWhere((one) => one.name == playing);
  final named = own < 0 ? playing : versions[own].name;
  final file = PlayerQuality(name: named ?? '', current: limitMbps == null);
  final rank = named == null ? 3 : _rankOf(named);
  final there = {for (final one in versions) _rankOf(one.name)};
  return [
    if (own < 0) file,
    for (final (index, one) in versions.indexed)
      index == own
          ? file
          : PlayerQuality(name: one.name, version: one, current: false),
    for (final (name, mbps) in _sizes)
      if (_rankOf(name) < rank &&
          !there.contains(_rankOf(name)) &&
          mbps * 1000000 < (rateBps ?? 100000000))
        PlayerQuality(name: name, limitMbps: mbps, current: limitMbps == mbps),
  ];
}

/// Goes on with [version] from where [playing] has got to. An episode brings
/// the rest of its season along, so the next one is in the same quality.
Future<void> playVersion(
  PlaybackManager manager,
  MediaServerClient client,
  TitleVersion version, {
  required AggregatedItem playing,
  required Duration position,
}) async {
  final to = version.item;
  final queue = manager.queueService;
  var items = [...queue.items];
  var at = queue.currentIndex;
  if (to.id != playing.id) {
    final season = await _seasonOf(client, to);
    final inSeason = season.indexWhere((one) => one.id == to.id);
    // Something else may have come on in the meantime.
    final now = queue.currentItem;
    if (now is! AggregatedItem || now.id != playing.id) return;
    items = [...queue.items];
    at = queue.currentIndex;
    if (inSeason >= 0) {
      items = season;
      at = inSeason;
    } else {
      items[at] = to;
    }
  }
  manager.setBitrateOverride(null);
  await manager.playItems(
    items,
    startIndex: at,
    startPosition: position,
    mediaSourceId: version.sourceId,
    pinMediaSource: true,
    carryTrackSelections: true,
  );
}

Future<List<AggregatedItem>> _seasonOf(
  MediaServerClient client,
  AggregatedItem episode,
) async {
  final show = episode.seriesId, season = episode.seasonId;
  if (episode.type != 'Episode' || show == null || season == null) {
    return const [];
  }
  try {
    final found = await client.itemsApi
        .getEpisodes(
          show,
          seasonId: season,
          fields: '$kSeasonQueueEpisodeFields,Overview,People',
        )
        .timeout(const Duration(seconds: 6));
    return orderSeasonEpisodes(
      [
        for (final raw in found['Items'] as List? ?? const [])
          if (raw is Map && raw['Id'] != null)
            AggregatedItem(
              id: '${raw['Id']}',
              serverId: episode.serverId,
              rawData: raw.cast<String, dynamic>(),
            ),
      ].where(isEligibleNextEpisodeCandidate).toList(),
    );
  } catch (error) {
    debugPrint('[Quality] The rest of the season did not load: $error');
    return const [];
  }
}
