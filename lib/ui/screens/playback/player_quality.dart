import 'package:flutter/foundation.dart';
import 'package:playback_core/playback_core.dart';

import '../../../data/models/aggregated_item.dart';
import '../../../data/services/other_copy.dart';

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

/// Marks a file that stands in for an episode in the queue, with the id of the
/// one it took the place of.
const _listedAs = '__booListedAs';

/// [item] the way its season lists it, for one that [playVersion] changed.
AggregatedItem asListed(AggregatedItem item) =>
    switch (item.rawData[_listedAs]) {
      final String id => AggregatedItem(
        id: id,
        serverId: item.serverId,
        rawData: item.rawData,
      ),
      _ => item,
    };

/// [to] in the place of [playing]. An episode keeps to the show it was opened
/// from, so the next ones come from there.
@visibleForTesting
AggregatedItem standIn(AggregatedItem to, AggregatedItem playing) {
  final listed = asListed(playing).id;
  if (to.type != 'Episode' || to.id == listed) return to;
  return AggregatedItem(
    id: to.id,
    serverId: to.serverId,
    rawData: {
      ...to.rawData,
      for (final key in const ['SeriesId', 'SeasonId', 'ParentId'])
        key: ?playing.rawData[key],
      _listedAs: listed,
    },
  );
}

/// Goes on with [version] from where [playing] has got to. Only what's on
/// changes: the rest of the queue plays as it would have.
Future<void> playVersion(
  PlaybackManager manager,
  TitleVersion version, {
  required AggregatedItem playing,
  required Duration position,
}) {
  final queue = manager.queueService;
  final at = queue.currentIndex;
  final items = [...queue.items];
  if (version.item.id != playing.id) items[at] = standIn(version.item, playing);
  manager.setBitrateOverride(null);
  return manager.playItems(
    items,
    startIndex: at,
    startPosition: position,
    mediaSourceId: version.sourceId,
    pinMediaSource: true,
    carryTrackSelections: true,
  );
}
