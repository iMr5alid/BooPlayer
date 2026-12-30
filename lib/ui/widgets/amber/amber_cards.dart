import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi;

import '../../../data/models/aggregated_item.dart';
import '../../../l10n/app_localizations.dart';
import '../../../util/item_watch_state.dart';
import '../../../util/playback_time_label.dart';
import '../../navigation/destinations.dart';
import '../bidi_text.dart';
import '../focus/context_menu_sheet.dart';
import '../logo_view.dart';
import '../merged_copy_picker.dart';
import '../offline_aware_image.dart';

/// The upright picture for [item]: its poster, or its show's for a season or
/// an episode.
String? amberPosterUrl(AggregatedItem item, ImageApi api, {int width = 400}) {
  final showId = item.seriesId;
  final showTag = item.seriesPrimaryImageTag;
  if (item.type == 'Episode' && showId != null && showTag != null) {
    return api.getPrimaryImageUrl(showId, maxWidth: width, tag: showTag);
  }
  final tag = item.primaryImageTag;
  if (tag != null) {
    return api.getPrimaryImageUrl(item.id, maxWidth: width, tag: tag);
  }
  if (showId != null && showTag != null) {
    return api.getPrimaryImageUrl(showId, maxWidth: width, tag: showTag);
  }
  return null;
}

/// The backdrop for [item], or its show's.
String? amberBackdropUrl(AggregatedItem item, ImageApi api, {int width = 800}) {
  if (item.backdropImageTags.isNotEmpty) {
    return api.getBackdropImageUrl(
      item.id,
      maxWidth: width,
      tag: item.backdropImageTags.first,
    );
  }
  final parentId = item.parentBackdropItemId;
  if (parentId != null && item.parentBackdropImageTags.isNotEmpty) {
    return api.getBackdropImageUrl(
      parentId,
      maxWidth: width,
      tag: item.parentBackdropImageTags.first,
    );
  }
  return null;
}

/// The logo for [item], or its show's.
String? amberLogoUrl(AggregatedItem item, ImageApi api, {int width = 600}) {
  if (item.logoImageTag case final tag?) {
    return api.getLogoImageUrl(item.id, maxWidth: width, tag: tag);
  }
  final showId = item.parentLogoItemId ?? item.seriesId;
  final showTag = item.seriesLogoImageTag;
  if (showId == null || showTag == null) return null;
  return api.getLogoImageUrl(showId, maxWidth: width, tag: showTag);
}

/// How much of [item] has been watched, from 0 to 1, or null when it isn't
/// partway.
double? amberProgress(AggregatedItem item) {
  // A show counts its episodes left instead.
  if (item.type == 'Series' || item.type == 'Season') return null;
  if (!watchStateOf(item).hasProgress) return null;
  final percent = item.playedPercentage;
  if (percent != null && percent > 0) return (percent / 100).clamp(0.02, 1.0);
  final runtime = item.runtime;
  final position = item.playbackPosition;
  if (runtime == null || position == null || runtime <= Duration.zero) {
    return null;
  }
  return (position.inMilliseconds / runtime.inMilliseconds).clamp(0.02, 1.0);
}

/// Opens [item]'s own page, first asking which server when several hold it.
void openAmberItem(BuildContext context, AggregatedItem item) {
  unawaited(
    openPickedCopy(
      context,
      item,
      (copy) => context.push(
        Destinations.itemOrPhoto(
          copy.id,
          serverId: copy.serverId,
          type: copy.type,
          channelId: copy.channelId,
        ),
        extra: copy,
      ),
    ),
  );
}

/// The picture every card is made of, with a hairline edge and the ink of a
/// press over it.
class _AmberCardArt extends StatelessWidget {
  final String? imageUrl;
  final String title;
  final double aspectRatio;
  final double sourceAspectRatio;
  final List<Widget> overlays;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _AmberCardArt({
    required this.imageUrl,
    required this.title,
    required this.aspectRatio,
    required this.sourceAspectRatio,
    required this.onTap,
    required this.onLongPress,
    this.overlays = const [],
  });

  @override
  Widget build(BuildContext context) {
    final radius = ThemeRegistry.active.borders.cardRadius;
    final on = AppColorScheme.onBackground;
    final url = imageUrl;
    // The name stands in for art that's missing or didn't load.
    final placeholder = ColoredBox(
      color: AppColorScheme.surfaceVariant,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: BidiText(
            title,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: on.withValues(alpha: 0.7),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (url == null)
              placeholder
            else
              OfflineAwareImage(
                imageUrl: url,
                fit: BoxFit.cover,
                sourceAspectRatio: sourceAspectRatio,
                placeholder: (_, _) =>
                    ColoredBox(color: AppColorScheme.surfaceVariant),
                errorWidget: (_, _, _) => placeholder,
              ),
            ...overlays,
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: on.withValues(alpha: 0.12)),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: onTap, onLongPress: onLongPress),
            ),
          ],
        ),
      ),
    );
  }
}

/// Darkens the foot of a card so what's written there reads on any art.
class _FootShade extends StatelessWidget {
  final double alpha;

  const _FootShade({this.alpha = 0.85});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.center,
        colors: [
          AppColors.black.withValues(alpha: alpha),
          AppColors.black.withValues(alpha: 0),
        ],
      ),
    ),
  );
}

/// The thin line for how much has been watched.
class AmberProgressLine extends StatelessWidget {
  final double value;

