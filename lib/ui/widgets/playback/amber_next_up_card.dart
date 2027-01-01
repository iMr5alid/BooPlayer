import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../l10n/app_localizations.dart';
import '../../../util/countdown_clock.dart';
import '../../../util/platform_detection.dart';
import '../bidi_text.dart';
import '../offline_aware_image.dart';

/// This app's own card for what comes next: a small picture beside its name
/// on a dark pane, with nothing drawn around it or over the picture.
class AmberNextUpCard extends StatelessWidget {
  final String title;

  /// Which episode it is, or when it airs.
  final String note;
  final String? imageUrl;

  /// What goes on under the words.
  final Widget? marks;

  /// The button besides the one that closes the card. Without a [label] there
  /// is none.
  final String? label;
  final IconData icon;
  final VoidCallback? onAction;
  final VoidCallback onClose;
  final FocusNode? actionFocus;
  final FocusNode? closeFocus;

  /// Runs from 0 to 1 over [timeoutMs].
  final Animation<double> countdown;
  final int timeoutMs;
  final bool showsRing;
  final bool showsTimer;

  const AmberNextUpCard({
    super.key,
    required this.title,
    required this.note,
    required this.imageUrl,
    required this.marks,
    required this.label,
    required this.icon,
    required this.onAction,
    required this.onClose,
    required this.actionFocus,
    required this.closeFocus,
    required this.countdown,
    required this.timeoutMs,
    required this.showsRing,
    required this.showsTimer,
  });

  static const double _buttonHeight = 46;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final label = this.label;
    final width = PlatformDetection.isTV
        ? 400.0
        : math.min(350.0, MediaQuery.sizeOf(context).width - 32);
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: width,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColorScheme.background.withValues(alpha: 0.86),
          borderRadius: BorderRadius.circular(26),
          boxShadow: const [
            BoxShadow(
              color: Colors.black45,
              blurRadius: 24,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (imageUrl case final url?) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: width * 0.36,
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: ColoredBox(
                          color: AppColorScheme.surfaceVariant,
                          child: OfflineAwareImage(
                            imageUrl: url,
                            fit: BoxFit.cover,
                            placeholder: (_, _) => const SizedBox.shrink(),
                            errorWidget: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(child: _words(l10n)),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (label != null) ...[
                  Expanded(
                    child: _CardButton(
                      focusNode: actionFocus,
                      main: true,
                      label: label,
                      onPressed: onAction,
                      builder: (ink) => _action(label, ink),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                _CardButton(
                  focusNode: closeFocus,
                  main: false,
                  label: l10n.close,
                  onPressed: onClose,
                  builder: (ink) =>
                      Icon(Icons.close_rounded, size: 22, color: ink),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _words(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        l10n.upNext,
        maxLines: 1,
        style: TextStyle(
          color: AppColorScheme.accent,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          height: 1.3,
        ),
      ),
      const SizedBox(height: 2),
      BidiText(
        title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: AppColorScheme.onBackground,
          fontSize: 16,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
      ),
      if (note.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            note,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColorScheme.onBackground.withValues(alpha: 0.65),
              fontSize: 13,
              height: 1.3,
            ),
          ),
        ),
      ?marks,
    ],
  );

  Widget _action(String label, Color ink) {
    final counts = timeoutMs > 0;
    final style = TextStyle(
      color: ink,
      fontSize: 15,
      fontWeight: FontWeight.w700,
      height: 1.2,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 9,
      children: [
        if (showsRing && counts)
          SizedBox.square(
            dimension: 24,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: countdown,
                    builder: (context, _) => CircularProgressIndicator(
                      value: (1 - countdown.value).clamp(0.0, 1.0),
                      strokeWidth: 2.5,
                      color: ink,
                      backgroundColor: ink.withValues(alpha: 0.2),
                    ),
                  ),
                ),
                Icon(icon, size: 14, color: ink),
              ],
            ),
          )
        else
          Icon(icon, size: 22, color: ink),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        if (showsTimer && counts)
          AnimatedBuilder(
            animation: countdown,
            builder: (context, _) => Text(
              countdownClock((timeoutMs * (1 - countdown.value) / 1000).ceil()),
              style: style.copyWith(
                color: ink.withValues(alpha: 0.65),
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
      ],
    );
  }
}

/// Gold where the remote is. A finger has no place of its own, so there the
/// main button is the gold one.
class _CardButton extends StatefulWidget {
  final FocusNode? focusNode;
  final bool main;
  final String label;
  final VoidCallback? onPressed;
  final Widget Function(Color ink) builder;

  const _CardButton({
    required this.focusNode,
    required this.main,
    required this.label,
    required this.onPressed,
    required this.builder,
  });

  @override
  State<_CardButton> createState() => _CardButtonState();
}

class _CardButtonState extends State<_CardButton> {
  bool _focused = false;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.select &&
            event.logicalKey != LogicalKeyboardKey.enter) {
      return KeyEventResult.ignored;
    }
    widget.onPressed?.call();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final gold = PlatformDetection.isTV ? _focused : widget.main;
    final ink = gold ? AppColorScheme.onAccent : on;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onPressed,
      child: Focus(
        focusNode: widget.focusNode,
        autofocus: widget.main && widget.focusNode == null,
        onFocusChange: (focused) => setState(() => _focused = focused),
        onKeyEvent: _onKey,
        child: Material(
          color: gold ? AppColorScheme.accent : on.withValues(alpha: 0.12),
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            canRequestFocus: false,
            onTap: widget.onPressed,
            child: SizedBox(
              height: AmberNextUpCard._buttonHeight,
              width: widget.main ? null : AmberNextUpCard._buttonHeight,
              child: Padding(
                padding: widget.main
                    ? const EdgeInsets.symmetric(horizontal: 16)
                    : EdgeInsets.zero,
                child: Center(child: widget.builder(ink)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
