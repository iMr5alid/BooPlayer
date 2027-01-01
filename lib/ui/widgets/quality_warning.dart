import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show AppScope;

import '../../l10n/app_localizations.dart';
import '../../util/focus/key_event_utils.dart';
import 'amber/amber_surface.dart';
import 'overlay_sheet.dart';

/// What becomes of [picked] when a viewer picks a quality. One under
/// [original] is advised against first, and they may go back to the original
/// or take it all the same. Null leaves things as they were.
Future<T?> settleQuality<T>(
  BuildContext context, {
  required T picked,
  required T original,
  required bool Function(T value) isLower,
}) async {
  if (!AppScope.current.ownInterface || !isLower(picked)) return picked;
  final keep = await showFocusRestoringDialog<bool>(
    context: context,
    builder: (_) => const _QualityWarning(),
  );
  return switch (keep) {
    true => original,
    false => picked,
    null => null,
  };
}

/// Closes with true to keep the original, and false to go on.
class _QualityWarning extends StatelessWidget {
  const _QualityWarning();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
              Icon(
                Icons.warning_amber_rounded,
                size: 40,
                color: AppColorScheme.accent,
              ),
              const SizedBox(height: 12),
              Text(
                l10n.qualityWarnTitle,
                textAlign: TextAlign.center,
                style: text.titleLarge?.copyWith(
                  color: on,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.qualityWarnBody,
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(
                  color: on.withValues(alpha: 0.8),
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 22),
              _Choice(label: l10n.qualityWarnKeep, keep: true),
              const SizedBox(height: 8),
              _Choice(label: l10n.qualityWarnIgnore, keep: false),
            ],
          ),
        ),
      ),
    );
  }
}

class _Choice extends StatefulWidget {
  final String label;
  final bool keep;

  const _Choice({required this.label, required this.keep});

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  bool _focused = false;

  void _press() => Navigator.of(context).pop(widget.keep);

  @override
  Widget build(BuildContext context) {
    // A remote lights the one it's on, and a finger sees the one advised.
    final lit = amberTv ? _focused : widget.keep;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onTap: _press,
      child: Focus(
        autofocus: widget.keep,
        onFocusChange: (focused) => setState(() => _focused = focused),
        onKeyEvent: (_, event) => handleOneShotSelect(event, _press),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _press,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              color: lit
                  ? AppColorScheme.accent
                  : AppColorScheme.onSurface.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Text(
              widget.label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: lit ? AppColorScheme.onAccent : AppColorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
