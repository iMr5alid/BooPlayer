import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../util/tv_ui_scale.dart';
import '../navigation_layout.dart';
import 'amber_surface.dart';
import 'tv_rows.dart';

/// Fits a page made for touch to a TV: clear of the icon column, and with the
/// remote on its first button as soon as there's one. Nothing anywhere else.
class AmberTvPage extends StatefulWidget {
  /// Whether the page has what it's for, as opposed to still loading it.
  final bool ready;
  final Widget child;

  /// What the page keeps at its own sides.
  final double sides;

  const AmberTvPage({
    super.key,
    this.ready = true,
    this.sides = 20,
    required this.child,
  });

  @override
  State<AmberTvPage> createState() => _AmberTvPageState();
}

class _AmberTvPageState extends State<AmberTvPage> {
  final _page = FocusNode(
    debugLabel: 'AmberTvPage',
    canRequestFocus: false,
    skipTraversal: true,
  );

  @override
  void initState() {
    super.initState();
    if (widget.ready) _takeFocus();
  }

  @override
  void didUpdateWidget(AmberTvPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ready && !oldWidget.ready) _takeFocus();
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  void _takeFocus() {
    if (!amberTv) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _page.hasFocus) return;
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      // The viewer went to the icons while it loaded.
      if (NavigationLayout.chromeFocusRoots.any((root) => root.hasFocus)) {
        return;
      }
      _page.traversalDescendants.firstOrNull?.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!amberTv) return widget.child;
    final media = MediaQuery.of(context);
    final menu = math.max(0.0, tvRailWidth - widget.sides + tvPx(16));
    final side = math.max(0.0, tvSide - widget.sides);
    return Focus(
      focusNode: _page,
      child: Padding(
        padding: EdgeInsetsDirectional.only(start: menu, end: side),
        // The pages measure their cards by the screen.
        child: MediaQuery(
          data: media.copyWith(
            size: Size(media.size.width - menu - side, media.size.height),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
