import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../util/idiom/app_ui_idiom.dart';
import '../amber/amber_surface.dart';

const String kCleanSettingsFontFamily = 'NotoSans';

Widget withCleanSettingsTypography(BuildContext context, Widget child) {
  final theme = Theme.of(context);
  final apple = AppUiIdiomResolver.isApple && !amberTouch;
  // The app's own theme reads as well here as anywhere, so it keeps its font.
  final spec = ThemeRegistry.active;
  final family = amberTouch && spec.id == ThemeRegistry.amberId
      ? spec.fontFamily ?? kCleanSettingsFontFamily
      : kCleanSettingsFontFamily;
  final cleanTextTheme = theme.textTheme.apply(
    fontFamily: family,
  );
  final cleanPrimaryTextTheme = theme.primaryTextTheme.apply(
    fontFamily: family,
  );

  TextStyle? cleanStyle(TextStyle? style, TextStyle? fallback) {
    final base = style ?? fallback;
    if (base == null) return null;
    return base.copyWith(fontFamily: family);
  }

  return Theme(
    data: theme.copyWith(
      scaffoldBackgroundColor: apple
          ? Color.alphaBlend(
              Colors.white.withValues(alpha: 0.05),
              theme.scaffoldBackgroundColor,
            )
          : null,
      textTheme: cleanTextTheme,
      primaryTextTheme: cleanPrimaryTextTheme,
      listTileTheme: theme.listTileTheme.copyWith(
        titleTextStyle: cleanStyle(
          theme.listTileTheme.titleTextStyle,
          cleanTextTheme.bodyLarge,
        ),
        subtitleTextStyle: cleanStyle(
          theme.listTileTheme.subtitleTextStyle,
          cleanTextTheme.bodyMedium,
        ),
      ),
      dialogTheme: theme.dialogTheme.copyWith(
        titleTextStyle: cleanStyle(
          theme.dialogTheme.titleTextStyle,
          cleanTextTheme.titleLarge,
        ),
        contentTextStyle: cleanStyle(
          theme.dialogTheme.contentTextStyle,
          cleanTextTheme.bodyMedium,
        ),
      ),
    ),
    // NotoSans stands in for the theme's font here, so the pixel font's
    // shrink is undone. The wrapper is always present so a theme change
    // never rebuilds the screen below it.
    child: MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(
          MediaQuery.textScalerOf(context).scale(1) /
              ThemeRegistry.active.textScale,
        ),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(fontFamily: family),
        child: child,
      ),
    ),
  );
}
