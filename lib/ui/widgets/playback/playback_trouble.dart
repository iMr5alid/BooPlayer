import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../l10n/app_localizations.dart';
import '../bidi_text.dart';

/// Asks, along the bottom of the picture, whether to lower the quality a
/// little. Only shown after a long wait, and nothing changes without a yes.
class StallOfferStrip extends StatelessWidget {
  /// The limit on offer.
  final int mbps;

  /// What the stream needs now, when it's known.
  final int? currentMbps;
  final VoidCallback onLower;
  final VoidCallback onKeep;

  const StallOfferStrip({
    super.key,
    required this.mbps,
    required this.onLower,
    required this.onKeep,
    this.currentMbps,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final padding = MediaQuery.paddingOf(context);
    final current = currentMbps;
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: _stripShade,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            padding.left + 24 - _Word.side,
            44,
            padding.right + 24 - _Word.side,
            14,
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 24,
            runSpacing: 4,
            children: [
              // In line with the words below, which stand in from their edges.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _Word.side),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.playerStallTitle,
                      style: text.titleMedium?.copyWith(color: AppColors.white),
                    ),
                    if (current != null)
                      Text(
                        l10n.playerStallBody(l10n.bitrateValueMbps(current)),
                        style: text.bodySmall?.copyWith(
                          color: AppColors.white.withValues(alpha: 0.75),
                        ),
                      ),
                  ],
                ),
              ),
              Wrap(
                spacing: 6,
                children: [
                  _Word(
                    label: l10n.playerStallLower(l10n.bitrateValueMbps(mbps)),
                    color: AppColorScheme.accent,
                    onTap: onLower,
                  ),
                  _Word(
                    label: l10n.playerStallKeep,
                    color: AppColors.white.withValues(alpha: 0.85),
                    onTap: onKeep,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Says for a few seconds, along the bottom of the picture, that it's less than
/// the one in the file and why. Nothing to answer, so it takes no focus.
class LoweredPictureStrip extends StatelessWidget {
  final String reason;

  const LoweredPictureStrip({super.key, required this.reason});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final padding = MediaQuery.paddingOf(context);
    return IgnorePointer(
      child: Semantics(
        liveRegion: true,
        child: Material(
          type: MaterialType.transparency,
          child: DecoratedBox(
            decoration: _stripShade,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                padding.left + 24,
                44,
                padding.right + 24,
                padding.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    AppLocalizations.of(context).playerLoweredTitle,
                    style: text.titleMedium?.copyWith(color: AppColors.white),
                  ),
                  BidiText(
                    reason,
                    style: text.bodyMedium?.copyWith(
                      color: AppColors.white.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final _stripShade = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
    colors: [
      AppColors.black.withValues(alpha: 0.92),
      AppColors.black.withValues(alpha: 0.72),
      AppColors.black.withValues(alpha: 0),
    ],
    stops: const [0, 0.6, 1],
  ),
);

/// What the player shows in place of a picture that isn't coming: the reason
/// and what can be done about it, never just black.
class PlaybackTroubleView extends StatelessWidget {
  final String reason;

  /// What the player itself reported, for whoever is asked for help.
  final String? detail;

  /// The way on besides trying again, such as a lower quality.
  final ({String label, VoidCallback onTap})? other;
  final VoidCallback onRetry;
  final VoidCallback onBack;

  const PlaybackTroubleView({
    super.key,
    required this.reason,
    required this.onRetry,
    required this.onBack,
    this.detail,
    this.other,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final detail = this.detail;
    final other = this.other;
    return Material(
      color: AppColors.black,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.playerTroubleTitle,
                    textAlign: TextAlign.center,
                    style: text.headlineSmall?.copyWith(color: AppColors.white),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    reason,
                    textAlign: TextAlign.center,
                    style: text.bodyLarge?.copyWith(
                      color: AppColors.white.withValues(alpha: 0.82),
                      height: 1.5,
                    ),
                  ),
                  if (detail != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      detail,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.ltr,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(
                        color: AppColors.white.withValues(alpha: 0.45),
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.white,
                      foregroundColor: AppColors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 30,
                        vertical: 13,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: onRetry,
                    child: Text(l10n.tryAgain),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      if (other != null)
                        _Word(
                          label: other.label,
                          color: AppColorScheme.accent,
                          onTap: other.onTap,
                        ),
                      _Word(
                        label: l10n.back,
                        color: AppColors.white.withValues(alpha: 0.8),
                        onTap: onBack,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A word that does something, with room for a thumb and nothing around it.
class _Word extends StatelessWidget {
  static const side = 14.0;

  final String label;
  final Color color;
  final VoidCallback onTap;

  const _Word({required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: side, vertical: 12),
          child: Text(
            label,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: color),
          ),
        ),
      ),
    );
  }
}
