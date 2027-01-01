import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../../data/services/other_copy.dart' show TitleVersion;
import '../../../../l10n/app_localizations.dart';
import '../../../widgets/amber/amber_marks.dart';
import '../../../widgets/track_selector_dialog.dart';

/// Goes to the one other version there is, or asks which of them.
Future<void> pickVersion(
  BuildContext context,
  List<TitleVersion> versions,
  ValueChanged<TitleVersion> onPicked,
) async {
  if (versions.length == 1) return onPicked(versions.single);
  final picked = await TrackSelectorDialog.show(
    context,
    title: AppLocalizations.of(context).selectVersion,
    options: [for (final version in versions) TrackOption(label: version.name)],
  );
  if (picked != null && picked < versions.length) onPicked(versions[picked]);
}

/// What a round button says: the quality it goes to, over two arrows.
class AmberVersionMark extends StatelessWidget {
  /// None when there's more than one to choose from.
  final String? name;
  final double size;
  final Color color;

  const AmberVersionMark({
    super.key,
    required this.name,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final name = this.name;
    final arrows = Icon(
      Icons.swap_horiz_rounded,
      size: size * (name == null ? 0.75 : 0.5),
      color: color,
    );
    if (name == null) return arrows;
    // The button it's on says the same in full.
    return ExcludeSemantics(
      child: SizedBox(
        width: size * 1.25,
        height: size * 1.15,
        child: FittedBox(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                textDirection: TextDirection.ltr,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: color,
                  fontSize: size * 0.48,
                  height: 1.05,
                  fontWeight: FontWeight.w800,
                ),
              ),
              arrows,
            ],
          ),
        ),
      ),
    );
  }
}

/// Says that a title is there in another quality too.
class AmberVersionNote extends StatelessWidget {
  final List<TitleVersion> versions;

  const AmberVersionNote({super.key, required this.versions});

  @override
  Widget build(BuildContext context) => Text(
    AppLocalizations.of(context)
        .otherVersion(versions.map((version) => version.name).join(' · ')),
    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: AppColorScheme.accent,
      fontWeight: FontWeight.w700,
      height: 1.3,
    ),
  );
}

/// Says under a title's marks that it's there in another quality too, and goes
/// to it with a tap.
class AmberVersionChip extends StatelessWidget {
  final List<TitleVersion> versions;
  final ValueChanged<TitleVersion> onPicked;

  const AmberVersionChip({
    super.key,
    required this.versions,
    required this.onPicked,
  });

  @override
  Widget build(BuildContext context) {
    return AmberPressable(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => pickVersion(context, versions, onPicked),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 7,
            children: [
              Icon(
                Icons.swap_horiz_rounded,
                size: 20,
                color: AppColorScheme.accent,
              ),
              Flexible(child: AmberVersionNote(versions: versions)),
            ],
          ),
        ),
      ),
    );
  }
}
