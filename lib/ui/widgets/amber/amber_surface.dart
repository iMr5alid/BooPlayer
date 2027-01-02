import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show AppScope;

import '../../../booplayer/boo_icons.dart';
import '../../../util/platform_detection.dart';
import '../baked_blur_image.dart' show BakedColors;
import '../bounded_network_image.dart';

/// The pieces this app's own screens are built from: words and icons that
/// stand bare on the page, and a page colored by its art.

/// Whether this device wears the app's own look for touch. A TV has its
/// own, under [amberTv], and a desktop keeps the screens made for a mouse.
bool get amberTouch =>
    AppScope.current.ownInterface &&
    PlatformDetection.useMobileUi &&
    !PlatformDetection.isTV;

/// Whether this is a TV wearing the app's own look: an icon column on the left
/// and pages moved through with a remote.
bool get amberTv => AppScope.current.ownInterface && PlatformDetection.isTV;

/// Whether either look of the app's own is on, for what both draw alike.
bool get amberLook => amberTouch || amberTv;

/// Draws the gold ring of the posters around [child] while the remote is on
/// it, for a button made for touch. Nothing anywhere else.
class AmberTvRing extends StatefulWidget {
  final Widget child;

  /// The corners of [child], which is round without them.
  final double radius;

  /// How far off [child] the ring is.
  final double gap;

  const AmberTvRing({
    super.key,
    this.radius = 999,
    this.gap = 3,
    required this.child,
  });

  @override
  State<AmberTvRing> createState() => _AmberTvRingState();
}

class _AmberTvRingState extends State<AmberTvRing> {
  static const double _width = 3;

  bool _lit = false;

  @override
  Widget build(BuildContext context) {
    if (!amberTv) return widget.child;
    final out = -widget.gap - _width;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (lit) => setState(() => _lit = lit),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          widget.child,
          if (_lit)
            Positioned.fill(
              left: out,
              top: out,
              right: out,
              bottom: out,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(
                      widget.radius + widget.gap + _width,
                    ),
                    border: Border.all(
                      color: AppColorScheme.accent,
                      width: _width,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Dark glass: a light film over whatever is behind it, with a hairline edge.
///
/// It's a flat fill rather than a live blur. The pages under it are black or
/// already blurred, where a blur would cost a frame and show nothing.
class AmberGlass extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  /// Drawn brighter, for the piece under a pointer or with focus.
  final bool lit;

  const AmberGlass({
    super.key,
    required this.child,
    this.radius = 999,
    this.padding = EdgeInsets.zero,
    this.lit = false,
  });

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: on.withValues(alpha: lit ? 0.24 : 0.11),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: on.withValues(alpha: lit ? 0.5 : 0.1)),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// A round glass button with one icon in it, like Back over a poster.
class AmberIconButton extends StatelessWidget {
  final IconData? icon;

  /// One of [BooIcons], in place of [icon].
  final String? asset;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final Color? color;

  /// Darkens the glass, for a button that sits on a bright picture.
  final bool overArt;

  const AmberIconButton({
    super.key,
    this.icon,
    this.asset,
    required this.tooltip,
    required this.onPressed,
    this.size = 44,
    this.color,
    this.overArt = false,
  }) : assert((icon == null) != (asset == null));

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final button = Tooltip(
      message: tooltip,
      child: Material(
        color: overArt
            ? AppColors.black.withValues(alpha: 0.35)
            : on.withValues(alpha: 0.11),
        shape: CircleBorder(
          side: BorderSide(color: on.withValues(alpha: 0.12)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox.square(
            dimension: size,
            child: switch (asset) {
              final asset? => Center(
                child: BooIcon(asset, size: size * 0.52, color: color ?? on),
              ),
              null => Icon(icon, size: size * 0.5, color: color ?? on),
            },
          ),
        ),
      ),
    );
    return AmberTvRing(child: button);
  }
}

/// A word to pick something by, with nothing drawn around it. The picked one
/// takes the accent and a short line under it.
class AmberChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? iconColor;
  final bool selected;
  final VoidCallback onTap;

  /// Larger and always bright, for a row of places to go rather than choices.
  final bool prominent;

  const AmberChip({
    super.key,
    required this.label,
    this.icon,
    this.iconColor,
    required this.selected,
    required this.onTap,
    this.prominent = false,
  });

  static const double height = 44;

  /// The room either side of the word, which is part of what can be tapped.
  static const double sidePadding = 11;

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final accent = AppColorScheme.accent;
    final text = Theme.of(context).textTheme;
    final fg = selected
        ? accent
        : on.withValues(alpha: prominent ? 0.95 : 0.62);
    return Semantics(
      button: true,
      selected: selected,
      child: InkResponse(
        onTap: onTap,
        containedInkWell: true,
        highlightShape: BoxShape.rectangle,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: sidePadding),
            child: IntrinsicWidth(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: AmberUnderline.gap),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(
                          icon,
                          size: prominent ? 20 : 18,
                          color: selected ? fg : iconColor ?? fg,
                        ),
                        SizedBox(width: prominent ? 8 : 7),
                      ],
                      Text(
                        label,
                        maxLines: 1,
                        style: (prominent ? text.titleMedium : text.bodyLarge)
                            ?.copyWith(
                              color: fg,
                              fontWeight: selected || prominent
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              height: 1.2,
                            ),
                      ),
                    ],
                  ),
                  AmberUnderline(shown: selected),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The short line under the picked word of a row.
class AmberUnderline extends StatelessWidget {
  final bool shown;

  const AmberUnderline({super.key, required this.shown});

  static const double _thickness = 2.5;
  static const double _space = 4;

  /// Everything the line takes under a word.
  static const double gap = _thickness + _space;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: _space),
    child: Center(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        height: _thickness,
        width: shown ? 18 : 0,
        decoration: BoxDecoration(
          color: AppColorScheme.accent,
          borderRadius: BorderRadius.circular(_thickness),
        ),
      ),
    ),
  );
}

/// A page's background: its own art blurred until only the colors are left,
/// darker toward the foot so text always reads on it. It's one picture, colors
/// and all, as every full screen a TV paints over another costs it frames.
class AmberAmbient extends StatelessWidget {
  final String? imageUrl;

  /// How much darker still it is, for a page of pictures.
  final double veil;

  const AmberAmbient({
    super.key,
    required this.imageUrl,
    this.veil = 0,
  });

  @override
  Widget build(BuildContext context) {
    final url = imageUrl;
    final base = AppColorScheme.background;
    // One film over another lets through what each of them does.
    double dark(double alpha) => 1 - (1 - alpha) * (1 - veil);
    return RepaintBoundary(
      child: ColoredBox(
        color: base,
        child: url == null || url.isEmpty
            ? null
            : AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                child: SizedBox.expand(
                  key: ValueKey(url),
                  child: BoundedNetworkImage(
                    imageUrl: url,
                    // Only the colors are left of it, so a small decode will
                    // do.
                    scale: 0.25,
                    minWidth: 64,
                    maxWidth: 240,
                    blurSigma: 60,
                    blurColors: BakedColors(
                      under: base,
                      over: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          base.withValues(alpha: dark(0.35)),
                          base.withValues(alpha: dark(0.55)),
                          base.withValues(alpha: dark(0.82)),
                        ],
                        stops: const [0, 0.55, 1],
                      ),
                    ),
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
      ),
    );
  }
}
