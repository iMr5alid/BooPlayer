import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi;

import '../../../booplayer/genre_names.dart';
import '../../../booplayer/artwork_choices.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../data/services/amber_catalog.dart';
import '../../../l10n/app_localizations.dart';
import '../../../util/tv_ui_scale.dart';
import '../bidi_text.dart';
import '../logo_view.dart';
import '../offline_aware_image.dart';
import 'amber_logo.dart';
import 'amber_about.dart';
import 'amber_cards.dart';
import 'amber_quality.dart';

/// Brings in what a card shows once it's open: the page beside its picture
/// turns open like a book's, and its words come in after it.
class TvUnfolding extends StatefulWidget {
  /// Whether it's open. It folds away quickly once it isn't.
  final bool open;
  final Widget Function(
    BuildContext context,
    Animation<double> turn,
    Animation<double> words,
    Animation<double> shadow,
  )
  builder;

  const TvUnfolding({super.key, required this.open, required this.builder});

  @override
  State<TvUnfolding> createState() => _TvUnfoldingState();
}

class _TvUnfoldingState extends State<TvUnfolding>
    with SingleTickerProviderStateMixin {
  late final _run = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 660),
    reverseDuration: const Duration(milliseconds: 200),
  );
  late final _turn = CurvedAnimation(
    parent: _run,
    curve: const Interval(0, 440 / 660, curve: Cubic(0.2, 0.7, 0.2, 1)),
    reverseCurve: Curves.easeOut,
  );
  late final _words = CurvedAnimation(
    parent: _run,
    curve: const Interval(200 / 660, 500 / 660),
  );
  // After the card has moved, or a TV would draw something this soft anew on
  // every step of the way.
  late final _shadow = CurvedAnimation(
    parent: _run,
    curve: const Interval(360 / 660, 1),
  );

  @override
  void initState() {
    super.initState();
    if (widget.open) _run.forward();
  }

  @override
  void didUpdateWidget(TvUnfolding old) {
    super.didUpdateWidget(old);
    if (widget.open == old.open) return;
    widget.open ? _run.forward() : _run.reverse();
  }

  @override
  void dispose() {
    _turn.dispose();
    _words.dispose();
    _shadow.dispose();
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _turn, _words, _shadow);
}

/// What an open card stands off the page with.
class TvCardShadow extends StatelessWidget {
  final Animation<double> shown;
  final BorderRadius radius;

  const TvCardShadow({super.key, required this.shown, required this.radius});

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: shown,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.64),
            offset: Offset(0, tvPx(40)),
            blurRadius: tvPx(90),
            spreadRadius: tvPx(4),
          ),
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.44),
            offset: Offset(0, tvPx(12)),
            blurRadius: tvPx(30),
          ),
        ],
      ),
    ),
  );
}

