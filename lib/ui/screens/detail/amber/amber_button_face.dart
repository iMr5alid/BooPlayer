import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../widgets/adaptive/sf_symbol.dart';
import '../../../widgets/amber/amber_marks.dart';
import '../../../widgets/amber/amber_surface.dart';

/// How far the title behind the Play pill has been watched, and the line
/// under its label, like the time it picks up from.
typedef AmberPlayProgress = ({double fraction, String? caption});

/// What the buttons of one row share: the progress behind Play, and how wide
/// each of the rest is where they split the row between them.
class AmberActionsScope extends InheritedWidget {
  final AmberPlayProgress? progress;
  final double? tileWidth;

  const AmberActionsScope({
    super.key,
    this.progress,
    this.tileWidth,
    required super.child,
  });

  static AmberActionsScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AmberActionsScope>();

  @override
  bool updateShouldNotify(AmberActionsScope oldWidget) =>
      progress != oldWidget.progress || tileWidth != oldWidget.tileWidth;
}

/// Lays the row out on a phone: Play across the width, and the rest spread
/// evenly under it.
class AmberActionRow extends StatelessWidget {
  final Widget? primary;
  final List<Widget> tiles;

  /// What stands between Play and the rest.
  final Widget? under;

  const AmberActionRow({
    super.key,
    required this.primary,
    required this.tiles,
    this.under,
  });

  static const double gap = 4;

  /// Fewer buttons than this keep the size they'd have in a full row.
  static const int minColumns = 4;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = tiles.length < minColumns ? minColumns : tiles.length;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return AmberActionsScope(
          progress: AmberActionsScope.maybeOf(context)?.progress,
          // A hair under, so rounding never pushes the last one to a new line.
          tileWidth: width - 0.1,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (primary != null) SizedBox(width: double.infinity, child: primary),
              if (under != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: under,
                )
              else if (primary != null && tiles.isNotEmpty)
                const SizedBox(height: 14),
              if (tiles.isNotEmpty)
                Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  alignment: WrapAlignment.center,
                  children: tiles,
                ),
            ],
          ),
        );
      },
    );
  }
}

