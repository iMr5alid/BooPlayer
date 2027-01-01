import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageType, PictureChoice;

import '../../../../booplayer/genre_names.dart';
import '../../../../booplayer/artwork_choices.dart';
import '../../../../booplayer/personal_marks.dart';
import '../../../../data/models/aggregated_item.dart';
import '../../../../data/services/media_server_client_factory.dart';
import '../../../../data/services/other_copy.dart';
import '../../../../data/viewmodels/item_detail_view_model.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../preference/detail_section_layout.dart';
import '../../../../preference/user_preferences.dart';
import '../../../../util/detail_track_highlight.dart';
import '../../../../util/item_watch_state.dart';
import '../../../../util/media_source_summary.dart';
import '../../../../util/original_title.dart';
import '../../../../util/overview_text.dart';
import '../../../navigation/destinations.dart';
import '../../../widgets/amber/amber_about.dart';
import '../../../../util/platform_detection.dart';
import '../../../../util/playback_time_label.dart';
import '../../../widgets/amber/amber_cards.dart' show amberLogoUrl;
import '../../../widgets/amber/amber_cards.dart' show amberRuntime;
import '../../../widgets/amber/amber_logo.dart';
import '../../../widgets/amber/amber_marks.dart';
import '../../../widgets/amber/amber_quality.dart';
import '../../../widgets/amber/amber_surface.dart';
import '../../../widgets/amber/tv_rows.dart' show tvRailWidth, tvSide;
import '../../../widgets/bidi_text.dart';
import '../../../widgets/bottom_nav/bottom_navbar.dart';
import '../../../widgets/logo_view.dart';
import '../../../widgets/navigation_layout.dart';
import '../../../widgets/offline_aware_image.dart';
import '../../../widgets/quick_return_wrapper.dart';
import '../../../widgets/rating_display.dart';
import '../detail_backdrop.dart';
import '../detail_buttons.dart';
import '../detail_hold.dart';
import '../detail_layout_metrics.dart';
import '../detail_logo.dart';
import '../detail_page.dart';
import '../item_detail_screen.dart';
import 'amber_button_face.dart';
import 'amber_version.dart';

/// How tall the picture at the top of the page is. A phone shows the whole
/// poster, unless that would push Play and the buttons under it off the first
/// screen or behind the bar, and a wide screen fills most of itself with the
/// backdrop.
double amberArtHeight(BuildContext context, {required bool landscape}) {
  final size = MediaQuery.sizeOf(context);
  if (landscape) return math.max(size.height * 0.9, 420);
  // What stands under the picture's foot, down to the buttons' words.
  const below = 304;
  final room = size.height - bottomNavContentPadding(context, 24) - below;
  return math.min(
    size.width * 1.5,
    room.clamp(size.height * 0.42, size.height * 0.7),
  );
}

/// This app's own details page. The title's art fills the top and melts into
/// its own colors, which run on behind the whole page. The logo sits at the
/// foot of the art, with a line of facts, the ratings, Play and the rest of
/// the buttons under it, and everything else down the page.
class AmberDetailContent extends StatefulWidget {
  final ItemDetailViewModel viewModel;
  final UserPreferences prefs;
  final ValueListenable<String?> backdropUrl;
  final String? selectedMediaSourceId;
  final ValueChanged<String?> onSelectedMediaSourceChanged;
  final FocusNode? initialFocusNode;
  final bool autoPlay;
  final bool actionsExpanded;
  final ValueChanged<bool> onActionsExpandedChanged;
  final ValueChanged<bool>? onToggleNavbar;
  final ValueChanged<Duration>? onPlayFromChapter;

  const AmberDetailContent({
    super.key,
    required this.viewModel,
    required this.prefs,
    required this.backdropUrl,
    this.selectedMediaSourceId,
    required this.onSelectedMediaSourceChanged,
    this.initialFocusNode,
    this.autoPlay = false,
    required this.actionsExpanded,
    required this.onActionsExpandedChanged,
    this.onToggleNavbar,
    this.onPlayFromChapter,
  });

  @override
  State<AmberDetailContent> createState() => _AmberDetailContentState();
}

