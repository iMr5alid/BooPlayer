import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi, PictureChoice;

import '../../../booplayer/genre_names.dart';
import '../../../booplayer/artwork_choices.dart';
import '../../../booplayer/boo_icons.dart';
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
import 'amber_logo.dart';
import 'amber_about.dart';
import 'amber_quality.dart';
import 'amber_surface.dart';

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

/// The line under a poster in a library: its year and how long it is. Short
/// enough to be read whole under a phone's small poster.
String? amberLibraryCaption(AppLocalizations l10n, AggregatedItem item) {
  final runtime = item.runtime;
  final words = [
    if (item.productionYear != null) '${item.productionYear}',
    // Servers often send a series with a length of 0.
    if (runtime != null && runtime.inMinutes > 0) amberRuntime(l10n, runtime),
  ];
  return words.isEmpty ? null : words.join(' · ');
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

  /// Whether the card stands open, which shows where the remote is without a
  /// ring around it.
  final bool open;

  const AmberCardFocus({
    super.key,
    required this.lit,
    this.open = false,
    required super.child,
  });

  static bool? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AmberCardFocus>()?.lit;

  static bool isOpen(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AmberCardFocus>()?.open ??
      false;

  @override
  bool updateShouldNotify(AmberCardFocus oldWidget) =>
      lit != oldWidget.lit || open != oldWidget.open;
}

/// Tells the cards under it that they change size with the row they're in.
/// What's on their pictures is laid out once, for a card [width] wide, and
/// goes along with the picture from there.
class AmberCardSizes extends InheritedWidget {
  final double width;

  /// How many times that wide they get.
  final double most;

  const AmberCardSizes({
    super.key,
    required this.width,
    required this.most,
    required super.child,
  });

  static AmberCardSizes? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AmberCardSizes>();

  @override
  bool updateShouldNotify(AmberCardSizes oldWidget) =>
      width != oldWidget.width || most != oldWidget.most;
}

/// Says that the cards under it are the large ones, whose words are larger.
class AmberLargeWords extends InheritedWidget {
  final bool large;

  const AmberLargeWords({super.key, required this.large, required super.child});

  /// How much larger they are.
  static const double by = 1.2;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AmberLargeWords>()?.large ??
          false
      ? by
      : 1;

  @override
  bool updateShouldNotify(AmberLargeWords oldWidget) =>
      large != oldWidget.large;
}

const double amberTvCaptionGap = 15;

/// The two lines under a card's picture.
class _Caption extends StatelessWidget {
  final String title;
  final String facts;

  /// Drawn in the place of [facts].
  final Widget? below;

  const _Caption({required this.title, required this.facts, this.below});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final lit = AmberCardFocus.of(context);
    final by = AmberLargeWords.of(context);
    TextStyle? sized(TextStyle? style) => by == 1
        ? style
        : style?.copyWith(fontSize: (style.fontSize ?? 14) * by);
    final sizes = AmberCardSizes.of(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Leaves room for the ring of a card that grows under a remote.
        SizedBox(height: lit == null ? 7 : amberTvCaptionGap),
        BidiText(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: sized(text.bodyMedium)?.copyWith(
            color: lit ?? false ? AppColorScheme.accent : on,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        ),
        if (below case final below?)
          Padding(padding: const EdgeInsets.only(top: 3), child: below)
        else if (facts.isNotEmpty)
          BidiText(
            facts,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: sized(text.bodySmall)
                ?.copyWith(color: on.withValues(alpha: 0.55), height: 1.3),
          ),
      ],
    );
    if (sizes == null || sizes.most <= 1) return words;
    // Laid out once, for the size the card is on its way to. Text that is
    // measured again on every step is most of what a growing row costs.
    final width = sizes.width * (by == 1 ? 1 : sizes.most);
    return ClipRect(
      child: OverflowBox(
        fit: OverflowBoxFit.deferToChild,
        alignment: AlignmentDirectional.topStart,
        minWidth: width,
        maxWidth: width,
        child: words,
      ),
    );
  }
}

