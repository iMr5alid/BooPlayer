import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../booplayer/home_layout.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/overlay_sheet.dart';

/// Where the rows of Home are switched on and off and dragged into order.
Future<void> showHomeLayoutSheet(BuildContext context) =>
    showFocusRestoringModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      showDragHandle: true,
      builder: (_) =>
          const FractionallySizedBox(heightFactor: 0.8, child: HomeLayoutSheet()),
    );

class HomeLayoutSheet extends StatelessWidget {
  const HomeLayoutSheet({super.key});

  static String _name(HomeSection section, AppLocalizations l10n) =>
      switch (section) {
        HomeSection.resume => l10n.continueWatching,
        HomeSection.forYou => l10n.homeForYou,
        HomeSection.newMovies => l10n.homeNewMovies,
        HomeSection.newSeries => l10n.homeNewSeries,
        HomeSection.topMovies => l10n.homeTopMovies,
        HomeSection.genre => l10n.homeGenreToday,
        HomeSection.topSeries => l10n.homeTopSeries,
        HomeSection.platforms => l10n.homePlatforms,
        HomeSection.myList => l10n.homeMyList,
        HomeSection.platform => l10n.homePlatformToday,
        HomeSection.collections => l10n.homeCollections,
        HomeSection.genres => l10n.genres,
        HomeSection.libraries => l10n.libraries,
        HomeSection.libraryRows => l10n.homeLibraryRows,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final layout = HomeLayout.instance;
    return ListenableBuilder(
      listenable: layout,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 10, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.homeCustomize,
                        style: text.titleLarge?.copyWith(
                          color: on,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        l10n.homeCustomizeNote,
                        style: text.bodySmall?.copyWith(
                          color: on.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => unawaited(layout.reset()),
                  child: Text(l10n.homeCustomizeReset),
                ),
              ],
            ),
          ),
          Expanded(
            child: ReorderableListView.builder(
              padding: EdgeInsets.only(
                bottom: 16 + MediaQuery.paddingOf(context).bottom,
              ),
              buildDefaultDragHandles: false,
              onReorderStart: (_) => HapticFeedback.selectionClick(),
              onReorderItem: (from, to) => unawaited(layout.move(from, to)),
              itemCount: layout.order.length,
              itemBuilder: (context, index) {
                final section = layout.order[index];
                final shown = layout.shows(section);
                return ReorderableDelayedDragStartListener(
                  key: ValueKey(section),
                  index: index,
                  child: SwitchListTile(
                    value: shown,
                    onChanged: (value) =>
                        unawaited(layout.setShown(section, value)),
                    activeTrackColor: AppColorScheme.accent,
                    contentPadding: const EdgeInsetsDirectional.only(
                      start: 12,
                      end: 16,
                    ),
                    secondary: ReorderableDragStartListener(
                      index: index,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          Icons.drag_handle_rounded,
                          color: on.withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                    title: Text(
                      _name(section, l10n),
                      style: text.bodyLarge?.copyWith(
                        color: on.withValues(alpha: shown ? 1 : 0.5),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