class _AmberDetailContentState extends State<AmberDetailContent>
    with DetailPage<AmberDetailContent> {
  // The sections' stops down the page, for a remote. Rebuilt with the page,
  // since which sections there are depends on what loaded.
  List<FocusNode> _stops = const [];

  ItemDetailViewModel get _vm => widget.viewModel;

  /// Every quality the title is there in, and the title that goes for.
  List<TitleVersion> _versions = const [];
  String? _versionsOf;

  /// Looked up once the page is in, which it doesn't wait for.
  void _findVersions(AggregatedItem item) {
    if (_versionsOf == item.id ||
        _vm.isSeerrOnly ||
        !GetIt.instance.isRegistered<MediaServerClientFactory>()) {
      return;
    }
    _versionsOf = item.id;
    final client = GetIt.instance<MediaServerClientFactory>().getClientIfExists(
      item.serverId,
    );
    if (client == null) return;
    unawaited(
      findVersions(client, item, current: widget.selectedMediaSourceId)
          .then((found) {
            if (mounted && _versionsOf == item.id) {
              setState(() => _versions = found);
            }
          })
          .catchError((Object error) {
            debugPrint('[Title] Its other versions did not load: $error');
          }),
    );
  }

  /// The qualities Play doesn't open now.
  List<TitleVersion> _otherVersions(AggregatedItem item) {
    if (_versionsOf != item.id) return const [];
    final playing =
        selectedMediaSourceForItem(item, widget.selectedMediaSourceId)?['Id'];
    final others = [
      for (final version in _versions)
        if (version.item.id != item.id ||
            (version.sourceId != null && version.sourceId != '$playing'))
          version,
    ];
    // One that's as good as another was left out, and may be the one playing.
    return others.length == _versions.length && others.length > 1
        ? [
            for (final version in others)
              if (version.name != _quality(item).firstOrNull) version,
          ]
        : others;
  }

  void _goTo(TitleVersion version) {
    final item = _vm.item;
    if (version.item.id == item?.id) {
      _vm.pickedMediaSourceId = version.sourceId;
      return widget.onSelectedMediaSourceChanged(version.sourceId);
    }
    context.pushReplacement(
      Destinations.item(version.item.id, serverId: version.item.serverId),
    );
  }

  /// What gets a row of stars.
  static const _rated = {'Movie', 'Series', 'Season', 'Episode'};

  @override
  ItemDetailViewModel get pageViewModel => widget.viewModel;

  @override
  UserPreferences get pagePrefs => widget.prefs;

  @override
  ValueChanged<bool>? get pageNavbarToggle => widget.onToggleNavbar;

  @override
  ValueChanged<Duration>? get pagePlayFromChapter => widget.onPlayFromChapter;

  @override
  TextStyle? get sectionTitleStyle => Theme.of(context).textTheme.titleLarge
      ?.copyWith(
        color: AppColorScheme.onBackground,
        fontWeight: FontWeight.w700,
        fontSize: 20,
      );

  @override
  void moveUp(FocusNode node) {
    final i = _stops.indexOf(node);
    if (i > 0) return _enter(_stops[i - 1]);
    _toActions();
  }

  @override
  void moveDown(FocusNode node) {
    final i = _stops.indexOf(node);
    if (i >= 0 && i + 1 < _stops.length) _enter(_stops[i + 1]);
  }

  void _enter(FocusNode? node) {
    final target = node == null ? null : entryFor(node);
    if (target?.context?.mounted == true) target!.requestFocus();
  }

  /// Back to whichever button was focused last, at the top of the page.
  void _toActions() {
    final last = lastActionFocus;
    _enter(last?.context?.mounted == true ? last : widget.initialFocusNode);
    if (!pageScroll.hasClients) return;
    unawaited(
      pageScroll.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      ),
    );
  }

  /// Up from the buttons goes to the toolbar when it runs along the top, and
  /// stays put beside a sidebar, which Left already opens.
  void _onUpProxyFocus(bool focused) {
    if (!focused) return;
    if (navbarIsTop && NavigationLayout.focusNavbarNotifier.value != null) {
      toNavbar();
    } else {
      final last = lastActionFocus;
      _enter(last?.context?.mounted == true ? last : widget.initialFocusNode);
    }
  }

  // A poster or a background picked over the page shows right behind the sheet.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ArtworkChoices.instance,
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final item = _vm.item;
    if (item == null) return const SizedBox.shrink();
    _findVersions(item);

    final l10n = AppLocalizations.of(context);
    final landscape = detailUsesLandscapeLayout(context);
    final sections = DetailSectionVisibility.of(widget.prefs);
    final size = MediaQuery.sizeOf(context);
    final side = landscape
        ? (size.width * 0.05).clamp(28.0, 90.0)
        : (size.width >= 600 ? 32.0 : 20.0);
    // Clear of the menu, and in line with the rows it was opened from.
    final start = amberTv ? tvRailWidth + tvSide : side;

    // Built before the buttons, so Down from them knows where to land.
    final parts = _sections(item, sections, l10n, landscape, size);
    _stops = [for (final s in parts) ?s.node];

    final artHeight = amberArtHeight(context, landscape: landscape);
    final hero = _hero(
      item,
      sections,
      l10n,
      landscape,
      size,
      artHeight,
      start,
      side,
    );

    final body = Stack(
      fit: StackFit.expand,
      children: [
        ValueListenableBuilder<String?>(
          valueListenable: widget.backdropUrl,
          builder: (context, value, _) => AmberAmbient(
            imageUrl: landscape
                ? value ?? ownBackdropUrl(item) ?? _posterUrl(item, 240)
                : _posterUrl(item, 240) ?? value ?? ownBackdropUrl(item),
          ),
        ),
        SingleChildScrollView(
          controller: pageScroll,
          padding: EdgeInsets.only(
            bottom: bottomNavContentPadding(context, landscape ? 64 : 32),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              hero,
              for (final part in parts)
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(start, 28, side, 0),
                  child: amberTv ? _followed(part.child) : part.child,
                ),
            ],
          ),
        ),
      ],
    );

    return QuickReturnWrapper(
      scrollController: pageScroll,
      topFocusNode: widget.initialFocusNode,
      hideNavbar: true,
      child: body,
    );
  }

  /// Brings a section up with its title as the remote comes to it. The rows
  /// don't all move the page by themselves.
  Widget _followed(Widget section) => Builder(
    builder: (context) => Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        if (!focused) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          unawaited(
            Scrollable.ensureVisible(
              context,
              alignment: 0.1,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
            ),
          );
        });
      },
      child: section,
    ),
  );

  Widget _hero(
    AggregatedItem item,
    DetailSectionVisibility sections,
    AppLocalizations l10n,
    bool landscape,
    Size size,
    double artHeight,
    double start,
    double side,
  ) {
    final info = _heroInfo(item, sections, l10n, landscape, size);
    final foreground = landscape
        ? SizedBox(
            height: artHeight,
            child: Align(
              alignment: AlignmentDirectional.bottomStart,
              child: Padding(
                padding: EdgeInsetsDirectional.fromSTEB(start, 0, side, 20),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: math.max(size.width * 0.46, 420),
                    maxHeight: artHeight * 0.9,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.bottomStart,
                    child: SizedBox(
                      width: math.max(size.width * 0.46, 420),
                      child: info,
                    ),
                  ),
                ),
              ),
            ),
          )
        : Padding(
            // The logo starts over the foot of the art, where it has faded.
            padding: EdgeInsetsDirectional.fromSTEB(
              start,
              artHeight - 118,
              side,
              0,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: info,
              ),
            ),
          );

    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: artHeight,
          child: _art(item, landscape),
        ),
        DetailHold(child: foreground),
      ],
    );
  }

  /// The poster on a phone and the backdrop anywhere wider or under a logo,
  /// faded out at the foot so the page's own colors come through.
  Widget _art(AggregatedItem item, bool landscape) {
    final backdrop = ownBackdropUrl(item);
    // A poster has the name printed on it, which the logo would repeat.
    final named = amberLogoUrl(item, _vm.imageApi) != null && backdrop != null;
    // One that was picked is there to be seen.
    final subject = item.type == 'Episode' || item.type == 'Season'
        ? item.seriesId ?? item.id
        : item.id;
    final chosen =
        ArtworkChoices.instance.pickedLast(subject) == ImageType.primary;
    final poster = landscape || (named && !chosen)
        ? null
        : _posterUrl(item, 1080);
    final Widget picture = poster != null
        ? OfflineAwareImage(
            imageUrl: poster,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            sourceAspectRatio: 2 / 3,
            priority: ImageFetchPriority.high,
            errorWidget: (_, _, _) => const SizedBox.shrink(),
          )
        : ValueListenableBuilder<String?>(
            valueListenable: widget.backdropUrl,
            builder: (context, value, _) => DetailBackdropImage(
              // The page's own picture is only looked up as it opens.
              url:
                  PictureChoice.of(subject, 'Backdrop', 1920) ??
                  value ??
                  backdrop,
              prefs: widget.prefs,
              fit: false,
            ),
          );

    final faded = ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [
          Color(0xFFFFFFFF),
          Color(0xFFFFFFFF),
          Color(0xB3FFFFFF),
          Color(0x00FFFFFF),
        ],
        stops: landscape ? const [0, 0.5, 0.75, 1] : const [0, 0.62, 0.8, 1],
      ).createShader(bounds),
      child: picture,
    );
    if (!landscape) return RepaintBoundary(child: faded);

    // The text stands at the leading edge, so the art darkens toward it.
    final base = AppColorScheme.background;
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          faded,
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [
                  base.withValues(alpha: 0.72),
                  base.withValues(alpha: 0.42),
                  base.withValues(alpha: 0),
                ],
                stops: const [0, 0.35, 0.68],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The title's poster, or its show's for a season or an episode, whose own
  /// picture is a wide still.
  String? _posterUrl(AggregatedItem item, int width) {
    final api = _vm.imageApi;
    final partOfShow = item.type == 'Episode' || item.type == 'Season';
    final showId = item.seriesId;
    final showTag = item.seriesPrimaryImageTag;
    if (partOfShow && showId != null) {
      final picked = PictureChoice.of(showId, 'Primary', width);
      if (picked != null) return picked;
    }
    if (partOfShow && showId != null && showTag != null) {
      return api.getPrimaryImageUrl(showId, maxWidth: width, tag: showTag);
    }
    if (item.type == 'Episode' || item.type == 'Video') return null;
    if (PictureChoice.of(item.id, 'Primary', width) case final picked?) {
      return picked;
    }
    final tag = item.primaryImageTag;
    if (tag == null) return null;
    return api.getPrimaryImageUrl(item.id, maxWidth: width, tag: tag);
  }

  Widget _heroInfo(
    AggregatedItem item,
    DetailSectionVisibility sections,
    AppLocalizations l10n,
    bool landscape,
    Size size,
  ) {
    final align = landscape
        ? CrossAxisAlignment.start
        : CrossAxisAlignment.center;
    final ratings = RatingsRow.forDetailScreen(
      item: item,
      extraRatings: _vm.ratings,
      ratingPages: _vm.ratingPages,
      prefs: widget.prefs,
      labels: false,
      centered: !landscape,
    );
    final facts = _factsLine(item, l10n);
    final tagline = detailTagline(item, sections);
    final waiting = AmberAbout.isWaiting(item);
    final overview = waiting ? item.serverOverview!.trim() : overviewText(item);
    final muted = AppColorScheme.onBackground.withValues(alpha: 0.72);
    final text = Theme.of(context).textTheme;

    return Column(
      key: const ValueKey('amber-hero'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: align,
      children: [
        _branding(item, sections, landscape, size),
        const SizedBox(height: 14),
        if (facts.isNotEmpty)
          Text(
            facts,
            textAlign: landscape ? TextAlign.start : TextAlign.center,
            style: text.bodyMedium?.copyWith(
              color: muted,
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
          ),
        if (_quality(item) case final marks when marks.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: landscape ? WrapAlignment.start : WrapAlignment.center,
            children: [
              AmberQuality(marks: marks, centered: !landscape),
              // What the button beside Play that goes to it is for.
              if (!amberTouch)
                if (_otherVersions(item) case final versions
                    when versions.isNotEmpty)
                  AmberVersionNote(versions: versions),
            ],
          ),
        ],
        if (amberTouch)
          if (_otherVersions(item) case final versions
              when versions.isNotEmpty) ...[
            const SizedBox(height: 6),
            AmberVersionChip(versions: versions, onPicked: _goTo),
          ],
        if (ratings != null) ...[const SizedBox(height: 12), ratings],
        if (_rated.contains(item.type)) ...[
          const SizedBox(height: 10),
          ListenableBuilder(
            listenable: PersonalMarks.instance,
            builder: (context, _) => AmberStars(
              stars: PersonalMarks.instance.starsOf(item),
              // A remote has no use for a row that small.
              onRate: PlatformDetection.isTV
                  ? null
                  : (stars) =>
                        unawaited(PersonalMarks.instance.setStars(item, stars)),
              label: l10n.rate,
            ),
          ),
        ],
        if (landscape && overview != null) ...[
          const SizedBox(height: 14),
          AmberAbout(
            item: item,
            maxLines: 3,
            style: text.bodyMedium?.copyWith(color: muted, height: 1.55),
          ),
        ],
        const SizedBox(height: 20),
        _actions(item, l10n, landscape),
        if (!landscape && tagline != null) ...[
          const SizedBox(height: 22),
          BidiText(
            tagline,
            textAlign: TextAlign.center,
            style: text.titleMedium?.copyWith(
              color: AppColorScheme.onBackground,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
        ],
        if (!landscape && overview != null) ...[
          SizedBox(height: tagline == null ? 22 : 10),
          // Its room is kept until it's in the language of the app.
          Visibility(
            visible: !waiting,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: SizedBox(
              width: double.infinity,
              child: AmberOverview(text: overview),
            ),
          ),
        ],
      ],
    );
  }

  /// What the file Play opens is made of. Nothing for a title without one.
  List<String> _quality(AggregatedItem item) {
    final source = selectedMediaSourceForItem(
      item,
      widget.selectedMediaSourceId,
    );
    if (source == null) return const [];
    final streams = mediaSourceStreams(source);
    final audio = streams.where((s) => s['Type'] == 'Audio').toList();
    final index = highlightedAudioIndex(
      audioStreams: audio,
      seriesId: item.seriesId,
      originalLanguage: item.originalLanguage,
      serverAudioIndex: source['DefaultAudioStreamIndex'],
      selectedIndex: _vm.selectedAudioIndex,
    );
    return amberQualityOf(
      resolution: resolutionFromStreams(streams),
      video: streams.where((s) => s['Type'] == 'Video').firstOrNull,
      audio:
          audio.where((s) => s['Index'] == index).firstOrNull ??
          audio.firstOrNull,
    );
  }

  /// Up to two genres, the year and the length, in one quiet line.
  String _factsLine(AggregatedItem item, AppLocalizations l10n) {
    final runtime = item.type == 'Series' ? null : item.runtime;
    final seasons = item.type == 'Series' ? item.childCount : null;
    return [
      for (final genre in item.genres.take(2)) genreWords(genre, l10n.localeName),
      if (item.productionYear != null) '${item.productionYear}',
      if (seasons != null && seasons > 0) l10n.seasonCount(seasons),
      if (runtime != null && runtime > Duration.zero)
        amberRuntime(l10n, runtime),
      ?item.officialRating,
    ].join(' · ');
  }

  /// The logo, or the name set large when there's none. A season or an
  /// episode names its show and then itself.
  Widget _branding(
    AggregatedItem item,
    DetailSectionVisibility sections,
    bool landscape,
    Size size,
  ) {
    final partOfShow = item.type == 'Episode' || item.type == 'Season';
    final logoRef = detailLogoRef(item, sections);
    final logo = logoRef != null
        ? _vm.imageApi.getLogoImageUrl(
            logoRef.id,
            maxWidth: 800,
            tag: logoRef.tag,
          )
        : sections.shows(DetailSection.logo)
        ? PictureChoice.of(
            partOfShow ? item.seriesId ?? item.id : item.id,
            'Logo',
            800,
          )
        : null;
    final showName = partOfShow ? (item.seriesName ?? item.name) : item.name;
    final subtitle = detailOriginalTitleLine(
      widget.prefs,
      item,
      title: showName,
      hasLogo: logo != null,
    );
    final textAlign = landscape ? TextAlign.start : TextAlign.center;
    final shadows = [
      Shadow(color: AppColors.black.withValues(alpha: 0.5), blurRadius: 18),
    ];

    final Widget mark = AmberLogoOr(
      logo: logo,
      mark: (logo, failed) => SizedBox(
        // Sized ahead of the logo, so nothing under it moves when it loads.
        height: landscape ? 120 : 92,
        child: Align(
          alignment: landscape
              ? AlignmentDirectional.bottomStart
              : Alignment.bottomCenter,
          child: LogoView(
            imageUrl: logo,
            maxWidth: landscape ? 420 : 300,
            maxHeight: landscape ? 120 : 92,
            onError: failed,
          ),
        ),
      ),
      name: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 92),
        child: Align(
          heightFactor: 1,
          alignment: landscape
              ? AlignmentDirectional.bottomStart
              : Alignment.bottomCenter,
          child: BidiText(
            detailHeading(widget.prefs, item, title: showName),
            textAlign: textAlign,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
              color: AppColorScheme.onBackground,
              fontSize: landscape ? 46 : 34,
              fontWeight: FontWeight.w700,
              height: 1.25,
              shadows: shadows,
            ),
          ),
        ),
      ),
    );

    final number = item.type == 'Episode' ? episodeNumber(item) : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: landscape
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        mark,
        if (subtitle != null)
          OriginalTitleSubtitle(
            text: subtitle,
            color: AppColorScheme.onBackground.withValues(alpha: 0.7),
            fontSize: 14,
            textAlign: textAlign,
          ),
        if (partOfShow) ...[
          const SizedBox(height: 8),
          BidiText(
            [?number, item.name].join(' · '),
            textAlign: textAlign,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: AppColorScheme.onBackground,
              fontWeight: FontWeight.w600,
              shadows: shadows,
            ),
          ),
        ],
      ],
    );
  }

  Widget _actions(AggregatedItem item, AppLocalizations l10n, bool landscape) {
    final kidsMode = widget.prefs.get(UserPreferences.kidsModeEnabled);
    final auto = widget.prefs.get(UserPreferences.detailButtonsMaxVisible) == 0;
    // A phone fits four buttons and the menu under Play, and a wide screen
    // keeps the line about as long as the text over it.
    final maxVisible = detailIsCompact(context) ? 5 : 6;
    return AmberActionsScope(
      progress: _playProgress(item, l10n),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Focus(
            focusNode: actionsUpProxy,
            onFocusChange: _onUpProxyFocus,
            child: const SizedBox.shrink(),
          ),
          DetailActionButtons(
            key: actionsKey,
            viewModel: _vm,
            itemId: item.id,
            selectedMediaSourceId: widget.selectedMediaSourceId,
            onSelectedMediaSourceChanged: widget.onSelectedMediaSourceChanged,
            tvPlayFocusNode: widget.initialFocusNode,
            upTarget: actionsUpProxy,
            downTarget: _stops.firstOrNull,
            onRequestFocus: (target) {
              _enter(target);
              return KeyEventResult.handled;
            },
            autoPlay: widget.autoPlay,
            modernStyle: true,
            amberStyle: true,
            fullWidthPrimary: detailIsCompact(context),
            centerRow: !landscape,
            overflowAsMenu: !kidsMode,
            maxVisibleButtonsOverride: auto ? maxVisible : null,
            actionsExpanded: widget.actionsExpanded,
            onActionsExpandedChanged: widget.onActionsExpandedChanged,
            omitTrackButtons: true,
            otherVersions: amberTouch ? const [] : _otherVersions(item),
            onVersion: _goTo,
          ),
        ],
      ),
    );
  }

  /// How far Play has got, and where it picks up. A show answers for the
  /// episode that is next in it.
  AmberPlayProgress? _playProgress(AggregatedItem item, AppLocalizations l10n) {
    final show = item.type == 'Series';
    final target = show ? _vm.nextUp : item;
    if (target == null) return null;
    final number = show ? episodeNumber(target) : null;
    final runtime = target.runtime;
    final position = target.playbackPosition;
    final started =
        watchStateOf(target).hasProgress &&
        runtime != null &&
        runtime > Duration.zero &&
        position != null &&
        position > Duration.zero;
    if (!started) {
      return number == null ? null : (fraction: 0, caption: number);
    }
    return (
      fraction: position.inMilliseconds / runtime.inMilliseconds,
      caption: [
        ?number,
        l10n.playbackFromTime(formatPlaybackDuration(position)),
      ].join(' · '),
    );
  }

  /// Everything under the first screen, in reading order.
  List<DetailPageSection> _sections(
    AggregatedItem item,
    DetailSectionVisibility sections,
    AppLocalizations l10n,
    bool landscape,
    Size size,
  ) {
    final out = <DetailPageSection>[];
    DetailPageSection titled(FocusNode? node, String title, Widget child) =>
        DetailPageSection(
          node: node,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(sectionTitle(title), style: sectionTitleStyle),
              const SizedBox(height: 12),
              child,
            ],
          ),
        );

    if (item.type == 'Series' ||
        item.type == 'Season' ||
        (item.type == 'Episode' &&
            sections.shows(DetailSection.moreEpisodes))) {
      final node = pageNode('episodes');
      out.add(
        titled(
          node,
          l10n.episodes,
          episodesRail(
            item,
            node,
            landscape: landscape,
            maxHeight: landscape ? size.height * 0.42 : null,
          ),
        ),
      );
    }

    out.addAll(collectionRows(l10n));
    if (castSection(item, sections, l10n) case final cast?) out.add(cast);
    out.addAll(libraryRows(sections, l10n));

    // Subtitles are up under Play already, except for a remote.
    final tracks = tracksSection(
      l10n,
      without: amberTouch ? const {DetailButton.subtitles} : const {},
    );
    if (tracks != null) {
      out.add(
        titled(
          tracks.node,
          amberTouch ? l10n.audio : l10n.settingsAudioAndSubtitlesSection,
          tracks.child,
        ),
      );
    }
    if (factsSection(item, sections, weighByText: true) case final facts?) {
      out.add(titled(facts.node, l10n.details, facts.child));
    }
    return out;
  }
}

