import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../overlay_sheet.dart';
import 'amber_question.dart';
import 'tv_growth.dart';

/// Asks whether rows should go on getting larger on a TV that falls behind.
/// Leaving it is an answer too, and it isn't asked again.
Future<void> askAboutGrowing(BuildContext context) async {
  final answer = await showFocusRestoringDialog<TvGrowing>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context);
      AmberAnswer answer(String label, TvGrowing growing) => AmberAnswer(
        label: label,
        advised: growing == TvGrowing.numbered,
        onPressed: () => Navigator.of(context).pop(growing),
      );
      return AmberQuestion(
        icon: Icons.speed_rounded,
        title: l10n.tvSlowTitle,
        body: l10n.tvSlowBody,
        children: [
          answer(l10n.tvGrowOnlyTop, TvGrowing.numbered),
          answer(l10n.tvGrowStop, TvGrowing.none),
          answer(l10n.tvGrowKeep, TvGrowing.all),
        ],
      );
    },
  );
  await TvGrowth.instance.choose(answer ?? TvGrowing.all);
}
