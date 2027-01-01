import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import 'amber_surface.dart';

/// The one thing to do on a page or a sheet, across its whole width.
class GoldButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  /// Turns a ring in place of the words, and takes no more presses.
  final bool busy;

  const GoldButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: AmberTvRing(
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColorScheme.accent,
            foregroundColor: AppColorScheme.onAccent,
            disabledBackgroundColor: on.withValues(alpha: 0.1),
            disabledForegroundColor: on.withValues(alpha: 0.45),
            minimumSize: const Size(double.infinity, 54),
            shape: const StadiumBorder(),
            textStyle: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          onPressed: busy ? null : onPressed,
          child: busy
              ? SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: AppColorScheme.accent,
                  ),
                )
              : Text(label),
        ),
      ),
    );
  }
}