/// The picture every card is made of, with a hairline edge and the ink of a
/// press over it. Under a remote it grows a little inside a gold ring.
class _AmberCardArt extends StatelessWidget {
  final String? imageUrl;
  final String title;
  final BorderRadius? radius;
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
    this.radius,
    this.overlays = const [],
  });

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final url = imageUrl;
    final tint = _tint(tintFor ?? title);
    // The name stands in for art that's missing or didn't load.
    final placeholder = ColoredBox(
      color: tint,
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
    return AmberCardShell(
      aspectRatio: aspectRatio,
      radius: radius,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Stack(
        fit: StackFit.expand,
        children: [
          (finish ?? (picture) => picture)(
            url == null
                ? placeholder
                : OfflineAwareImage(
                    imageUrl: url,
                    fit: BoxFit.cover,
                    sourceAspectRatio: sourceAspectRatio,
                    placeholder: (_, _) => ColoredBox(color: tint),
                    errorWidget: (_, _, _) => placeholder,
                  ),
          ),
          ...overlays,
        ],
      ),
    );
  }
}

/// What any card can be pressed in: its corners, a hairline edge, the ink of a
/// press, and the gold ring of a remote.
class AmberCardShell extends StatefulWidget {
  final double aspectRatio;

  /// Its corners. The ones every card has, without any.
  final BorderRadius? radius;

  /// Said of it, when what's on it doesn't say enough.
  final String? label;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  const AmberCardShell({
    super.key,
    required this.aspectRatio,
    this.radius,
    this.label,
    required this.onTap,
    this.onLongPress,
    required this.child,
  });

  @override
  State<AmberCardShell> createState() => _AmberCardShellState();
}

class _AmberCardShellState extends State<AmberCardShell> {
  /// Focus of its own, on a page where every card takes it by itself.
  bool _focused = false;

  /// The dark line between the picture and its ring, and the ring.
  static const double _ringGap = 2.5;
  static const double _ringWidth = 3;

  @override
  Widget build(BuildContext context) {
    final open = AmberCardFocus.isOpen(context);
    final lit = (AmberCardFocus.of(context) ?? _focused) && !open;
    final sizes = AmberCardSizes.of(context);
    final radius = widget.radius ?? ThemeRegistry.active.borders.cardRadius;
    final card = AnimatedScale(
      // One that is large already needs less of it.
      scale: !lit
          ? 1
          : sizes != null && sizes.most > 1
          ? 1.03
          : 1.05,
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
    return widget.label == null
        ? card
        : Semantics(
            button: true,
            label: widget.label,
            excludeSemantics: true,
            onTap: widget.onTap,
            child: card,
          );
  }

  /// Laid out once for a card that changes size, and its pictures made sharp
  /// enough for the largest it gets.
  Widget _content(BuildContext context) {
    final sizes = AmberCardSizes.of(context);
    if (sizes == null || sizes.most <= 1) return widget.child;
    final media = MediaQuery.of(context);
    return FittedBox(
      fit: BoxFit.fill,
      child: SizedBox(
        width: sizes.width,
        height: sizes.width / widget.aspectRatio,
        child: MediaQuery(
          data: media.copyWith(
            devicePixelRatio: media.devicePixelRatio * sizes.most,
          ),
          child: widget.child,
        ),
      ),
    );
  }

  Widget _picture(BuildContext context, BorderRadius radius) => AspectRatio(
    aspectRatio: widget.aspectRatio,
    child: ClipRRect(
      borderRadius: radius,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _content(context),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: AppColorScheme.onBackground.withValues(alpha: 0.12),
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: widget.onTap,
              onLongPress: widget.onLongPress,
              onFocusChange: (focused) => setState(() => _focused = focused),
              // The ring says where the remote is, and a veil over the picture
              // would only dull it.
              focusColor: Colors.transparent,
            ),
          ),
        ],
      ),
    ),
  );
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

  /// Drawn in the place of that line.
  final Widget? below;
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
    this.below,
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
            genreWords(item.genres.first, l10n.localeName),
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
          imageUrl: amberPosterUrl(item, imageApi, width: amberTv ? 500 : 400),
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
        _Caption(title: title, facts: facts, below: below),
      ],
    );
  }
}

