import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../bidi_text.dart';
import 'amber_surface.dart';

/// One small line near the top of the screen, for what the app or the server
/// has to say while something plays. There is only ever one: a newer message
/// takes the place of the last, so progress counts up where it stands and the
/// controls below stay clear.
abstract final class AmberNotice {
  /// Where pages are shown. Set once the app is up.
  static GlobalKey<NavigatorState>? navigator;

  static final _now = ValueNotifier<({String text, bool busy})?>(null);
  static OverlayEntry? _entry;
  static Timer? _timer;

  /// Whether this device shows messages this way.
  static bool get ready =>
      amberLook && navigator?.currentState?.overlay?.mounted == true;

  /// Says [text]. With [busy] it turns a ring beside it, and stays for longer
  /// in case the next one takes a while. False when it can't be shown here.
  static bool show(String text, {bool busy = false, Duration? stays}) {
    final overlay = ready ? navigator!.currentState!.overlay : null;
    if (overlay == null || text.trim().isEmpty) return false;
    _now.value = (text: text.trim(), busy: busy);
    final entry = _entry;
    if (entry == null || !entry.mounted) {
      final added = _entry = OverlayEntry(builder: (_) => const _Notice());
      overlay.insert(added);
    }
    _timer?.cancel();
    _timer = Timer(stays ?? timeFor(text, busy: busy), hide);
    return true;
  }

  /// How long [text] stays when nothing says otherwise: time enough to read
  /// it, or for the next word on work that goes on.
  static Duration timeFor(String text, {bool busy = false}) => busy
      ? const Duration(seconds: 30)
      : Duration(milliseconds: math.max(3500, text.length * 75));

  /// Takes the line away. With [only] it does so if that's still what it says.
  static void hide({String? only}) {
    if (only != null && _now.value?.text != only.trim()) return;
    _timer?.cancel();
    _timer = null;
    _now.value = null;
    // It fades out first.
    final entry = _entry;
    Timer(const Duration(milliseconds: 260), () {
      if (_now.value != null || _entry != entry) return;
      _entry = null;
      if (entry?.mounted ?? false) entry!.remove();
    });
  }
}

class _Notice extends StatelessWidget {
  const _Notice();

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final wide = media.size.width > media.size.height;
    return Positioned(
      // Under a player's own title row, which a TV has at the bottom.
      top: media.padding.top + (amberTv ? 44 : (wide ? 62 : 58)),
      left: math.max(media.padding.left, 24),
      right: math.max(media.padding.right, 24),
      child: IgnorePointer(
        child: ValueListenableBuilder(
          valueListenable: AmberNotice._now,
          builder: (context, now, _) => AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            // A new count changes in place rather than fading through.
            child: now == null
                ? const SizedBox.shrink()
                : Center(
                    key: const ValueKey('notice'),
                    child: Semantics(
                      liveRegion: true,
                      child: _line(now.text, busy: now.busy),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _line(String text, {required bool busy}) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: amberTv ? 620 : 460),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Padding(
        padding: amberTv
            ? const EdgeInsets.symmetric(horizontal: 22, vertical: 11)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            if (busy)
              SizedBox.square(
                dimension: amberTv ? 17 : 13,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColorScheme.accent,
                ),
              ),
            Flexible(
              child: DefaultTextStyle(
                style: TextStyle(
                  color: AppColors.white,
                  // Read from across the room.
                  fontSize: amberTv ? 19 : 14,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                ),
                child: BidiText(
                  text,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
