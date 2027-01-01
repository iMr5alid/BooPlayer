import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../l10n/app_localizations.dart';
import '../../../util/safe_side_padding.dart';
import '../bidi_text.dart';
import 'amber_surface.dart';

/// The top of a page of posters: its name, what's in it, and what can be done
/// with it.
class AmberPageHeader extends StatelessWidget {
  final String title;
  final String? note;

  /// Leaves the page. Without one it's reached from the bar below.
  final VoidCallback? onBack;
  final List<Widget> actions;

  /// Under the name, a search field for one.
  final Widget? below;

  const AmberPageHeader({
    super.key,
    required this.title,
    this.note,
    this.onBack,
    this.actions = const [],
    this.below,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    return Padding(
      padding: withSafeSides(
        context,
        EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 10, 16, 6),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Row(
            spacing: 10,
            children: [
              // A remote has its own.
              if (onBack != null && !amberTv)
                AmberIconButton(
                  // Turns with the reading direction by itself.
                  icon: Icons.arrow_back_rounded,
                  tooltip: AppLocalizations.of(context).back,
                  onPressed: onBack,
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BidiText(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.headlineSmall?.copyWith(
                        color: on,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                    if (note case final note?)
                      Text(
                        note,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: on.withValues(alpha: 0.6),
                        ),
                      ),
                  ],
                ),
              ),
              ...actions,
            ],
          ),
          ?below,
        ],
      ),
    );
  }
}
