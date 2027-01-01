import 'dart:async';

import 'package:flutter/material.dart';
import 'package:server_core/server_core.dart' show ImageApi;

import '../../../booplayer/award_winners.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../data/services/amber_catalog.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/amber/amber_awards.dart';
import '../../widgets/amber/amber_cards.dart';
import 'amber_list_screen.dart';

/// The films that won the big awards, or the shows: the newest in large
/// pictures, and all of them under those with what each of them won.
class AmberAwardsScreen extends StatelessWidget {
  final bool movies;
  final AwardedTitles titles;
  final ImageApi imageApi;

  const AmberAwardsScreen({
    super.key,
    required this.movies,
    required this.titles,
    required this.imageApi,
  });

  static void open(
    BuildContext context, {
    required bool movies,
    required AwardedTitles titles,
    required ImageApi imageApi,
  }) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AmberAwardsScreen(
          movies: movies,
          titles: titles,
          imageApi: imageApi,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => AmberListScreen<AggregatedItem>(
    title: AmberAwardsCard.titleOf(AppLocalizations.of(context), movies: movies),
    wide: false,
    caption: AmberPosterCard.captionHeight,
    load: (start) async => start == 0 ? titles.items : const [],
    head: _head,
    card: (context, item, _) => AmberPosterCard(
      key: ValueKey(item.id),
      item: item,
      imageApi: imageApi,
      below: AmberAwards(awards: titles.awardsOf(item), size: 15, spacing: 5),
    ),
  );

  Widget _head(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final newest = [
      for (final item in titles.items)
        if (item.backdropImageTags.isNotEmpty) item,
    ].take(8).toList();
    final page = MediaQuery.sizeOf(context).width - 40;
    final width = page >= 640 ? page * 0.465 : page * 0.88;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: AmberAwards(
            awards: Award.of(movies: movies),
            size: 32,
            spacing: 14,
          ),
        ),
        const SizedBox(height: 18),
        if (newest.length > 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 22),
            child: SizedBox(
              height:
                  width * 9 / 16 +
                  MediaQuery.textScalerOf(
                    context,
                  ).scale(AmberWideCard.captionHeight) +
                  2,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: newest.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, index) => SizedBox(
                  key: ValueKey(newest[index].id),
                  width: width,
                  child: AmberWideCard(
                    big: true,
                    item: newest[index],
                    imageApi: imageApi,
                    note: AmberAwards.namesOf(
                      titles.awardsOf(newest[index]),
                      l10n,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