/// One button of a details page in this app's own look. Play is a white pill
/// that fills up as the title is watched. The rest are bare icons over a word
/// on a phone, and glass circles beside Play where there's width for one line.
class AmberButtonFace extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Widget Function(double size, Color color)? iconBuilder;
  final bool isPrimary;
  final bool isActive;
  final Color? activeColor;
  final bool focused;

  /// A phone's row: Play spans it and the rest share the line under it.
  final bool compact;
  final double scale;

  const AmberButtonFace({
    super.key,
    required this.label,
    required this.icon,
    required this.iconBuilder,
    required this.isPrimary,
    required this.isActive,
    required this.activeColor,
    required this.focused,
    required this.compact,
    this.scale = 1,
  });

  static const double _playHeight = 58;
  static const double _tileHeight = 58;

  Color get _idleColor => isActive
      // One color for everything that's on, whatever the other looks give it.
      ? (_markKind == null ? activeColor : null) ?? AppColorScheme.accent
      : AppColorScheme.onBackground;

  @override
  Widget build(BuildContext context) => AmberPressable(
    child: isPrimary ? _play(context) : _secondary(context),
  );

  Widget _play(BuildContext context) {
    final progress = AmberActionsScope.maybeOf(context)?.progress;
    final white = AppColorScheme.onBackground;
    final ink = AppColorScheme.background;
    final caption = progress?.caption;
    final height = _playHeight * scale;
    final radius = BorderRadius.circular(height / 2);
    final text = Theme.of(context).textTheme;

    final content = Padding(
      padding: EdgeInsets.symmetric(horizontal: 28 * scale),
      child: Row(
        mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AdaptiveIcon(
            icon ?? Icons.play_arrow_rounded,
            color: ink,
            size: 28 * scale,
          ),
          SizedBox(width: 10 * scale),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleMedium?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 17 * scale,
                    height: 1.25,
                  ),
                ),
                if (caption != null)
                  Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(
                      color: ink.withValues(alpha: 0.65),
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5 * scale,
                      height: 1.2,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          if (focused)
            BoxShadow(
              color: AppColorScheme.accent.withValues(alpha: 0.55),
              blurRadius: 24 * scale,
            ),
        ],
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: focused
              ? Border.all(color: AppColorScheme.accent, width: 3)
              : null,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: SizedBox(
            height: height,
            width: compact ? double.infinity : null,
            // A pill as wide as its label can't stretch a fill sideways, so
            // the fill is painted behind it instead of laid out.
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: _fill(context, white, progress?.fraction),
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
  }

  /// White up to where the title was left, and grayer after it. All white for
  /// one that isn't started.
  Gradient _fill(BuildContext context, Color white, double? fraction) {
    final rest = Color.lerp(white, AppColorScheme.background, 0.28)!;
    final stop = fraction == null || fraction <= 0
        ? 1.0
        : fraction.clamp(0.04, 0.98);
    return LinearGradient(
      begin: AlignmentDirectional.centerStart,
      end: AlignmentDirectional.centerEnd,
      colors: [white, white, stop == 1 ? white : rest, stop == 1 ? white : rest],
      stops: [0, stop, stop, 1],
    );
  }

  /// The buttons that turn something on and off move as they do.
  AmberMarkKind? get _markKind => switch (icon) {
    Icons.favorite => AmberMarkKind.list,
    Icons.thumb_up => AmberMarkKind.like,
    Icons.check_circle || Icons.check_circle_outline => AmberMarkKind.watched,
    _ => null,
  };

  /// The same mark drawn in outline until it's on, so an idle row stays light.
  IconData get _lineIcon => switch (icon) {
    Icons.playlist_add => Icons.playlist_add_rounded,
    Icons.download_for_offline => Icons.file_download_outlined,
    Icons.more_horiz || null => Icons.more_horiz_rounded,
    final other => other,
  };

  /// A word short enough to stand under an icon. The full label is read out
  /// and shown on a long press.
  String _caption(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return switch (icon) {
      Icons.favorite => l10n.favorites,
      Icons.check_circle || Icons.check_circle_outline => l10n.watched,
      Icons.playlist_add => l10n.playlist,
      _ => label,
    };
  }

  Widget _secondary(BuildContext context) {
    final color = focused ? AppColorScheme.background : _idleColor;
    final size = (compact ? 27.0 : 24.0) * scale;
    final mark = switch (_markKind) {
      final kind? => AmberMark(
        kind: kind,
        active: isActive,
        color: color,
        size: size,
      ),
      null =>
        iconBuilder?.call(size * (compact ? 1.2 : 1.4), color) ??
            AdaptiveIcon(_lineIcon, color: color, size: size),
    };
    final on = AppColorScheme.onBackground;

    if (compact) {
      return Tooltip(
        message: label,
        child: Semantics(
          label: label,
          button: true,
          child: SizedBox(
            width: AmberActionsScope.maybeOf(context)?.tileWidth ?? 60,
            height: _tileHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: focused ? on : null,
                borderRadius: BorderRadius.circular(16),
              ),
              child: ExcludeSemantics(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(height: 32, child: Center(child: mark)),
                    const SizedBox(height: 3),
                    Text(
                      _caption(context),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      textScaler: MediaQuery.textScalerOf(
                        context,
                      ).clamp(maxScaleFactor: 1.15),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: focused ? color : on.withValues(alpha: 0.68),
                        fontWeight: FontWeight.w500,
                        fontSize: 11.5,
                        letterSpacing: 0,
                        height: 1.3,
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

    final side = _playHeight * scale;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: label,
          button: true,
          child: SizedBox.square(
            dimension: side,
            child: focused
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      color: on,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColorScheme.accent.withValues(alpha: 0.5),
                          blurRadius: 20 * scale,
                        ),
                      ],
                    ),
                    child: Center(child: mark),
                  )
                : AmberGlass(radius: side / 2, child: Center(child: mark)),
          ),
        ),
      ],
    );
  }
}
