import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../l10n/app_localizations.dart';
import '../../widgets/amber/amber_surface.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/playback/seek_icons.dart';
import 'osd_buttons.dart';

/// Whether the player wears this app's own controls.
bool get amberOsd => amberTouch;

/// The order the buttons beside the title start in. The first few stand in the
/// capsule, and the rest wait behind More. Casting and the small window have a
/// capsule of their own at the top.
const amberOsdOrder = [
  OsdButton.syncPlay,
  OsdButton.subtitles,
  OsdButton.audio,
  OsdButton.episodes,
  OsdButton.quality,
  OsdButton.speed,
  OsdButton.castControls,
  OsdButton.cast,
  OsdButton.sleepTimer,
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
      OsdButton.sleepTimer => l10n.playerCaptionSleep,
      _ => button.label(l10n),
    };

/// The buttons that sit at the top of the picture instead of under it.
const amberOsdTop = {
  OsdButton.cast,
  OsdButton.castControls,
  OsdButton.pictureInPicture,
};

/// The icons of the capsule, drawn in one line weight.
IconData amberOsdIcon(OsdButton button) => switch (button) {
  OsdButton.subtitles => CupertinoIcons.captions_bubble,
  OsdButton.audio => CupertinoIcons.waveform,
  OsdButton.episodes => Icons.video_library_outlined,
  OsdButton.quality => CupertinoIcons.square_stack,
  _ => button.icon,
};

/// The skips with their seconds large enough to read, for the lengths that
/// have an icon of their own.
IconData amberSkipIcon(int milliseconds, {required bool forward}) =>
    switch ((milliseconds ~/ 1000, forward)) {
      (10, false) => CupertinoIcons.gobackward_10,
      (15, false) => CupertinoIcons.gobackward_15,
      (30, false) => CupertinoIcons.gobackward_30,
      (10, true) => CupertinoIcons.goforward_10,
      (15, true) => CupertinoIcons.goforward_15,
      (30, true) => CupertinoIcons.goforward_30,
      (_, false) => seekBackIcon(milliseconds),
      _ => seekForwardIcon(milliseconds),
    };

/// The near-black every control on the picture stands on, so white icons read
/// over a snow scene too.
const _plate = Color(0xD9121212);
final _plateEdge = AppColors.white.withValues(alpha: 0.13);

/// A dark round button on the picture. Its icon gives way to a new one with a
/// small turn, and [spin] swings it once per press, the way a skip does.
class AmberOsdDisc extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final double size;
  final double iconSize;

  /// Turns, negative against the clock. Zero keeps the icon still.
  final double spin;

  const AmberOsdDisc({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.focusNode,
    this.size = 58,
    this.iconSize = 32,
    this.spin = 0,
  });

  @override
  State<AmberOsdDisc> createState() => _AmberOsdDiscState();
}