/// What a title is about, in short, on the page that opens beside its picture.
class TvBanner extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;
  final Future<WholeTitle> Function(AggregatedItem item) whole;
  final Animation<double> turn;
  final Animation<double> words;
  final Radius radius;

  /// How far it goes in under the picture.
  final double tucked;

  /// For one that isn't as tall.
  final bool low;

  const TvBanner({
    super.key,
    required this.item,
    required this.imageApi,
    required this.whole,
    required this.turn,
    required this.words,
    required this.radius,
    required this.tucked,
    this.low = false,
  });

  static const _ground = Color(0xFF171009);
  static const _shade = Color(0xFF120C05);

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return AnimatedBuilder(
      animation: turn,
      builder: (context, child) {
        final left = 1 - turn.value;
        return Opacity(
          opacity: (turn.value / 0.3).clamp(0, 1),
          child: Transform(
            alignment: rtl ? Alignment.centerRight : Alignment.centerLeft,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 1 / tvPx(2200))
              ..rotateY((rtl ? -1 : 1) * left * 82 * math.pi / 180),
            child: child,
          ),
        );
      },
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadiusDirectional.horizontal(end: radius)
              .resolve(Directionality.of(context)),
          child: ListenableBuilder(
            listenable: ArtworkChoices.instance,
            builder: (context, _) => _page(context),
          ),
        ),
      ),
    );
  }

  Widget _page(BuildContext context) {
    final behind = amberBackdropUrl(item, imageApi, width: 1280);
    return ColoredBox(
      color: _ground,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (behind != null)
            OfflineAwareImage(
              imageUrl: behind,
              fit: BoxFit.cover,
              sourceAspectRatio: 16 / 9,
              placeholder: (_, _) => const SizedBox.shrink(),
              errorWidget: (_, _, _) => const SizedBox.shrink(),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [
                  _shade.withValues(alpha: 0.95),
                  _shade.withValues(alpha: 0.78),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              tucked + tvPx(low ? 34 : 38),
              tvPx(low ? 28 : 34),
              tvPx(low ? 34 : 38),
              tvPx(low ? 26 : 32),
            ),
            child: FadeTransition(
              opacity: words,
              child: FutureBuilder(
                future: whole(item),
                builder: (context, known) => _words(context, known.data),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _words(BuildContext context, WholeTitle? whole) {
    final l10n = AppLocalizations.of(context);
    final full = whole?.item;
    final logo = amberLogoUrl(item, imageApi, width: 500);
    final white = AppColors.white;
    final runtime = item.runtime ?? full?.runtime;
    final facts = [
      if (item.productionYear != null) '${item.productionYear}',
      if (item.type == 'Series')
        l10n.homeKindSeries
      else if (runtime != null && runtime > Duration.zero)
        amberRuntime(l10n, runtime),
      for (final genre in item.genres.take(1)) genreWords(genre, l10n.localeName),
    ].join(' · ');
    final line = TextStyle(
      color: white.withValues(alpha: 0.86),
      fontSize: tvPx(23),
      height: 1.4,
    );
    final cast = whole?.cast(4) ?? const [];
    // Names that are all in English read from the left in either language.
    final arabic = cast.any(
      (name) => RegExp(r'[\u0600-\u06FF]').hasMatch(name),
    );
    final name = BidiText(
      item.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: white,
        fontSize: tvPx(38),
        height: 1.3,
        fontWeight: FontWeight.w700,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AmberLogoOr(
          logo: logo,
          mark: (logo, failed) => LogoView(
            imageUrl: logo,
            maxWidth: tvPx(380),
            maxHeight: tvPx(low ? 72 : 92),
            onError: failed,
          ),
          name: name,
        ),
        SizedBox(height: tvPx(14)),
        Row(
          spacing: tvPx(18),
          children: [
            if (item.communityRating case final rating?)
              AmberRating(rating: rating),
            Flexible(
              child: Text(
                facts,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: line,
              ),
            ),
            if (whole != null && whole.marks.isNotEmpty)
              AmberQuality(marks: whole.marks, soft: true),
          ],
        ),
        SizedBox(height: tvPx(low ? 10 : 14)),
        // As many lines as there's room for.
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final style = TextStyle(
                color: white.withValues(alpha: 0.88),
                fontSize: tvPx(low ? 23 : 24),
                height: 1.5,
              );
              final each =
                  MediaQuery.textScalerOf(context).scale(style.fontSize!) *
                  style.height!;
              final lines = (constraints.maxHeight / each).floor();
              return lines < 1
                  ? const SizedBox.shrink()
                  : AmberAbout(
                      item: full != null && !AmberAbout.has(item) ? full : item,
                      maxLines: math.min(lines, low ? 4 : 5),
                      style: style,
                      without: whole == null ? null : l10n.cardNoAbout,
                    );
            },
          ),
        ),
        SizedBox(
          height: tvPx(44),
          width: double.infinity,
          child: Text(
            cast.map((name) => '\u2068$name\u2069').join(arabic ? '، ' : ', '),
            textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: white.withValues(alpha: 0.6),
              fontSize: tvPx(22),
              height: 1.6,
            ),
          ),
        ),
        SizedBox(height: tvPx(low ? 6 : 10)),
        Container(
          height: tvPx(60),
          padding: EdgeInsets.symmetric(horizontal: tvPx(30)),
          decoration: BoxDecoration(
            color: AppColorScheme.accent,
            borderRadius: BorderRadius.circular(tvPx(30)),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              l10n.cardPressAgain,
              maxLines: 1,
              style: TextStyle(
                color: AppColorScheme.onAccent,
                fontSize: tvPx(23),
                height: 1.3,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
