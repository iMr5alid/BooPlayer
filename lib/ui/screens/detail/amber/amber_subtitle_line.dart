import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../util/language_matching.dart';

/// The line right under Play that says whether the title has subtitles and
/// which will be on. It opens the ones there are, with a way to fetch another
/// before the title starts.
class AmberSubtitleLine extends StatelessWidget {
  /// The subtitle that will be on, or null for none.
  final Map<String, dynamic>? current;

  /// How many the file comes with.
  final int count;

  /// Whether the server fetches new ones for this viewer.
  final bool canDownload;
  final VoidCallback onOpen;

  const AmberSubtitleLine({
    super.key,
    required this.current,
    required this.count,
    required this.canDownload,
    required this.onOpen,
  });

  static const double height = 44;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final on = AppColorScheme.onBackground;
    final open = count > 0 || canDownload;
    final current = this.current;
    final language = '${current?['Language'] ?? ''}';
    final label = current != null
        ? l10n.playerSubtitlesOn(
            language.isEmpty || language == 'und'
                ? current['DisplayTitle'] as String? ?? '1'
                : languageOwnName(language),
          )
        : count > 0
        ? l10n.subtitlesHere(count)
        : canDownload
        ? l10n.subtitleGet
        : l10n.subtitleNone;
    final color = open ? on : on.withValues(alpha: 0.6);

    return Semantics(
      button: open,
      child: InkWell(
        onTap: open ? onOpen : null,
        borderRadius: BorderRadius.circular(height / 2),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: height),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                Icon(
                  count == 0 && canDownload
                      ? Icons.file_download_outlined
                      : Icons.subtitles_outlined,
                  size: 21,
                  color: current != null ? AppColorScheme.accent : color,
                ),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w600,
                      fontSize: 14.5,
                      height: 1.3,
                    ),
                  ),
                ),
                if (open)
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 21,
                    color: on.withValues(alpha: 0.6),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
