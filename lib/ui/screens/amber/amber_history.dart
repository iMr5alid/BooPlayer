import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi;

import '../../../booplayer/watch_history.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_page_header.dart';
import '../../widgets/amber/amber_tv_page.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/bottom_nav/bottom_navbar.dart';
import '../../widgets/navigation_layout.dart';

/// A title across the page: its poster, small, its name and a line under it.
class AmberTitleLine extends StatelessWidget {
  final AggregatedItem item;
  final ImageApi imageApi;
  final Widget under;

  const AmberTitleLine({
    super.key,
    required this.item,
    required this.imageApi,
    required this.under,
  });

  @override
  Widget build(BuildContext context) {
    final name = item.type == 'Episode'
        ? item.seriesName ?? item.name
        : item.name;
    return InkWell(
      onTap: () => openAmberItem(context, item),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          spacing: 14,
          children: [
            SizedBox(
              width: 54,
              child: AmberPicture(
                imageUrl: amberPosterUrl(item, imageApi),
                title: name,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  BidiText(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColorScheme.onBackground,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  under,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A film, or the episodes of a season, that were watched.
class HistoryLine extends StatelessWidget {
  final WatchedStretch stretch;
  final ImageApi imageApi;

  const HistoryLine({super.key, required this.stretch, required this.imageApi});

  static String _words(AppLocalizations l10n, WatchedStretch stretch) {
    if (stretch.isFilm) {
      return [
        l10n.movie,
        if (stretch.title.productionYear case final year?) '$year',
      ].join(' · ');
    }
    final episodes = stretch.episodes;
    return [
      if (stretch.season == 0)
        l10n.specials
      else if (stretch.season case final season?)
        l10n.seasonNumber(season),
      if (!stretch.isRun)
        l10n.episodeCount(stretch.count)
      else if (episodes.length == 1)
        l10n.episodeNumber(episodes.single)
      else if (episodes.length == 2)
        l10n.historyEpisodePair(episodes.first, episodes.last)
      else
        l10n.historyEpisodeRange(episodes.first, episodes.last),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) => AmberTitleLine(
    item: stretch.title,
    imageApi: imageApi,
    under: Text(
      _words(AppLocalizations.of(context), stretch),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: AppColorScheme.onBackground.withValues(alpha: 0.65),
      ),
    ),
  );
}

/// Everything the viewer has watched, under the month they saw it in.
class AmberHistoryScreen extends StatelessWidget {
  final List<WatchedStretch> history;
  final ImageApi imageApi;

  const AmberHistoryScreen({
    super.key,
    required this.history,
    required this.imageApi,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).toString();
    bool sameMonth(int a, int b) =>
        history[a].at?.year == history[b].at?.year &&
        history[a].at?.month == history[b].at?.month;

    return Scaffold(
      backgroundColor: AppColorScheme.background,
      body: NavigationLayout(
        child: AmberTvPage(
          child: Column(
            children: [
              AmberPageHeader(
                title: l10n.meFullHistory,
                onBack: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: ListView.builder(
                  padding: EdgeInsets.only(
                    bottom: bottomNavContentPadding(context, 36),
                  ),
                  itemCount: history.length,
                  itemBuilder: (context, index) {
                    final line = HistoryLine(
                      stretch: history[index],
                      imageApi: imageApi,
                    );
                    final at = history[index].at;
                    if (at == null ||
                        index > 0 && sameMonth(index, index - 1)) {
                      return line;
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 22, 20, 6),
                          child: Text(
                            '${DateFormat.MMMM(language).format(at)} ${at.year}',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: AppColorScheme.accent,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        line,
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
