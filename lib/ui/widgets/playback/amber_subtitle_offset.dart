import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../l10n/app_localizations.dart';
import '../../../util/platform_detection.dart';
import '../amber/amber_surface.dart';
import '../overlay_sheet.dart';

/// Opens the subtitle timing over the picture, which goes on playing so each
/// step can be seen on the subtitles while it's made.
Future<void> showAmberSubtitleOffset(
  BuildContext context, {
  required double initial,
  required double? min,
  required double? max,
  required ValueChanged<double> onChanged,
  bool useRootNavigator = true,
}) => showFocusRestoringDialog<void>(
  context: context,
  useRootNavigator: useRootNavigator,
  useSafeArea: false,
  barrierDismissible: false,
  barrierColor: Colors.transparent,
  builder: (_) => AmberSubtitleOffset(
    initial: initial,
    min: min,
    max: max,
    onChanged: onChanged,
  ),
);

/// The subtitle timing: the seconds in the middle and a step to each side of
/// it, half a second across and a tenth up and down.
class AmberSubtitleOffset extends StatefulWidget {
  /// In seconds. Below zero shows the subtitles earlier.
  final double initial;
  final double? min;
  final double? max;
  final ValueChanged<double> onChanged;

  const AmberSubtitleOffset({
    super.key,
    required this.initial,
    this.min,
    this.max,
    required this.onChanged,
  });

  static const sideStep = 500;
  static const upStep = 100;

  @override
  State<AmberSubtitleOffset> createState() => _AmberSubtitleOffsetState();
}

class _AmberSubtitleOffsetState extends State<AmberSubtitleOffset> {
  /// In whole milliseconds, so steps add up without drifting.
  late int _ms = (widget.initial * 1000).round();

  /// The step that was just taken, which lights up for a moment.
  int? _lit;

  /// Since when the middle button has been down.
  bool _held = false;

  void _set(int ms) {
    final low = widget.min;
    final high = widget.max;
    if (low != null && ms < low * 1000) ms = (low * 1000).round();
    if (high != null && ms > high * 1000) ms = (high * 1000).round();
    if (ms == _ms) return;
    setState(() => _ms = ms);
    widget.onChanged(ms / 1000);
  }

  void _step(int by) {
    _set(_ms + by);
    setState(() => _lit = by);
    Future<void>.delayed(const Duration(milliseconds: 180), () {
      if (mounted && _lit == by) setState(() => _lit = null);
    });
  }

  void _reset() {
    HapticFeedback.mediumImpact();
    _set(0);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.select || key == LogicalKeyboardKey.enter) {
      if (event is KeyRepeatEvent && !_held) {
        _held = true;
        _reset();
      } else if (event is KeyUpEvent) {
        _held = false;
      }
      return KeyEventResult.handled;
    }
    // Time runs to the right in every language, as it does on the seek bar.
    final by = switch (key) {
      LogicalKeyboardKey.arrowLeft => -AmberSubtitleOffset.sideStep,
      LogicalKeyboardKey.arrowRight => AmberSubtitleOffset.sideStep,
      LogicalKeyboardKey.arrowUp => AmberSubtitleOffset.upStep,
      LogicalKeyboardKey.arrowDown => -AmberSubtitleOffset.upStep,
      _ => null,
    };
    if (by == null) return KeyEventResult.ignored;
    if (event is! KeyUpEvent) _step(by);
    return KeyEventResult.handled;
  }

  /// A number with its sign in front, in one piece in both directions.
  static String _signed(String digits, int sign) =>
      '\u2066${sign < 0
          ? '\u2212'
          : sign > 0
          ? '+'
          : ''}$digits\u2069';

  String _seconds(AppLocalizations l10n) => l10n.subtitleOffsetSeconds(
    _signed((_ms.abs() / 1000).toStringAsFixed(2), _ms.sign),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final on = AppColorScheme.onBackground;
    final remote = PlatformDetection.isTV;
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Material(
        type: MaterialType.transparency,
        child: DecoratedBox(
          // Darkest behind the words, and clear where the subtitles are.
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, 0.62, 0.82, 1],
              colors: [
                Color(0xCC000000),
                Color(0xA6000000),
                Color(0x26000000),
                Color(0x00000000),
              ],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: FractionallySizedBox(
                    heightFactor: 0.8,
                    child: Center(
                      // Larger on a television, which is read from far off.
                      child: SizedBox(
                        height: remote
                            ? MediaQuery.sizeOf(context).height * 0.62
                            : null,
                        child: FittedBox(
                          fit: remote ? BoxFit.contain : BoxFit.scaleDown,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 10,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  l10n.subtitleOffsetTitle,
                                  style: TextStyle(
                                    color: on,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 340,
                                  ),
                                  child: Text(
                                    remote
                                        ? l10n.subtitleOffsetNoteRemote
                                        : l10n.subtitleOffsetNote,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: on.withValues(alpha: 0.7),
                                      fontSize: 13,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                _pad(l10n),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (!remote)
                  PositionedDirectional(
                    top: 12,
                    end: 16,
                    child: AmberIconButton(
                      icon: Icons.close_rounded,
                      tooltip: l10n.close,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pad(AppLocalizations l10n) => Directionality(
    textDirection: TextDirection.ltr,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _arrow(l10n, AmberSubtitleOffset.upStep, Icons.keyboard_arrow_up),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _arrow(
              l10n,
              -AmberSubtitleOffset.sideStep,
              Icons.keyboard_arrow_left,
            ),
            Semantics(
              label: l10n.subtitleOffsetTitle,
              value: _seconds(l10n),
              onLongPressHint: l10n.reset,
              excludeSemantics: true,
              onLongPress: _reset,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: _reset,
                child: SizedBox(
                  width: 164,
                  height: 64,
                  child: Center(
                    child: Text(
                      _seconds(l10n),
                      textDirection: Directionality.of(context),
                      maxLines: 1,
                      style: TextStyle(
                        color: _ms == 0
                            ? AppColorScheme.onBackground
                            : AppColorScheme.accent,
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _arrow(
              l10n,
              AmberSubtitleOffset.sideStep,
              Icons.keyboard_arrow_right,
            ),
          ],
        ),
        _arrow(l10n, -AmberSubtitleOffset.upStep, Icons.keyboard_arrow_down),
      ],
    ),
  );

  Widget _arrow(AppLocalizations l10n, int step, IconData icon) {
    final across = step.abs() == AmberSubtitleOffset.sideStep;
    final color = _lit == step
        ? AppColorScheme.accent
        : AppColorScheme.onBackground;
    final words = l10n.subtitleOffsetStep(_signed('${step.abs()}', step.sign));
    final arrow = Icon(icon, size: 46, color: color);
    final label = Text(
      words,
      textDirection: Directionality.of(context),
      style: TextStyle(
        color: color.withValues(alpha: 0.75),
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.2,
      ),
    );
    // The arrow is on the outside, as the step is away from the middle.
    final outward = step < 0 && across || step > 0 && !across;
    return Semantics(
      button: true,
      label: words,
      excludeSemantics: true,
      onTap: () => _step(step),
      child: InkWell(
        canRequestFocus: false,
        customBorder: const StadiumBorder(),
        onTap: () => _step(step),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: across ? 10 : 30,
            vertical: across ? 14 : 2,
          ),
          child: Flex(
            direction: across ? Axis.horizontal : Axis.vertical,
            mainAxisSize: MainAxisSize.min,
            spacing: across ? 6 : 0,
            children: outward ? [arrow, label] : [label, arrow],
          ),
        ),
      ),
    );
  }
}
