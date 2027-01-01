import 'package:flutter/material.dart';
import 'package:server_core/server_core.dart' show AppScope;

import '../../l10n/app_localizations.dart';
import 'amber/amber_question.dart';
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
    return AmberQuestion(
      icon: Icons.warning_amber_rounded,
      title: l10n.qualityWarnTitle,
      body: l10n.qualityWarnBody,
      children: [
        AmberAnswer(
          label: l10n.qualityWarnKeep,
          advised: true,
          onPressed: () => Navigator.of(context).pop(true),
        ),
        AmberAnswer(
          label: l10n.qualityWarnIgnore,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }
}
