import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../l10n/app_localizations.dart';
import '../../../util/device_hinge.dart';

/// The wait for a picture: a fine ring in the middle of the screen, where it
/// circles the play button when the controls are up.
///
/// The words stand above the ring, as the seek bar is right under it, and only
/// when there is more to say than that the film is loading.
class AmberPlayerLoading extends StatelessWidget {
  final String? label;

  const AmberPlayerLoading({super.key, this.label});

  /// Leaves a gap around the play button's 70.
  static const double size = 88;

  @override
  Widget build(BuildContext context) {
    final loading = AppLocalizations.of(context).playerLoadingStream;
    final text = label?.trim() ?? '';
    final says = text.isNotEmpty && text != loading;
    return Semantics(
      label: says ? text : loading,
      liveRegion: true,
      excludeSemantics: true,
      child: Padding(
        // The play button moves below the fold of a half-open phone too.
        padding: EdgeInsets.only(top: DeviceHinge.laptopFoldY(context) ?? 0),
        child: Column(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: says
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                        child: Text(
                          text,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.white.withValues(alpha: 0.85),
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      )
                    : null,
              ),
            ),
            // Repaints every frame, so it gets a layer of its own.
            RepaintBoundary(
              child: SizedBox.square(
                dimension: size,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  strokeCap: StrokeCap.round,
                  color: AppColorScheme.accent,
                  backgroundColor: AppColors.white.withValues(alpha: 0.12),
                ),
              ),
            ),
            const Expanded(child: SizedBox.shrink()),
          ],
        ),
      ),
    );
  }
}
