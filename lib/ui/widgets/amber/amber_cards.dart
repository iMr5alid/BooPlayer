import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi, PictureChoice;

import '../../../booplayer/artwork_choices.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../data/utils/quality_marks.dart';
import '../../../l10n/app_localizations.dart';
import '../../../util/item_watch_state.dart';
import '../../navigation/destinations.dart';
import '../bidi_text.dart';
import '../focus/context_menu_sheet.dart';
import '../logo_view.dart';
import '../merged_copy_picker.dart';
import '../offline_aware_image.dart';
import 'amber_quality.dart';

/// What was picked for [item], or for its show when it's an episode.
String? _picked(AggregatedItem item, String kind, int width) {
  final id = item.type == 'Episode' ? item.seriesId ?? item.id : item.id;
  return PictureChoice.of(id, kind, width);
}

/// The upright picture for [item]: its poster, or its show's for a season or
/// an episode.
String? amberPosterUrl(AggregatedItem item, ImageApi api, {int width = 400}) {
  // One that was picked shows even where the server has none.
  if (_picked(item, 'Primary', width) case final picked?) return picked;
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
  if (_picked(item, 'Backdrop', width) case final picked?) return picked;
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
  if (_picked(item, 'Logo', width) case final picked?) return picked;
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

/// The icon a library goes by.
IconData amberLibraryIcon(String? type) => switch (type) {
  'movies' => Icons.movie_outlined,
  'tvshows' => Icons.live_tv_rounded,
  'music' => Icons.music_note_rounded,
  'photos' => Icons.photo_outlined,
  'homevideos' => Icons.videocam_outlined,
  'playlists' => Icons.playlist_play_rounded,
  'boxsets' => Icons.collections_bookmark_outlined,
  _ => Icons.folder_outlined,
};

/// A length of time in short, such as "1h 25m", in the app's language.
String amberRuntime(AppLocalizations l10n, Duration time) {
  final hours = time.inHours;
  final minutes = time.inMinutes.remainder(60);
  final words = [
    if (hours > 0) l10n.runtimeHours(hours),
    if (minutes > 0 || hours == 0) l10n.runtimeMinutes(minutes),
  ].join(' ');
  // Kept together, or its numbers wander off in a line that reads the other
  // way.
  return '\u2068$words\u2069';
}

/// A title's poster by itself, for a page that writes its own words under it.
class AmberPosterArt extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;

  const AmberPosterArt({super.key, required this.item, required this.imageApi});

  @override
  Widget build(BuildContext context) => _AmberCardArt(
    imageUrl: amberPosterUrl(item, imageApi),
    title: item.name,
    aspectRatio: 2 / 3,
    sourceAspectRatio: 2 / 3,
    onTap: () => openAmberItem(context, item),
    onLongPress: () => unawaited(showContextMenu(context, item)),
  );
}

/// An upright picture with nothing to press.
class AmberPicture extends StatelessWidget {
  final String? imageUrl;
  final String title;

  const AmberPicture({super.key, required this.imageUrl, required this.title});

  @override
  Widget build(BuildContext context) => _AmberCardArt(
    imageUrl: imageUrl,
    title: title,
    aspectRatio: 2 / 3,
    sourceAspectRatio: 2 / 3,
    onTap: null,
    onLongPress: null,
  );
}

/// Says whether the remote stands on the card under it, for a row that keeps
/// the focus itself and hands it from card to card.
class AmberCardFocus extends InheritedWidget {
  final bool lit;

  const AmberCardFocus({super.key, required this.lit, required super.child});

  static bool? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AmberCardFocus>()?.lit;

  @override
  bool updateShouldNotify(AmberCardFocus oldWidget) => lit != oldWidget.lit;
}

/// Leaves room for the ring of a card that grows under a remote.
Widget _captionGap(BuildContext context) => SizedBox(
  height: AmberCardFocus.of(context) == null ? 7 : amberTvCaptionGap,
);

const double amberTvCaptionGap = 15;

Color _nameColor(BuildContext context) => AmberCardFocus.of(context) ?? false
    ? AppColorScheme.accent
    : AppColorScheme.onBackground;