  const AmberProgressLine({super.key, required this.value});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(2),
    child: LinearProgressIndicator(
      value: value,
      minHeight: 4,
      color: AppColorScheme.accent,
      backgroundColor: AppColorScheme.onBackground.withValues(alpha: 0.28),
    ),
  );
}

/// A poster with its name and "genre · year" under it. One that was started
/// or watched says so on its foot.
class AmberPosterCard extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;
  final bool square;
  final VoidCallback? onChanged;

  const AmberPosterCard({
    super.key,
    required this.item,
    required this.imageApi,
    this.square = false,
    this.onChanged,
  });

  /// The room the two lines under the art take, before the text is scaled.
  static const double captionHeight = 46;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final progress = amberProgress(item);
    final watched = progress == null && watchStateOf(item).isFullyWatched;
    final left = item.runtime == null || item.playbackPosition == null
        ? null
        : item.runtime! - item.playbackPosition!;
    final unplayed = item.type == 'Series' && !watched
        ? item.unplayedItemCount
        : null;
    final title = item.type == 'Episode'
        ? item.seriesName ?? item.name
        : item.name;
    final facts = [
      if (item.type == 'Episode') ?item.seasonEpisodeLabel(l10n),
      if (item.type != 'Episode' && item.genres.isNotEmpty) item.genres.first,
      if (item.productionYear != null) '${item.productionYear}',
    ].join(' · ');
    final note = text.labelSmall?.copyWith(
      color: AppColors.white,
      fontWeight: FontWeight.w600,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _AmberCardArt(
          imageUrl: amberPosterUrl(item, imageApi),
          title: title,
          aspectRatio: square ? 1 : 2 / 3,
          sourceAspectRatio: square ? 1 : 2 / 3,
          onTap: () => openAmberItem(context, item),
          onLongPress: () => unawaited(
            showContextMenu(context, item, onChanged: onChanged),
          ),
          overlays: [
            if (progress != null || watched) const _FootShade(),
            if (progress != null)
              PositionedDirectional(
                start: 10,
                end: 10,
                bottom: 10,
                child: Row(
                  spacing: 8,
                  children: [
                    Expanded(child: AmberProgressLine(value: progress)),
                    if (left != null && left > Duration.zero)
                      Text(formatRuntimeShort(left), style: note),
                  ],
                ),
              ),
            if (watched)
              PositionedDirectional(
                start: 10,
                bottom: 8,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: AppColorScheme.accent,
                    ),
                    Text(l10n.watched, style: note),
                  ],
                ),
              ),
            if (unplayed != null && unplayed > 0)
              PositionedDirectional(
                top: 7,
                end: 7,
                child: _CountBadge(count: unplayed),
              ),
          ],
        ),
        const SizedBox(height: 7),
        BidiText(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.bodyMedium?.copyWith(
            color: on,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        ),
        if (facts.isNotEmpty)
          Text(
            facts,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall?.copyWith(
              color: on.withValues(alpha: 0.55),
              height: 1.3,
            ),
          ),
      ],
    );
  }
}

/// How many episodes are left to watch.
class _CountBadge extends StatelessWidget {
  final int count;

  const _CountBadge({required this.count});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColorScheme.accent,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: AppColorScheme.onAccent,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

/// A wide card for a title to carry on with: its backdrop, the logo over it,
/// how far in it is and how long is left.
class AmberResumeCard extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;
  final VoidCallback? onTap;
  final VoidCallback? onChanged;

  const AmberResumeCard({
    super.key,
    required this.item,
    required this.imageApi,
    this.onTap,
    this.onChanged,
  });

  static const double captionHeight = 46;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final episode = item.type == 'Episode';
    final title = episode ? item.seriesName ?? item.name : item.name;
    final progress = amberProgress(item);
    final runtime = item.runtime;
    final position = item.playbackPosition;
    final left = runtime != null && position != null && progress != null
        ? runtime - position
        : null;
    final facts = [
      if (episode) ?item.seasonEpisodeLabel(l10n),
      if (episode) item.name,
      if (left != null && left > Duration.zero)
        l10n.timeRemaining(formatRuntimeShort(left)),
    ].join(' · ');
    final backdrop = amberBackdropUrl(item, imageApi);
    final logo = backdrop == null ? null : amberLogoUrl(item, imageApi);
    final still = item.primaryImageTag == null
        ? null
        : imageApi.getPrimaryImageUrl(
            item.id,
            maxWidth: 800,
            tag: item.primaryImageTag,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _AmberCardArt(
          imageUrl: backdrop ?? still,
          title: title,
          aspectRatio: 16 / 9,
          sourceAspectRatio: 16 / 9,
          onTap: onTap ?? () => openAmberItem(context, item),
          onLongPress: () => unawaited(
            showContextMenu(
              context,
              item,
              onChanged: onChanged,
              isContinueWatchingOrNextUp: true,
            ),
          ),
          overlays: [
            const _FootShade(alpha: 0.75),
            if (logo != null)
              PositionedDirectional(
                start: 14,
                bottom: progress == null ? 14 : 26,
                child: LogoView(imageUrl: logo, maxWidth: 130, maxHeight: 44),
              ),
            if (progress != null)
              PositionedDirectional(
                start: 14,
                end: 14,
                bottom: 12,
                child: AmberProgressLine(value: progress),
              ),
          ],
        ),
        const SizedBox(height: 7),
        BidiText(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.bodyMedium?.copyWith(
            color: on,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        ),
        if (facts.isNotEmpty)
          BidiText(
            facts,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall?.copyWith(
              color: on.withValues(alpha: 0.55),
              height: 1.3,
            ),
          ),
      ],
    );
  }
}
