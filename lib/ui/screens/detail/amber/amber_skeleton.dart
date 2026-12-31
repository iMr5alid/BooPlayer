import 'package:flutter/material.dart';

import '../../../widgets/skeleton/skeleton_shimmer.dart';
import '../detail_layout_metrics.dart';
import 'amber_detail_content.dart' show amberArtHeight;

/// The blocks the Amber details page shows while a title loads, where the
/// logo, the facts, Play and the buttons are about to be.
class AmberSkeleton extends StatelessWidget {
  const AmberSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final landscape = detailUsesLandscapeLayout(context);
    final size = MediaQuery.sizeOf(context);
    final art = amberArtHeight(size, landscape: landscape);

    Widget box(double width, double height, double radius) => SkeletonBox(
      width: width,
      height: height,
      borderRadius: BorderRadius.circular(radius),
    );

    final block = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: landscape
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        box(landscape ? 360 : 220, 56, 10),
        const SizedBox(height: 16),
        box(200, 14, 7),
        const SizedBox(height: 22),
        if (landscape)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              box(190, 58, 29),
              for (var i = 0; i < 4; i++) box(58, 58, 29),
            ],
          )
        else ...[
          box(double.infinity, 58, 29),
          const SizedBox(height: 12),
          Row(
            spacing: 10,
            children: [
              for (var i = 0; i < 5; i++)
                Expanded(child: box(double.infinity, 54, 16)),
            ],
          ),
        ],
      ],
    );

    if (landscape) {
      return SizedBox(
        height: art,
        child: Align(
          alignment: AlignmentDirectional.bottomStart,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: (size.width * 0.05).clamp(28.0, 90.0),
              vertical: 24,
            ),
            child: block,
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(20, art - 90, 20, 0),
      child: block,
    );
  }
}