/// The picture every card is made of, with a hairline edge and the ink of a
/// press over it. Under a remote it grows a little inside a gold ring.
class _AmberCardArt extends StatefulWidget {
  final String? imageUrl;
  final String title;
  final double aspectRatio;
  final double sourceAspectRatio;
  final List<Widget> overlays;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Recolors the picture, and nothing written on it.
  final Widget Function(Widget picture)? finish;

  /// What its waiting color is made from, when that isn't [title].
  final String? tintFor;

  const _AmberCardArt({
    required this.imageUrl,
    required this.title,
    this.tintFor,
    required this.aspectRatio,
    required this.sourceAspectRatio,
    required this.onTap,
    required this.onLongPress,
    this.finish,
    this.overlays = const [],
  });

  @override
  State<_AmberCardArt> createState() => _AmberCardArtState();
}

class _AmberCardArtState extends State<_AmberCardArt> {
  /// Focus of its own, on a page where every card takes it by itself.
  bool _focused = false;

  /// The dark line between the picture and its ring, and the ring.
  static const double _ringGap = 2.5;
  static const double _ringWidth = 3;

  @override
  Widget build(BuildContext context) {
    final lit = AmberCardFocus.of(context) ?? _focused;
    final radius = ThemeRegistry.active.borders.cardRadius;
    return AnimatedScale(
      scale: lit ? 1.05 : 1,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          _picture(context, radius),
          if (lit)
            Positioned.fill(
              left: -_ringGap - _ringWidth,
              top: -_ringGap - _ringWidth,
              right: -_ringGap - _ringWidth,
              bottom: -_ringGap - _ringWidth,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius:
                        radius + BorderRadius.circular(_ringGap + _ringWidth),
                    border: Border.all(
                      color: AppColorScheme.accent,
                      width: _ringWidth,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _picture(BuildContext context, BorderRadius radius) {
    final on = AppColorScheme.onBackground;
    final url = widget.imageUrl;
    final tint = _tint(widget.tintFor ?? widget.title);
    // The name stands in for art that's missing or didn't load.
    final placeholder = ColoredBox(
      color: tint,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: BidiText(
            widget.title,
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
      aspectRatio: widget.aspectRatio,
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            (widget.finish ?? (picture) => picture)(
              url == null
                  ? placeholder
                  : OfflineAwareImage(
                      imageUrl: url,
                      fit: BoxFit.cover,
                      sourceAspectRatio: widget.sourceAspectRatio,
                      placeholder: (_, _) => ColoredBox(color: tint),
                      errorWidget: (_, _, _) => placeholder,
                    ),
            ),
            ...widget.overlays,
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: on.withValues(alpha: 0.12)),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: widget.onTap,
                onLongPress: widget.onLongPress,
                onFocusChange: (focused) => setState(() => _focused = focused),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A quiet color of a title's own, to hold its place until its picture is in.
Color _tint(String title) {
  final sum = title.runes.fold(7, (sum, rune) => (sum * 31 + rune) & 0xFFFFFF);
  return HSLColor.fromAHSL(1, (sum % 360).toDouble(), 0.3, 0.2).toColor();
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

/// What a title is in, on the top corner of its card: 4K, FHD, Dolby Vision.
/// One film can be there twice, from two libraries, and this tells them apart.
class _CardQuality extends StatelessWidget {
  final AggregatedItem item;
  final double inset;

  const _CardQuality(this.item, {required this.inset});

  @override
  Widget build(BuildContext context) {
    final marks = switch (item.rawData[cardQualityKey]) {
      final List marks => marks.whereType<String>().toList(),
      _ => const <String>[],
    };
    if (marks.isEmpty) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: [
            AppColors.black.withValues(alpha: 0.5),
            AppColors.black.withValues(alpha: 0),
          ],
        ),
      ),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: Padding(
          padding: EdgeInsets.all(inset),
          child: AmberQuality(marks: marks, centered: false, soft: true),
        ),
      ),
    );
  }
}

/// Prints a picture in one gold, so the categories stand as one set whatever
/// film is on them.
class _GoldPrint extends StatelessWidget {
  final Widget child;

  const _GoldPrint({required this.child});

  // Grey by how bright each color looks, with a little more contrast.
  static const _grey = ColorFilter.matrix(<double>[
    0.238, 0.801, 0.081, 0, -15, //
    0.238, 0.801, 0.081, 0, -15,
    0.238, 0.801, 0.081, 0, -15,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.multiply,
    shaderCallback: (bounds) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFE0B25C), Color(0xFF78521C)],
    ).createShader(bounds),
    child: ColorFiltered(colorFilter: _grey, child: child),
  );
}

/// The dark foot of a gold picture, in its own brown rather than black.
class _GoldShade extends StatelessWidget {
  const _GoldShade();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [Color(0xDB0A0703), Color(0x400A0703), Color(0x000A0703)],
        stops: [0, 0.48, 0.7],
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

  /// Its place in a list of the most watched, written on the corner.
  final int? rank;

  /// The line under the name. The genre and the year, without one.
  final String? note;
  final VoidCallback? onChanged;

  /// Told as the title's page is opened.
  final VoidCallback? onOpened;

  const AmberPosterCard({
    super.key,
    required this.item,
    required this.imageApi,
    this.square = false,
    this.rank,
    this.note,
    this.onChanged,
    this.onOpened,
  });

  /// The room the two lines under the art take, before the text is scaled.
  static const double captionHeight = 46;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ArtworkChoices.instance,
    builder: (context, _) => _card(context),
  );

  Widget _card(BuildContext context) {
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
    final facts =
        note ??
        [
          if (item.type == 'Episode') ?item.seasonEpisodeLabel(l10n),
          if (item.type != 'Episode' && item.genres.isNotEmpty)
            item.genres.first,
          if (item.productionYear != null) '${item.productionYear}',
        ].join(' · ');
    final footNote = text.labelSmall?.copyWith(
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
          onTap: () {
            onOpened?.call();
            openAmberItem(context, item);
          },
          onLongPress: () =>
              unawaited(showContextMenu(context, item, onChanged: onChanged)),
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
                      Text(amberRuntime(l10n, left), style: footNote),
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
                    Text(l10n.watched, style: footNote),
                  ],
                ),
              ),
            if (rank case final rank?)
              _RankOnCard(rank: rank)
            else if (unplayed != null && unplayed > 0)
              PositionedDirectional(
                top: 7,
                end: 7,
                child: _CountBadge(count: unplayed),
              ),
          ],
        ),
        _captionGap(context),
        BidiText(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.bodyMedium?.copyWith(
            color: _nameColor(context),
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

/// A title's place, large on the top corner of its poster.
class _RankOnCard extends StatelessWidget {
  final int rank;

  const _RankOnCard({required this.rank});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: AlignmentDirectional.topEnd,
        end: AlignmentDirectional.center,
        colors: [
          AppColors.black.withValues(alpha: 0.6),
          AppColors.black.withValues(alpha: 0),
        ],
      ),
    ),
    child: Align(
      alignment: AlignmentDirectional.topEnd,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Text(
          '$rank',
          textScaler: TextScaler.noScaling,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            color: AppColors.white,
            fontSize: 28,
            height: 1.2,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ),
  );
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
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ArtworkChoices.instance,
    builder: (context, _) => _card(context),
  );

  Widget _card(BuildContext context) {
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
        l10n.timeRemaining(amberRuntime(l10n, left)),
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
            _CardQuality(item, inset: 11),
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
        _captionGap(context),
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

/// What to carry on with, on a TV: the name and the episode on the picture,
/// how long is left on its corner and how far in it is along its foot.
class AmberTvResumeCard extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;

  const AmberTvResumeCard({
    super.key,
    required this.item,
    required this.imageApi,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ArtworkChoices.instance,
    builder: (context, _) => _card(context),
  );

  Widget _card(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final episode = item.type == 'Episode';
    final title = episode ? item.seriesName ?? item.name : item.name;
    final progress = amberProgress(item);
    final runtime = item.runtime;
    final position = item.playbackPosition;
    final left = runtime != null && position != null && progress != null
        ? runtime - position
        : null;
    final still = item.primaryImageTag == null
        ? null
        : imageApi.getPrimaryImageUrl(
            item.id,
            maxWidth: 800,
            tag: item.primaryImageTag,
          );
    return _AmberCardArt(
      imageUrl: amberBackdropUrl(item, imageApi) ?? still,
      // The name is written on it either way.
      title: '',
      tintFor: title,
      aspectRatio: 16 / 9,
      sourceAspectRatio: 16 / 9,
      onTap: null,
      onLongPress: null,
      overlays: [
        const _FootShade(),
        _CardQuality(item, inset: 9),
        if (left != null && left > Duration.zero)
          PositionedDirectional(
            top: 7,
            end: 7,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.black.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                child: Text(
                  amberRuntime(l10n, left),
                  style: text.labelSmall?.copyWith(
                    color: AppColors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        PositionedDirectional(
          start: 11,
          end: 11,
          bottom: progress == null ? 9 : 17,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (episode)
                if (item.seasonEpisodeLabel(l10n) case final label?)
                  Text(
                    label,
                    style: text.labelSmall?.copyWith(
                      color: AppColors.white.withValues(alpha: 0.8),
                      height: 1.3,
                    ),
                  ),
              BidiText(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium?.copyWith(
                  color: AppColors.white,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        if (progress != null)
          PositionedDirectional(
            start: 11,
            end: 11,
            bottom: 9,
            child: AmberProgressLine(value: progress),
          ),
      ],
    );
  }
}

/// A wide card for a title: its backdrop with the logo on it, and its name
/// over a line that says why it's here or what it is.
class AmberWideCard extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;

  /// The line under the name. What the title is, without one.
  final String? note;

  const AmberWideCard({
    super.key,
    required this.item,
    required this.imageApi,
    this.note,
  });

  static const double captionHeight = 46;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ArtworkChoices.instance,
    builder: (context, _) => _card(context),
  );

  Widget _card(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final backdrop = amberBackdropUrl(item, imageApi);
    final logo = backdrop == null ? null : amberLogoUrl(item, imageApi);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _AmberCardArt(
          imageUrl: backdrop ?? amberPosterUrl(item, imageApi, width: 800),
          title: item.name,
          aspectRatio: 16 / 9,
          sourceAspectRatio: 16 / 9,
          onTap: () => openAmberItem(context, item),
          onLongPress: () => unawaited(showContextMenu(context, item)),
          overlays: [
            if (logo != null) ...[
              const _FootShade(alpha: 0.7),
              PositionedDirectional(
                start: 14,
                bottom: 12,
                child: LogoView(imageUrl: logo, maxWidth: 130, maxHeight: 48),
              ),
            ],
          ],
        ),
        _captionGap(context),
        BidiText(
          item.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.bodyMedium?.copyWith(
            color: _nameColor(context),
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        ),
        Text(
          note ??
              [
                item.type == 'Series' ? l10n.homeKindSeries : l10n.movie,
                if (item.productionYear != null) '${item.productionYear}',
                ...item.genres.take(1),
              ].join(' · '),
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

/// A wide card for many titles at once, with its name and how many on it.
class AmberTileCard extends StatelessWidget {
  final String name;
  final String? note;
  final AggregatedItem? face;
  final ImageApi imageApi;
  final VoidCallback onTap;

  const AmberTileCard({
    super.key,
    required this.name,
    required this.note,
    required this.face,
    required this.imageApi,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final face = this.face;
    final shadow = [
      Shadow(color: AppColors.black.withValues(alpha: 0.6), blurRadius: 10),
    ];
    return Semantics(
      button: true,
      label: [name, ?note].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: _AmberCardArt(
        imageUrl: face == null
            ? null
            : amberBackdropUrl(face, imageApi) ??
                  amberPosterUrl(face, imageApi, width: 800),
        // The name is written on it either way.
        title: '',
        tintFor: name,
        aspectRatio: 16 / 9,
        sourceAspectRatio: 16 / 9,
        onTap: onTap,
        onLongPress: null,
        finish: (picture) => _GoldPrint(child: picture),
        overlays: [
          const _GoldShade(),
          PositionedDirectional(
            start: 14,
            end: 14,
            bottom: 11,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BidiText(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleLarge?.copyWith(
                    color: AppColors.white,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                    shadows: shadow,
                  ),
                ),
                if (note case final note?)
                  Text(
                    note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(
                      color: AppColors.white.withValues(alpha: 0.8),
                      height: 1.4,
                      shadows: shadow,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
