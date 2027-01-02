import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import '../../../l10n/app_localizations.dart';
import '../../../preference/preference_constants.dart';
import '../../../preference/user_preferences.dart';
import '../overlay_sheet.dart';
import '../settings/preference_tiles.dart';
import 'amber_question.dart';
import 'tv_growth.dart';

/// For someone who finds moving around slow: why that may be, and what can be
/// done about it. The app asks by itself, once, when it has [noticed] as much.
Future<void> askAboutSlowness(
  BuildContext context, {
  bool noticed = false,
}) async {
  final growth = TvGrowth.instance;
  final now = growth.growing;
  final answer = await showFocusRestoringDialog<TvGrowing>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context);
      AmberAnswer answer(TvGrowing growing, String label, [String? note]) =>
          AmberAnswer(
            label: label,
            note: note,
            advised: growing == (noticed ? TvGrowing.none : now),
            chosen: !noticed && growing == now,
            onPressed: () => Navigator.of(context).pop(growing),
          );
      return AmberQuestion(
        icon: Icons.speed_rounded,
        title: noticed ? l10n.tvSlowTitle : l10n.tvSlow,
        body: noticed ? l10n.tvSlowBody : l10n.tvSlowNote,
        children: [
          answer(
            TvGrowing.none,
            l10n.tvPerformanceFull,
            l10n.tvPerformanceFullNote,
          ),
          answer(
            TvGrowing.numbered,
            l10n.tvPerformanceTop,
            l10n.tvPerformanceTopNote,
          ),
          if (noticed)
            answer(TvGrowing.all, l10n.tvGrowKeep)
          else
            answer(
              TvGrowing.all,
              l10n.tvPerformanceOff,
              l10n.tvPerformanceOffNote,
            ),
        ],
      );
    },
  );
  if (!noticed && (answer == null || answer == now)) return;
  final growing = answer ?? TvGrowing.all;
  // It goes for the memory too, from the next time the app opens.
  if (GetIt.instance.isRegistered<UserPreferences>()) {
    await GetIt.instance<UserPreferences>().set(
      UserPreferences.performanceMode,
      growing == TvGrowing.all
          ? DevicePerformanceMode.auto
          : DevicePerformanceMode.reduced,
    );
  }
  await growth.choose(growing, afresh: !noticed);
}

/// The line in the settings for it.
class TvSlowTile extends StatelessWidget {
  /// Takes the remote.
  final FocusNode? focusNode;

  const TvSlowTile({super.key, this.focusNode});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: TvGrowth.instance,
      builder: (context, _) => TvFocusHighlight(
        builder: (context, focused) => ListTile(
          focusNode: focusNode,
          leading: buildSettingsLeadingIconShell(
            context,
            icon: const Icon(Icons.speed_rounded),
            focused: focused,
            iconColor:
                Theme.of(context).iconTheme.color ??
                Theme.of(context).colorScheme.onSurface,
          ),
          title: Text(l10n.tvSlowSetting),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 4,
          ),
          trailing: buildSettingsSelectionBubble(
            context,
            TvGrowth.instance.growing == TvGrowing.all
                ? l10n.tvPerformanceOff
                : l10n.tvPerformanceOn,
            focused,
          ),
          onTap: () => askAboutSlowness(context),
        ),
      ),
    );
  }
}
