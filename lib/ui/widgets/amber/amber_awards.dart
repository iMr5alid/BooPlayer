import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi;

import '../../../booplayer/artwork_choices.dart';
import '../../../booplayer/award_winners.dart';
import '../../../data/services/amber_catalog.dart';
import '../../../l10n/app_localizations.dart';
import '../offline_aware_image.dart';
import 'amber_cards.dart';

/// The awards as this app draws them, in gold.
class AmberAwards extends StatelessWidget {
  final List<Award> awards;
  final double size;
  final double spacing;

  const AmberAwards({
    super.key,
    required this.awards,
    required this.size,
    this.spacing = 8,
  });

  static String _asset(Award award) =>
      'assets/awards/${award == Award.globeTv ? 'globe' : award.name}.svg';

  static String nameOf(Award award, AppLocalizations l10n) => switch (award) {
    Award.oscar => l10n.awardOscar,
    Award.bafta => l10n.awardBafta,
    Award.globe || Award.globeTv => l10n.awardGlobe,
    Award.critics => l10n.awardCritics,
    Award.palm => l10n.awardPalm,
    Award.emmy => l10n.awardEmmy,
  };

  /// What a title won, in words.
  static String namesOf(List<Award> awards, AppLocalizations l10n) =>
      [for (final award in awards) nameOf(award, l10n)].join(' · ');

  @override
  Widget build(BuildContext context) => Semantics(
    label: namesOf(awards, AppLocalizations.of(context)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: spacing,
      children: [
        for (final award in awards)
          SvgPicture.asset(
            _asset(award),
            width: size,
            height: size,
            excludeFromSemantics: true,
          ),
      ],
    ),
  );
}

/// The way to the films that won an award, or the shows: the shapes of the
/// awards, and three winners fanned out.
class AmberAwardsCard extends StatelessWidget {
  final bool movies;
  final AwardedTitles titles;
  final ImageApi imageApi;
  final VoidCallback onTap;

  const AmberAwardsCard({
    super.key,
    required this.movies,
    required this.titles,
    required this.imageApi,
    required this.onTap,
  });

  /// It's drawn on this and scaled to the room it gets.
  static const Size _canvas = Size(806, 340);
  static final double aspectRatio = _canvas.width / _canvas.height;

  /// In one line, for the page behind it.
  static String titleOf(AppLocalizations l10n, {required bool movies}) =>
      (movies ? l10n.awardMovies : l10n.awardSeries).replaceAll('\n', ' ');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AmberCardShell(
      aspectRatio: aspectRatio,
      radius: const BorderRadius.all(Radius.circular(20)),
      label: titleOf(l10n, movies: movies),
      onTap: onTap,
      child: FittedBox(
        child: SizedBox.fromSize(
          size: _canvas,
          child: Stack(
            children: [
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF2B1F0C),
                        Color(0xFF171009),
                        Color(0xFF0E0A06),
                      ],
                      stops: [0, 0.55, 1],
                    ),
                  ),
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0, -1.2),
                      radius: 1.3,
                      colors: [Color(0x4DE0B25C), Color(0x00E0B25C)],
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                start: 14,
                top: 0,
                bottom: 0,
                width: 500,
                child: _words(context, l10n),
              ),
              PositionedDirectional(
                end: 16,
                top: 0,
                bottom: 0,
                width: 290,
                child: ListenableBuilder(
                  listenable: ArtworkChoices.instance,
                  builder: (context, _) => _fan(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _words(BuildContext context, AppLocalizations l10n) {
    Widget laurel({bool turned = false}) => Transform.flip(
      flipX: turned,
      child: SvgPicture.asset(
        'assets/awards/laurel.svg',
        width: 54,
        height: 108,
        excludeFromSemantics: true,
      ),
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 26,
      children: [
        Row(
          // The same two sides in either language.
          textDirection: TextDirection.ltr,
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            laurel(),
            Text(
              movies ? l10n.awardMovies : l10n.awardSeries,
              textAlign: TextAlign.center,
              textScaler: TextScaler.noScaling,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColors.white,
                fontSize: 38,
                height: 1.3,
                fontWeight: FontWeight.w700,
              ),
            ),
            laurel(turned: true),
          ],
        ),
        AmberAwards(awards: Award.of(movies: movies), size: 62, spacing: 20),
      ],
    );
  }

  Widget _fan() {
    Widget poster(int index) {
      final item = titles.items.elementAtOrNull(index);
      final url = item == null
          ? null
          : amberPosterUrl(item, imageApi, width: 300);
      return Positioned(
        left: 70,
        top: 57,
        width: 150,
        height: 226,
        child: Transform.translate(
          offset: switch (index) {
            1 => const Offset(-62, 10),
            2 => const Offset(62, 10),
            _ => Offset.zero,
          },
          child: Transform.rotate(
            angle: switch (index) {
              1 => -9 * math.pi / 180,
              2 => 9 * math.pi / 180,
              _ => 0,
            },
            child: Transform.scale(
              scale: index == 0 ? 1 : 0.9,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: Color(0xFF2A1F10),
                  borderRadius: BorderRadius.all(Radius.circular(14)),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x8C000000),
                      offset: Offset(0, 10),
                      blurRadius: 26,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: const BorderRadius.all(Radius.circular(14)),
                  child: url == null
                      ? null
                      : OfflineAwareImage(
                          imageUrl: url,
                          fit: BoxFit.cover,
                          sourceAspectRatio: 2 / 3,
                          errorWidget: (_, _, _) => const SizedBox.shrink(),
                        ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [poster(2), poster(1), poster(0)],
    );
  }
}