/// What a title's place in a list is written in.
const amberNumberFont = 'OutfitNumbers';

/// A poster with its place in the list standing beside it, as tall as it is
/// and a little behind it.
class AmberNumbered extends StatelessWidget {
  final int rank;
  final Widget child;

  const AmberNumbered({super.key, required this.rank, required this.child});

  /// How wide it all is beside a poster [poster] wide, which is more for two
  /// digits.
  static double widthOf(int rank, double poster) => poster * (1 + roomOf(rank));

  /// The room the number takes, in posters.
  static double roomOf(int rank) => rank > 9 ? 1.28 : 0.64;

  @override
  Widget build(BuildContext context) => CustomMultiChildLayout(
    delegate: _NumberedLayout(
      room: roomOf(rank),
      rtl: Directionality.of(context) == TextDirection.rtl,
    ),
    children: [
      LayoutId(id: _NumberedPart.number, child: _AmberNumber(rank: rank)),
      LayoutId(id: _NumberedPart.poster, child: child),
    ],
  );
}

/// The number itself, drawn once and sized with the room it's given.
enum _NumberedPart { number, poster }

/// The number at the side the row reads from, and the poster over its edge.
/// Nothing is built again while the card changes size.
class _NumberedLayout extends MultiChildLayoutDelegate {
  final double room;
  final bool rtl;

  _NumberedLayout({required this.room, required this.rtl});

  @override
  void performLayout(Size size) {
    final poster = size.width / (1 + room);
    final number = Size(poster * room + 5, poster * 1.305);
    layoutChild(_NumberedPart.number, BoxConstraints.tight(number));
    positionChild(
      _NumberedPart.number,
      Offset(rtl ? size.width - number.width : 0, poster * 0.195),
    );
    layoutChild(
      _NumberedPart.poster,
      BoxConstraints.tight(Size(poster, size.height)),
    );
    positionChild(
      _NumberedPart.poster,
      Offset(rtl ? 0 : size.width - poster, 0),
    );
  }

  @override
  bool shouldRelayout(_NumberedLayout old) =>
      room != old.room || rtl != old.rtl;
}

class _AmberNumber extends StatelessWidget {
  final int rank;

  const _AmberNumber({required this.rank});

