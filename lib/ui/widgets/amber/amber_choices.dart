import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import 'amber_surface.dart';

/// Holds a dialog's choices. On a phone they come up from the bottom, the way
/// this app's menus do, and elsewhere they keep the box they were made in.
class AmberChoices extends StatelessWidget {
  final Color? backgroundColor;
  final ShapeBorder? shape;
  final double maxWidth;
  final Widget child;

  const AmberChoices({
    super.key,
    this.backgroundColor,
    this.shape,
    this.maxWidth = 560,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (!amberTouch) {
      return Dialog(
        backgroundColor: backgroundColor,
        shape: shape,
        child: child,
      );
    }
    final screen = MediaQuery.sizeOf(context);
    // Holding a search field, it moves out of the keyboard's way.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final room = screen.height - keyboard;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: TweenAnimationBuilder(
          tween: Tween(
            begin: MediaQuery.disableAnimationsOf(context) ? 0.0 : 0.35,
            end: 0.0,
          ),
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          builder: (context, down, child) =>
              FractionalTranslation(translation: Offset(0, down), child: child),
          child: SizedBox(
            width: math.min(screen.width, math.max(maxWidth, 560)),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: room * 0.78),
              child: Material(
                color: AppColorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(top: 12),
                        decoration: BoxDecoration(
                          color: AppColorScheme.onSurface.withValues(
                            alpha: 0.28,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Flexible(child: child),
                    SizedBox(height: MediaQuery.paddingOf(context).bottom),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