/// The overview, cut to a few lines until it's tapped.
class AmberOverview extends StatefulWidget {
  final String text;

  const AmberOverview({super.key, required this.text});

  static const int lines = 4;

  @override
  State<AmberOverview> createState() => _AmberOverviewState();
}

class _AmberOverviewState extends State<AmberOverview> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context).textTheme;
    final style = theme.bodyLarge?.copyWith(
      color: AppColorScheme.onBackground.withValues(alpha: 0.8),
      height: 1.65,
      fontSize: 15,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // An English text on an Arabic page still reads from its own side.
        final direction = textDirectionOf(widget.text);
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          textDirection: direction,
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: AmberOverview.lines,
        )..layout(maxWidth: constraints.maxWidth);
        final long = painter.didExceedMaxLines;
        painter.dispose();
        final text = Text(
          widget.text,
          style: style,
          textDirection: direction,
          maxLines: _open ? null : AmberOverview.lines,
          overflow: _open ? null : TextOverflow.ellipsis,
        );
        if (!long) return SizedBox(width: double.infinity, child: text);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _open = !_open),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                alignment: Alignment.topCenter,
                child: SizedBox(width: double.infinity, child: text),
              ),
              const SizedBox(height: 6),
              Text(
                _open ? l10n.less : l10n.more,
                style: theme.labelLarge?.copyWith(
                  color: AppColorScheme.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