  static const double _poster = 120;
  static const double _size = _poster * 1.5;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return ExcludeSemantics(
      child: FittedBox(
        alignment: rtl ? Alignment.topRight : Alignment.topLeft,
        fit: BoxFit.fitHeight,
        child: SizedBox(
          width: _poster * AmberNumbered.roomOf(rank) + 5,
          height: _poster * 1.305,
          child: ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (_) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x00E0B25C),
                Color(0xE6F3D595),
                Color(0xE6D9A648),
                Color(0xE67A541D),
              ],
              stops: [0, 0.16, 0.52, 0.86],
            ).createShader(const Rect.fromLTWH(0, 0, _poster * 2, _size)),
            // Goes a little behind the poster, whichever side that's on.
            child: OverflowBox(
              alignment: rtl ? Alignment.topRight : Alignment.topLeft,
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: Container(
                constraints: BoxConstraints(
                  minWidth: _poster * AmberNumbered.roomOf(rank) + 5,
                ),
                padding: const EdgeInsets.only(right: _size * 0.06),
                child: Align(
                  alignment: rtl ? Alignment.centerLeft : Alignment.centerRight,
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    '$rank',
                    textDirection: TextDirection.ltr,
                    textScaler: TextScaler.noScaling,
                    softWrap: false,
                    style: const TextStyle(
                      fontFamily: amberNumberFont,
                      fontSize: _size,
                      height: 1,
                      leadingDistribution: TextLeadingDistribution.even,
                      fontWeight: FontWeight.w800,
                      letterSpacing: _size * -0.045,
                      // What round digits reach past the gradient's edge.
                      color: Color(0xE67A541D),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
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
          style: const TextStyle(
            fontFamily: amberNumberFont,
            color: Color(0xFFF0CD86),
            fontSize: 28,
            height: 1.25,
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
        _Caption(title: title, facts: facts),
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

  /// For one that takes most of the page's width.
  final bool big;

  const AmberWideCard({
    super.key,
    required this.item,
    required this.imageApi,
    this.note,
    this.big = false,
  });

  static const bigRadius = BorderRadius.all(Radius.circular(20));

  static const double captionHeight = 46;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ArtworkChoices.instance,
    builder: (context, _) => _card(context),
  );

  Widget _card(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final backdrop = amberBackdropUrl(item, imageApi, width: big ? 1280 : 800);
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
          radius: big ? bigRadius : null,
          onTap: () => openAmberItem(context, item),
          onLongPress: () => unawaited(showContextMenu(context, item)),
          overlays: [
            if (logo != null) ...[
              const _FootShade(alpha: 0.7),
              PositionedDirectional(
                start: big ? 20 : 14,
                bottom: big ? 18 : 12,
                child: LogoView(
                  imageUrl: logo,
                  maxWidth: big ? 198 : 130,
                  maxHeight: big ? 76 : 48,
                ),
              ),
            ],
          ],
        ),
        _Caption(
          title: item.name,
          facts:
              note ??
              [
                item.type == 'Series' ? l10n.homeKindSeries : l10n.movie,
                if (item.productionYear != null) '${item.productionYear}',
                for (final genre in item.genres.take(1))
                  genreWords(genre, l10n.localeName),
              ].join(' · '),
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

  /// Stands over the name, for a choice rather than a place.
  final IconData? icon;

  const AmberTileCard({
    super.key,
    required this.name,
    required this.note,
    required this.face,
    required this.imageApi,
    required this.onTap,
    this.icon,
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
                if (icon case final icon?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Icon(
                      icon,
                      size: 30,
                      color: const Color(0xFFF2D08A),
                      shadows: shadow,
                    ),
                  ),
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

/// One title to read about: its picture large, and on it what it's called, how
/// it's rated and what it's about.
class AmberLeadCard extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;
  final double aspectRatio;

  const AmberLeadCard({
    super.key,
    required this.item,
    required this.imageApi,
    this.aspectRatio = 16 / 9,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ArtworkChoices.instance,
    builder: (context, _) => _card(context),
  );

  Widget _card(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final logo = amberLogoUrl(item, imageApi);
    final facts = [
      item.type == 'Series' ? l10n.homeKindSeries : l10n.movie,
      if (item.productionYear != null) '${item.productionYear}',
    ].join(' · ');
    final soft = text.bodySmall?.copyWith(
      color: AppColors.white.withValues(alpha: 0.86),
      height: 1.4,
    );
    return _AmberCardArt(
      imageUrl:
          amberBackdropUrl(item, imageApi, width: 1280) ??
          amberPosterUrl(item, imageApi, width: 800),
      title: '',
      tintFor: item.name,
      aspectRatio: aspectRatio,
      sourceAspectRatio: 16 / 9,
      radius: AmberWideCard.bigRadius,
      onTap: () => openAmberItem(context, item),
      onLongPress: () => unawaited(showContextMenu(context, item)),
      overlays: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [
                AppColors.black.withValues(alpha: 0.9),
                AppColors.black.withValues(alpha: 0),
              ],
              stops: const [0, 0.88],
            ),
          ),
        ),
        PositionedDirectional(
          start: 18,
          end: 18,
          bottom: 15,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AmberLogoOr(
                logo: logo,
                mark: (logo, failed) => LogoView(
                  imageUrl: logo,
                  maxWidth: 190,
                  maxHeight: 68,
                  onError: failed,
                ),
                name: BidiText(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.headlineSmall?.copyWith(
                    color: AppColors.white,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Row(
                spacing: 10,
                children: [
                  if (item.communityRating case final rating?)
                    AmberRating(rating: rating),
                  Flexible(
                    child: Text(
                      facts,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: soft,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              AmberAbout(
                item: item,
                maxLines: 2,
                style: soft?.copyWith(height: 1.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// How viewers rate a title, beside a gold star.
class AmberRating extends StatelessWidget {
  final double rating;

  const AmberRating({super.key, required this.rating});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 4,
    children: [
      BooIcon(BooIcons.star, size: 13, color: AppColorScheme.accent),
      Text(
        rating.toStringAsFixed(1),
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: AppColors.white, fontWeight: FontWeight.w600),
      ),
    ],
  );
}

/// A small wide picture with the title's logo or name on it and nothing under
/// it.
class AmberSmallCard extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;

  const AmberSmallCard({super.key, required this.item, required this.imageApi});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ArtworkChoices.instance,
    builder: (context, _) => _card(context),
  );

  Widget _card(BuildContext context) {
    final backdrop = amberBackdropUrl(item, imageApi);
    final logo = backdrop == null ? null : amberLogoUrl(item, imageApi);
    return _AmberCardArt(
      imageUrl: backdrop ?? amberPosterUrl(item, imageApi, width: 800),
      title: '',
      tintFor: item.name,
      aspectRatio: 16 / 9,
      sourceAspectRatio: 16 / 9,
      onTap: () => openAmberItem(context, item),
      onLongPress: () => unawaited(showContextMenu(context, item)),
      overlays: [
        const _FootShade(alpha: 0.75),
        PositionedDirectional(
          start: 11,
          end: 11,
          bottom: 9,
          child: AmberLogoOr(
            logo: logo,
            mark: (logo, failed) => Align(
              alignment: AlignmentDirectional.bottomStart,
              child: LogoView(
                imageUrl: logo,
                maxWidth: 100,
                maxHeight: 36,
                onError: failed,
              ),
            ),
            name: BidiText(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A genre's titles over two rows: one to read about, and four small ones
/// beside it, or under it where there's no room for that.
class AmberGenreBlock extends StatelessWidget {
  final List<AggregatedItem> items;
  final ImageApi imageApi;

  /// Whether the large one is at the far side.
  final bool turned;
  final double gap;

  const AmberGenreBlock({
    super.key,
    required this.items,
    required this.imageApi,
    this.turned = false,
    this.gap = 12,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final beside = constraints.maxWidth >= 640;
      Widget small(int index) => Expanded(
        child: AmberSmallCard(
          key: ValueKey(items[index].id),
          item: items[index],
          imageApi: imageApi,
        ),
      );
      final lead = AmberLeadCard(
        key: ValueKey(items.first.id),
        item: items.first,
        imageApi: imageApi,
        aspectRatio: beside ? 16 / 9 : 3 / 2,
      );
      final four = Column(
        mainAxisSize: MainAxisSize.min,
        spacing: gap,
        children: [
          Row(spacing: gap, children: [small(1), small(2)]),
          Row(spacing: gap, children: [small(3), small(4)]),
        ],
      );
      if (!beside) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          spacing: gap,
          children: [lead, four],
        );
      }
      // Two small ones and the room between them are as tall as the large one
      // when it's this wide.
      final width = constraints.maxWidth;
      final large = (width - gap) / 2 + gap * 7 / 18;
      final sides = [
        SizedBox(width: large, child: lead),
        SizedBox(width: width - gap - large, child: four),
      ];
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: gap,
        children: turned ? sides.reversed.toList() : sides,
      );
    },
  );
}
