import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:vector_graphics/vector_graphics_compat.dart'
    show RenderingStrategy;

import '../util/platform_detection.dart';

/// BooPlayer icon set: Phosphor Icons (MIT, see
/// assets/icons/phosphor/PHOSPHOR-LICENSE.txt).
/// Duotone for inactive, Fill for active/selected states.
abstract final class BooIcons {
  static const _base = 'assets/icons/phosphor';
  static const search = '$_base/magnifying-glass-duotone.svg';
  static const home = '$_base/house-duotone.svg';
  static const homeFill = '$_base/house-fill.svg';
  static const layers = '$_base/stack-duotone.svg';
  static const tv = '$_base/television-duotone.svg';
  static const heart = '$_base/heart-duotone.svg';
  static const heartFill = '$_base/heart-fill.svg';
  static const download = '$_base/download-simple-duotone.svg';
  static const play = '$_base/play-fill.svg';
  static const info = '$_base/info-duotone.svg';
  static const bookmark = '$_base/bookmark-simple-duotone.svg';
  static const shuffle = '$_base/shuffle-duotone.svg';
  static const library = '$_base/squares-four-duotone.svg';
  static const libraryFill = '$_base/squares-four-fill.svg';
  static const explore = '$_base/compass-duotone.svg';
  static const exploreFill = '$_base/compass-fill.svg';
  static const searchFill = '$_base/magnifying-glass-fill.svg';
  static const settings = '$_base/gear-six-duotone.svg';
  static const settingsFill = '$_base/gear-six-fill.svg';
  static const calendar = '$_base/calendar-dots-duotone.svg';
  static const accounts = '$_base/users-duotone.svg';
  static const messages = '$_base/chat-circle-dots-duotone.svg';
  static const history = '$_base/clock-counter-clockwise-duotone.svg';
  static const like = '$_base/thumbs-up-duotone.svg';
  static const likeFill = '$_base/thumbs-up-fill.svg';
  static const star = '$_base/star-fill.svg';
  static const ghost = '$_base/ghost-duotone.svg';
}

class BooIcon extends StatelessWidget {
  const BooIcon(this.asset, {super.key, this.size = 24, this.color});
  final String asset;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? Colors.white;
    return SvgPicture.asset(
      asset,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(c, BlendMode.srcIn),
      // A TV draws it once and keeps the picture, where the lines of each icon
      // would be worked out again in a layer of their own on every frame.
      renderingStrategy: PlatformDetection.isTV
          ? RenderingStrategy.raster
          : RenderingStrategy.picture,
    );
  }
}
