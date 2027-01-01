import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../booplayer/boo_icons.dart';
import '../../../l10n/app_localizations.dart';
import '../../../preference/bottom_nav_tabs.dart';
import '../../navigation/destinations.dart';
import 'bottom_nav_indicator.dart';
import 'bottom_nav_metrics.dart';
import 'bottom_nav_model.dart';
import 'bottom_nav_theme.dart';

/// The places on this app's own bar, in the order they're read. The viewer and
/// the settings are at the top of Home.
enum OwnBarTab {
  home(BooIcons.home, BooIcons.homeFill),
  libraries(BooIcons.library, BooIcons.libraryFill),
  explore(BooIcons.explore, BooIcons.exploreFill);

  const OwnBarTab(this.icon, this.activeIcon);

  final String icon;
  final String activeIcon;

  String label(AppLocalizations l10n) => switch (this) {
    home => l10n.home,
    libraries => l10n.libraries,
    explore => l10n.exploreTitle,
  };

  /// Whether [route] is one of its screens.
  bool isAt(String route) => switch (this) {
    home => route == Destinations.home,
    libraries => bottomNavTabMatchesRoute(BottomNavTab.libraries, route),
    explore => route == Destinations.search,
  };
}

/// This app's own bar: a few places in one capsule and Search in a circle
/// beside it. It slides away while the page is scrolled down, and back on the
/// way up. What stands above it moves down into its place.
class OwnBarView extends StatelessWidget {
  final List<OwnBarTab> tabs;
  final int? activeIndex;
  final BottomNavTheme theme;
  final double bottomInset;
  final double horizontalInset;
  final bool hidden;
  final ValueChanged<OwnBarTab> onTap;
  final VoidCallback onSearch;
  final bool searchActive;

  /// Above the bar, like a download that's running.
  final Widget? header;
  final Widget? miniPlayer;

  const OwnBarView({
    super.key,
    required this.tabs,
    required this.activeIndex,
    required this.theme,
    required this.bottomInset,
    this.horizontalInset = 0,
    this.hidden = false,
    required this.onTap,
    required this.onSearch,
    this.searchActive = false,
    this.header,
    this.miniPlayer,
  });

  static const double _height = BottomNavMetrics.splitHeight;

  /// Between the capsule's edge and the mark behind a tab.
  static const double _inset = 5;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final gap = BottomNavMetrics.floatingBottomGap(bottomInset);
    final bar = Row(
      spacing: BottomNavMetrics.splitGap,
      children: [
        Expanded(
          child: SizedBox(
            height: _height,
            child: _Pane(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: _inset - 3),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: BottomNavSlidingMarker(
                        index: activeIndex,
                        count: tabs.length,
                        // As wide as its cell lets it be.
                        width: double.infinity,
                        height: _height - _inset * 2,
                        top: _inset,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: theme.onBar.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(_height),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (final (index, tab) in tabs.indexed)
                          Expanded(
                            child: _Cell(
                              icon: tab.icon,
                              activeIcon: tab.activeIcon,
                              label: tab.label(l10n),
                              active: index == activeIndex,
                              theme: theme,
                              onTap: () => onTap(tab),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SizedBox.square(
          dimension: _height,
          child: _Pane(
            child: _Cell(
              icon: BooIcons.search,
              activeIcon: BooIcons.searchFill,
              label: l10n.search,
              showLabel: false,
              active: searchActive,
              theme: theme,
              onTap: onSearch,
            ),
          ),
        ),
      ],
    );

    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: BottomNavMetrics.dockMaxWidth,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            BottomNavMetrics.floatingInset + 4 + horizontalInset,
            0,
            BottomNavMetrics.floatingInset + 4 + horizontalInset,
            gap,
          ),
          child: TweenAnimationBuilder(
            tween: Tween(end: hidden ? 1.0 : 0.0),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            builder: (context, away, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final above in [?header, ?miniPlayer])
                  Transform.translate(
                    offset: Offset(
                      0,
                      away * (_height + BottomNavMetrics.capsulePlayerGap),
                    ),
                    child: above,
                  ),
                if (miniPlayer != null)
                  const SizedBox(height: BottomNavMetrics.capsulePlayerGap),
                Transform.translate(
                  offset: Offset(0, away * (_height + gap + 24)),
                  child: Opacity(
                    opacity: 1 - away,
                    child: IgnorePointer(ignoring: hidden, child: bar),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What a part of the bar stands on: dark enough to read over any poster,
/// with what's behind it blurred where the device does that.
class _Pane extends StatelessWidget {
  final Widget child;

  const _Pane({required this.child});

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final blurs = GlassSettings.blursBackdrop;
    final pane = Material(
      color: Color.alphaBlend(
        on.withValues(alpha: 0.11),
        AppColorScheme.background,
      ).withValues(alpha: blurs ? 0.74 : 0.95),
      shape: StadiumBorder(side: BorderSide(color: on.withValues(alpha: 0.12))),
      child: child,
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        shadows: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.4),
            blurRadius: 24,
            spreadRadius: -6,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipPath(
        clipper: const ShapeBorderClipper(shape: StadiumBorder()),
        child: blurs
            ? BackdropFilter.grouped(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: pane,
              )
            : pane,
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  final String icon;
  final String activeIcon;
  final String label;
  final bool showLabel;
  final bool active;
  final BottomNavTheme theme;
  final VoidCallback onTap;

  const _Cell({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.showLabel = true,
    required this.active,
    required this.theme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? theme.accent : theme.onBar.withValues(alpha: 0.88);
    return Semantics(
      button: true,
      selected: active,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: SizedBox.expand(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 4,
            children: [
              BooIcon(
                active ? activeIcon : icon,
                size: showLabel ? 24 : 25,
                color: color,
              ),
              if (showLabel)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.15),
                    style: theme.label(active: active, color: color),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
