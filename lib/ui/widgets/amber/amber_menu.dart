import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../adaptive/sf_symbol.dart';
import '../overlay_sheet.dart';

/// One thing a menu offers.
class AmberMenuRow {
  final String label;
  final IconData? icon;
  final Widget Function(double size, Color color)? iconBuilder;

  /// It's on already, so it's drawn in the app's color.
  final bool active;
  final VoidCallback onTap;

  const AmberMenuRow({
    required this.label,
    required this.onTap,
    this.icon,
    this.iconBuilder,
    this.active = false,
  });
}

/// A menu that comes up from the bottom, a line for each thing it offers.
/// The picked one runs once the menu is gone, as it may open another.
Future<void> showAmberMenu(
  BuildContext context,
  List<AmberMenuRow> rows,
) async {
  final picked = await showFocusRestoringModalBottomSheet<VoidCallback>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: AppColorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (context) {
      final text = Theme.of(context).textTheme;
      final on = AppColorScheme.onSurface;
      return ListView(
        shrinkWrap: true,
        padding: EdgeInsets.only(
          bottom: 12 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: on.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          for (final row in rows)
            InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                Navigator.pop(context, row.onTap);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 15,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 26,
                      child: switch (row) {
                        AmberMenuRow(:final icon?) => AdaptiveIcon(
                          icon,
                          size: 24,
                          color: row.active ? AppColorScheme.accent : on,
                        ),
                        AmberMenuRow(:final iconBuilder?) => iconBuilder(
                          24,
                          row.active ? AppColorScheme.accent : on,
                        ),
                        _ => null,
                      },
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Text(
                        row.label,
                        style: text.bodyLarge?.copyWith(
                          color: row.active ? AppColorScheme.accent : on,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
  if (picked == null) return;
  WidgetsBinding.instance.addPostFrameCallback((_) => picked());
}
