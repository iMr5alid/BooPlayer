import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../../data/services/other_copy.dart' show TitleVersion;
import '../../../../l10n/app_localizations.dart';
import '../../../../util/focus/key_event_utils.dart';
import '../../../widgets/amber/amber_marks.dart';
import '../../../widgets/amber/amber_surface.dart';
import '../../../widgets/navigation_layout.dart';

/// Every quality a title is there in, side by side with the one Play opens
/// marked. Another one is a press away. They stand under the buttons, and on a
/// phone right under Play, where there's no room to say what they are.
class AmberVersions extends StatefulWidget {
  final List<TitleVersion> versions;

  /// Which of them is open, or null when none of them is.
  final int? current;
  final bool centered;
  final ValueChanged<TitleVersion> onPicked;

  /// Where a remote comes in, and where it goes on to from here.
  final FocusNode node;
  final VoidCallback onUp;
  final VoidCallback onDown;

  const AmberVersions({
    super.key,
    required this.versions,
    required this.current,
    required this.centered,
    required this.onPicked,
    required this.node,
    required this.onUp,
    required this.onDown,
  });

  @override
  State<AmberVersions> createState() => _AmberVersionsState();
}

class _AmberVersionsState extends State<AmberVersions> {
  final List<FocusNode> _nodes = [];

  @override
  void dispose() {
    for (final node in _nodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _go(int to) {
    if (to < 0) {
      NavigationLayout.focusNavbar();
      return;
    }
    if (to < widget.versions.length) _nodes[to].requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    while (_nodes.length < widget.versions.length) {
      _nodes.add(FocusNode(debugLabel: 'version-${_nodes.length}'));
    }
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Focus(
      focusNode: widget.node,
      skipTraversal: true,
      // The remote goes on to the one that isn't open yet.
      onFocusChange: (_) {
        if (!widget.node.hasPrimaryFocus) return;
        _go(widget.current == 0 ? 1 : 0);
      },
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        alignment: widget.centered ? WrapAlignment.center : WrapAlignment.start,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (!amberTouch)
            Text(
              AppLocalizations.of(context).versionsHere,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColorScheme.onBackground.withValues(alpha: 0.72),
                fontWeight: FontWeight.w500,
              ),
            ),
          for (final (index, version) in widget.versions.indexed)
            _Version(
              name: version.name,
              open: index == widget.current,
              node: _nodes[index],
              onPressed: () {
                if (index != widget.current) widget.onPicked(version);
              },
              onUp: widget.onUp,
              onDown: widget.onDown,
              onLeft: () => _go(rtl ? index + 1 : index - 1),
              onRight: () => _go(rtl ? index - 1 : index + 1),
            ),
        ],
      ),
    );
  }
}

class _Version extends StatefulWidget {
  final String name;
  final bool open;
  final FocusNode node;
  final VoidCallback onPressed;
  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onLeft;
  final VoidCallback onRight;

  const _Version({
    required this.name,
    required this.open,
    required this.node,
    required this.onPressed,
    required this.onUp,
    required this.onDown,
    required this.onLeft,
    required this.onRight,
  });

  @override
  State<_Version> createState() => _VersionState();
}

class _VersionState extends State<_Version> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final open = widget.open;
    final lit = amberTv && _focused;
    final ink = lit
        ? AppColorScheme.onAccent
        : open
        ? AppColorScheme.accent
        : AppColorScheme.onBackground;
    return Semantics(
      button: true,
      selected: open,
      label: '${AppLocalizations.of(context).versionsHere} ${widget.name}',
      excludeSemantics: true,
      onTap: widget.onPressed,
      child: Focus(
        focusNode: widget.node,
        onFocusChange: (focused) => setState(() => _focused = focused),
        onKeyEvent: dpadKeyHandler(
          onSelect: widget.onPressed,
          onUp: widget.onUp,
          onDown: widget.onDown,
          onLeft: widget.onLeft,
          onRight: widget.onRight,
        ),
        child: AmberPressable(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 36,
              constraints: const BoxConstraints(minWidth: 62),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: lit
                    ? AppColorScheme.accent
                    : open
                    ? AppColorScheme.accent.withValues(alpha: 0.16)
                    : AppColorScheme.onBackground.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 5,
                children: [
                  if (open) Icon(Icons.check_rounded, size: 17, color: ink),
                  Text(
                    widget.name,
                    textDirection: TextDirection.ltr,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: ink,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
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
}
