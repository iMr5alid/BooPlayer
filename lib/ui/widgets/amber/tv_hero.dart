import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi;

import '../../../booplayer/genre_names.dart';
import '../../../booplayer/artwork_choices.dart';
import '../../../booplayer/boo_icons.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../l10n/app_localizations.dart';
import '../../../util/tv_ui_scale.dart';
import '../bidi_text.dart';
import '../logo_view.dart';
import 'amber_logo.dart';
import '../offline_aware_image.dart';
import 'amber_about.dart';
import 'amber_cards.dart';
import 'amber_quality.dart';

/// The picture behind the title at the top, sharp on the side away from the
/// words and dark under them and under the rows.
class TvHeroArt extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;

  const TvHeroArt({super.key, required this.item, required this.imageApi});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ArtworkChoices.instance,
    builder: (context, _) {
      final url = amberBackdropUrl(item, imageApi, width: 1920);
      final base = AppColorScheme.background;
      return Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: base),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 500),
            child: SizedBox.expand(
              key: ValueKey(url),
              child: url == null
                  ? null
                  : OfflineAwareImage(
                      imageUrl: url,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      sourceAspectRatio: 16 / 9,
                      priority: ImageFetchPriority.high,
                      errorWidget: (_, _, _) => const SizedBox.shrink(),
                    ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [
                  base.withValues(alpha: 0.84),
                  base.withValues(alpha: 0.4),
                  base.withValues(alpha: 0),
                ],
                stops: const [0, 0.42, 0.72],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  base,
                  base.withValues(alpha: 0.78),
                  base.withValues(alpha: 0),
                ],
                stops: const [0.1, 0.34, 0.66],
              ),
            ),
          ),
          // The icons stand bare on the picture.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [
                  base.withValues(alpha: 0.6),
                  base.withValues(alpha: 0),
                ],
                stops: const [0, 0.14],
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// What there is to say about a title over its own picture: its logo or name,
/// its facts, and what it's about.
class TvHeroWords extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;

  /// What its file is, once that's known.
  final List<String> marks;
  final int aboutLines;

  const TvHeroWords({
    super.key,
    required this.item,
    required this.imageApi,
    this.marks = const [],
    this.aboutLines = 2,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final logo = amberLogoUrl(item, imageApi, width: 800);
    final runtime = item.type == 'Series' ? null : item.runtime;
    final facts = [
      if (item.productionYear != null) '${item.productionYear}',
      for (final genre in item.genres.take(2)) genreWords(genre, l10n.localeName),
      if (runtime != null && runtime > Duration.zero)
        amberRuntime(l10n, runtime),
      if (item.type == 'Series') l10n.homeKindSeries,
    ].join(' · ');
    final rating = item.communityRating;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: AmberLogoOr(
            logo: logo,
            mark: (logo, failed) => ConstrainedBox(
              constraints: BoxConstraints(maxHeight: tvPx(190)),
              child: LogoView(
                imageUrl: logo,
                maxWidth: tvPx(640),
                maxHeight: tvPx(190),
                onError: failed,
              ),
            ),
            name: BidiText(
              item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.displaySmall?.copyWith(
                color: on,
                fontSize: 50,
                height: 1.3,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        SizedBox(height: tvPx(18)),
        if (facts.isNotEmpty)
          Text(
            facts,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.titleMedium?.copyWith(
              color: on.withValues(alpha: 0.85),
              fontWeight: FontWeight.w500,
            ),
          ),
        if (marks.isNotEmpty || rating != null) ...[
          SizedBox(height: tvPx(16)),
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              if (marks.isNotEmpty) AmberQuality(marks: marks, centered: false),
              if (rating != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    BooIcon(
                      BooIcons.star,
                      size: 15,
                      color: AppColorScheme.accent,
                    ),
                    Text(
                      rating.toStringAsFixed(1),
                      style: text.titleSmall?.copyWith(
                        color: on,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
        if (AmberAbout.has(item)) ...[
          SizedBox(height: tvPx(18)),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: tvPx(780)),
            child: AmberAbout(
              item: item,
              maxLines: aboutLines,
              style: text.bodyLarge?.copyWith(
                color: on.withValues(alpha: 0.85),
                height: 1.55,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A button under the title. The one the remote is on is gold.
class TvHeroButton extends StatelessWidget {
  final String? label;
  final String? semanticLabel;
  final Widget Function(Color ink)? icon;
  final bool lit;
  final VoidCallback onTap;

  const TvHeroButton({
    super.key,
    this.label,
    this.semanticLabel,
    this.icon,
    required this.lit,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final ink = lit ? AppColorScheme.onAccent : on;
    final height = tvPx(78);
    final label = this.label;
    return Semantics(
      button: true,
      focused: lit,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedScale(
          scale: lit ? 1.04 : 1,
          duration: const Duration(milliseconds: 160),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: height,
            constraints: BoxConstraints(minWidth: height),
            padding: EdgeInsets.symmetric(
              horizontal: label == null ? 0 : tvPx(38),
            ),
            decoration: BoxDecoration(
              color: lit ? AppColorScheme.accent : on.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(height),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 9,
              children: [
                ?icon?.call(ink),
                if (label != null)
                  Text(
                    label,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: ink, fontWeight: FontWeight.w700),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