class _AmberOsdDiscState extends State<AmberOsdDisc>
    with SingleTickerProviderStateMixin {
  late final _swing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  bool _down = false;

  @override
  void dispose() {
    _swing.dispose();
    super.dispose();
  }

  void _press() {
    if (widget.spin != 0) _swing.forward(from: 0);
    widget.onPressed();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    button: true,
    child: AnimatedScale(
      scale: _down ? 0.9 : 1,
      duration: const Duration(milliseconds: 130),
      curve: Curves.easeOut,
      child: Material(
        color: _plate,
        shape: CircleBorder(side: BorderSide(color: _plateEdge)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          focusNode: widget.focusNode,
          onTap: _press,
          onHighlightChanged: (down) => setState(() => _down = down),
          child: SizedBox.square(
            dimension: widget.size,
            child: AnimatedBuilder(
              animation: _swing,
              builder: (context, child) => Transform.rotate(
                // Out and back, quick first and soft on the way home.
                angle:
                    widget.spin *
                    2 *
                    math.pi *
                    math.sin(
                      Curves.easeOutCubic.transform(_swing.value) * math.pi,
                    ),
                child: child,
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, animation) => ScaleTransition(
                  scale: Tween(begin: 0.5, end: 1.0).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutBack,
                      reverseCurve: Curves.easeIn,
                    ),
                  ),
                  child: FadeTransition(opacity: animation, child: child),
                ),
                child: Icon(
                  widget.icon,
                  key: ValueKey(widget.icon),
                  size: widget.iconSize,
                  color: AppColors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A row of buttons sharing one dark capsule.
class AmberOsdCapsule extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  const AmberOsdCapsule({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 6),
    this.radius = height / 2,
  });

  static const double height = 48;

  @override
  Widget build(BuildContext context) => Material(
    color: _plate,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: _plateEdge),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

typedef AmberOsdEntry = ({String caption, Widget child});

/// The title on one side and the capsule of buttons on the other, one over
/// the other where there's no room for both. More opens the rest of the
/// buttons with their names, so none of them is lost.
class AmberOsdBar extends StatefulWidget {
  final Widget title;
  final List<AmberOsdEntry> entries;

  /// Runs when More is pressed, so the controls know they're in use.
  final VoidCallback onInteract;

  const AmberOsdBar({
    super.key,
    required this.title,
    required this.entries,
    required this.onInteract,
  });

  /// How many stand in the capsule with More beside them.
  static const int leading = 4;

  /// The side of a button's own touch area.
  static const double extent = 44;

  /// Below this the title goes over the capsule rather than beside it.
  static const double _sideBySide = 600;

  @override
  State<AmberOsdBar> createState() => _AmberOsdBarState();
}

class _AmberOsdBarState extends State<AmberOsdBar> {
  bool _more = false;

  void _toggle() {
    widget.onInteract();
    setState(() => _more = !_more);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final entries = widget.entries;
    // More takes a place of its own, so one button too many isn't worth it.
    final split = entries.length > AmberOsdBar.leading + 1;
    final more = split && _more;
    final shown = split ? entries.take(AmberOsdBar.leading).toList() : entries;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= AmberOsdBar._sideBySide;
        final cell = wide
            ? 61.0
            : ((constraints.maxWidth - 12) / (shown.length + (split ? 1 : 0)))
                  .clamp(AmberOsdBar.extent, 96.0);
        final capsule = AmberOsdCapsule(
          child: SizedBox(
            height: AmberOsdCapsule.height,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in shown)
                  SizedBox(
                    width: cell,
                    child: Center(
                      child: Semantics(
                        label: entry.caption,
                        child: entry.child,
                      ),
                    ),
                  ),
                if (split)
                  SizedBox(
                    width: cell,
                    child: IconButton(
                      onPressed: _toggle,
                      icon: Icon(
                        Icons.more_horiz_rounded,
                        color: AppColors.white,
                        size: 26,
                        semanticLabel: l10n.more,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
        final closed = wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: widget.title),
                  const SizedBox(width: 20),
                  capsule,
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [widget.title, const SizedBox(height: 14), capsule],
              );
        return AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.bottomCenter,
              children: [
                for (final child in previous)
                  Positioned(left: 0, right: 0, bottom: 0, child: child),
                ?current,
              ],
            ),
            child: KeyedSubtree(
              key: ValueKey(more),
              child: more
                  ? _rest(
                      l10n,
                      entries.skip(AmberOsdBar.leading).toList(),
                      constraints.maxWidth,
                    )
                  : closed,
            ),
          ),
        );
      },
    );
  }

  Widget _rest(AppLocalizations l10n, List<AmberOsdEntry> rest, double width) {
    final cells = [
      ...rest,
      (
        caption: l10n.back,
        child: SizedBox.square(
          dimension: AmberOsdBar.extent,
          child: IconButton(
            onPressed: _toggle,
            icon: const Icon(
              Icons.undo_rounded,
              color: AppColors.white,
              size: 24,
            ),
          ),
        ),
      ),
    ];
    final room = width - 20;
    final fit = math.max(1, (room / 72).floor());
    final columns = math.min(fit, cells.length);
    final cell = math.min(room / columns, 104.0);
    return AmberOsdCapsule(
      radius: 26,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: SizedBox(
        width: room,
        child: Wrap(
          alignment: WrapAlignment.center,
          runSpacing: 8,
          children: [
            for (final entry in cells)
              SizedBox(
                width: cell,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    entry.child,
                    Text(
                      entry.caption,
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
  }
}

/// The name of what's playing: its logo with the episode under it, or the
/// words where there's no logo.
class AmberOsdTitle extends StatelessWidget {
  final Widget? logo;
  final String title;

  /// Which episode it is, like `S3:E5`, and what it's called.
  final String? episode;
  final String? episodeName;

  const AmberOsdTitle({
    super.key,
    required this.logo,
    required this.title,
    this.episode,
    this.episodeName,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final detail = [
      ?episode,
      ?episodeName,
    ].where((part) => part.isNotEmpty).join('  ·  ');
    final shade = [
      Shadow(blurRadius: 6, color: AppColors.black.withValues(alpha: 0.7)),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        logo ??
            BidiText(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: (amberTv ? text.headlineMedium : text.titleLarge)
                  ?.copyWith(
                    color: AppColors.white,
                    fontWeight: FontWeight.w700,
                    shadows: shade,
                  ),
            ),
        if (detail.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            detail,
            // The number is always Latin, so the name says which way to read.
            textDirection: textDirectionOf(episodeName ?? detail),
            textAlign: TextAlign.left,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (amberTv ? text.titleMedium : text.bodyMedium)?.copyWith(
              color: AppColors.white.withValues(alpha: 0.72),
              shadows: shade,
            ),
          ),
        ],
      ],
    );
  }
}

/// The seek bar as a plain thick line. The thumb only shows under a finger.
SliderThemeData amberSeekBarTheme(SliderThemeData base) =>
    base.copyWith(trackHeight: 6, thumbShape: const _QuietThumb());

class _QuietThumb extends RoundSliderThumbShape {
  const _QuietThumb() : super(enabledThumbRadius: 7);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    if (activationAnimation.value == 0) return;
    context.canvas.drawCircle(
      center,
      8 * activationAnimation.value,
      Paint()..color = AppColors.white,
    );
  }
}
