import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../util/focus/key_event_utils.dart';
import 'amber_surface.dart';

/// A question of the app's own, with its answers under one another.
class AmberQuestion extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final List<Widget> children;

  const AmberQuestion({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onSurface;
    return Dialog(
      backgroundColor: AppColorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(icon, size: 40, color: AppColorScheme.accent),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: text.titleLarge?.copyWith(
                  color: on,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                body,
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(
                  color: on.withValues(alpha: 0.8),
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 22),
              for (final (index, child) in children.indexed) ...[
                if (index > 0) const SizedBox(height: 8),
                child,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One answer of an [AmberQuestion].
class AmberAnswer extends StatefulWidget {
  final String label;

  /// What picking it does, in smaller words under the label.
  final String? note;

  /// The one that's best for most, where a remote starts.
  final bool advised;

  /// What it's set to now, which gets a tick.
  final bool chosen;
  final VoidCallback onPressed;

  const AmberAnswer({
    super.key,
    required this.label,
    required this.onPressed,
    this.note,
    this.advised = false,
    this.chosen = false,
  });

  @override
  State<AmberAnswer> createState() => _AmberAnswerState();
}

class _AmberAnswerState extends State<AmberAnswer> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    // A remote lights the one it's on, and a finger sees the one advised.
    final lit = amberTv ? _focused : widget.advised;
    final ink = lit ? AppColorScheme.onAccent : AppColorScheme.onSurface;
    final text = Theme.of(context).textTheme;
    final note = widget.note;
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: note == null
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          textAlign: note == null ? TextAlign.center : TextAlign.start,
          style: text.titleSmall?.copyWith(
            color: ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (note != null)
          Text(
            note,
            style: text.bodySmall?.copyWith(color: ink.withValues(alpha: 0.75)),
          ),
      ],
    );
    return Semantics(
      button: true,
      selected: widget.chosen ? true : null,
      label: [widget.label, ?note].join('. '),
      excludeSemantics: true,
      onTap: widget.onPressed,
      child: Focus(
        autofocus: widget.advised,
        onFocusChange: (focused) => setState(() => _focused = focused),
        onKeyEvent: (_, event) => handleOneShotSelect(event, widget.onPressed),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            constraints: const BoxConstraints(minHeight: 48),
            alignment: note == null
                ? Alignment.center
                : AlignmentDirectional.centerStart,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              color: lit
                  ? AppColorScheme.accent
                  : AppColorScheme.onSurface.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(24),
            ),
            child: widget.chosen
                ? Row(
                    spacing: 12,
                    children: [
                      Expanded(child: words),
                      Icon(Icons.check_rounded, size: 22, color: ink),
                    ],
                  )
                : words,
          ),
        ),
      ),
    );
  }
}
