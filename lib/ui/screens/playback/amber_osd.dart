import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show AppScope;

import '../../../l10n/app_localizations.dart';
import '../../../util/platform_detection.dart';
import 'osd_buttons.dart';

/// Whether the player wears this app's own controls. A TV and a desktop keep
/// the ones made for a remote and a mouse.
bool get amberOsd =>
    AppScope.current.ownInterface &&
    PlatformDetection.useMobileUi &&
    !PlatformDetection.isTV;

/// The order the buttons under the seek bar start in. The first few stand in
/// the row, and the rest wait behind More.
const amberOsdOrder = [
  OsdButton.syncPlay,
  OsdButton.subtitles,
  OsdButton.audio,
  OsdButton.episodes,
  OsdButton.castControls,
  OsdButton.speed,
  OsdButton.quality,
  OsdButton.cast,
  OsdButton.queue,
  OsdButton.chapters,
  OsdButton.zoom,
  OsdButton.orientation,
  OsdButton.pictureInPicture,
  OsdButton.castAndCrew,
  OsdButton.favorite,
  OsdButton.info,
  OsdButton.volume,
  OsdButton.fullscreen,
  OsdButton.floatOnTop,
];

/// A word short enough to stand under a button.
String amberOsdCaption(AppLocalizations l10n, OsdButton button) =>
    switch (button) {
      OsdButton.speed => l10n.playerCaptionSpeed,
      OsdButton.quality => l10n.quality,
      OsdButton.zoom => l10n.playerCaptionZoom,
      OsdButton.orientation => l10n.playerCaptionRotation,
      OsdButton.castAndCrew => l10n.playerCaptionCrew,
      OsdButton.favorite => l10n.favorites,
      OsdButton.info => l10n.playerCaptionInfo,
      OsdButton.queue => l10n.playerCaptionQueue,
      OsdButton.pictureInPicture => l10n.playerCaptionWindow,
      OsdButton.castControls => l10n.cast,
      _ => button.label(l10n),
    };

/// Play or pause as a white disc, the one loud thing on the picture.
class AmberPlayButton extends StatelessWidget {
  final bool playing;
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final double size;

  const AmberPlayButton({
    super.key,
    required this.playing,
    required this.onPressed,
    this.focusNode,
    this.size = 70,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      label: playing ? l10n.pause : l10n.play,
      button: true,
      child: Material(
        color: AppColors.white,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          focusNode: focusNode,
          onTap: onPressed,
          child: SizedBox.square(
            dimension: size,
            child: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: size * 0.6,
              color: AppColors.black,
            ),
          ),
        ),
      ),
    );
  }
}

/// The buttons under the seek bar, each over its word. More swaps the row for
/// the ones that didn't fit, so none of them is lost.
class AmberOsdRow extends StatefulWidget {
  final List<({OsdButton button, Widget child})> entries;

  /// Runs when More is pressed, so the controls know they're in use.
  final VoidCallback onInteract;

  const AmberOsdRow({
    super.key,
    required this.entries,
    required this.onInteract,
  });

  /// How many stand in the row with More beside them.
  static const int leading = 5;

  /// The side of a button's own touch area.
  static const double extent = 42;

  static const double _cell = 74;
  static const double _height = 62;

  @override
  State<AmberOsdRow> createState() => _AmberOsdRowState();
}

class _AmberOsdRowState extends State<AmberOsdRow> {
  bool _more = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final entries = widget.entries;
    // More takes a place of its own, so one button too many isn't worth it.
    final split = entries.length > AmberOsdRow.leading + 1;
    final shown = !split
        ? entries
        : _more
        ? entries.skip(AmberOsdRow.leading).toList()
        : entries.take(AmberOsdRow.leading).toList();
    final cells = [
      for (final entry in shown)
        (caption: amberOsdCaption(l10n, entry.button), child: entry.child),
      if (split)
        (
          caption: _more ? l10n.back : l10n.more,
          child: SizedBox.square(
            dimension: AmberOsdRow.extent,
            child: IconButton(
              padding: EdgeInsets.zero,
              onPressed: () {
                widget.onInteract();
                setState(() => _more = !_more);
              },
              icon: Icon(
                _more ? Icons.undo_rounded : Icons.more_horiz_rounded,
                color: AppColors.white,
                size: 24,
              ),
            ),
          ),
        ),
    ];

    return SizedBox(
      height: AmberOsdRow._height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final fit = cells.isEmpty
              ? AmberOsdRow._cell
              : constraints.maxWidth / cells.length;
          final width = fit.clamp(56.0, 104.0);
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final cell in cells)
                    SizedBox(
                      width: width,
                      child: Column(
                        children: [
                          cell.child,
                          Text(
                            cell.caption,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.fade,
                            textAlign: TextAlign.center,
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(
                              color: AppColors.white.withValues(alpha: 0.72),
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
