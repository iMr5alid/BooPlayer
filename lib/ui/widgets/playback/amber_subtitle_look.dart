import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:playback_core/playback_core.dart';

import '../../../l10n/app_localizations.dart';
import '../../../playback/subtitle_fonts.dart';
import '../../../playback/subtitle_style.dart';
import '../../../preference/user_preferences.dart';
import '../../../util/platform_detection.dart';
import '../../screens/settings/subtitle_customization_screen.dart'
    show subtitleColorLabel, subtitlePresetColors;
import '../amber/amber_surface.dart';
import '../overlay_sheet.dart';
import 'subtitle_font_strip.dart' show SubtitleFontChoice;

/// Opens the look of the subtitles over the picture, which goes on playing so
/// each change can be seen on the subtitles while it's made.
Future<void> showAmberSubtitleLook(
  BuildContext context, {
  required PlaybackManager manager,
  required UserPreferences prefs,
  bool useRootNavigator = true,
}) => showFocusRestoringDialog<void>(
  context: context,
  useRootNavigator: useRootNavigator,
  useSafeArea: false,
  barrierDismissible: false,
  barrierColor: Colors.transparent,
  builder: (_) => AmberSubtitleLook(
    prefs: prefs,
    hdr: usesHdrSubtitleLook(prefs, manager.currentResolution),
    apply: () => setPrimarySubtitleAppearance(manager, prefs),
  ),
);

/// The font, size, color, box and height of the subtitles, a row for each.
/// The remote picks a row going up and down and changes it going sideways.
class AmberSubtitleLook extends StatefulWidget {
  final UserPreferences prefs;

  /// Whether the picture takes the look kept for HDR.
  final bool hdr;

  /// Hands the saved look to the player.
  final Future<void> Function() apply;

  const AmberSubtitleLook({
    super.key,
    required this.prefs,
    required this.hdr,
    required this.apply,
  });

  static const softBox = 0x80000000;
  static const fullBox = 0xFF000000;

  /// The ones that read well over a picture.
  static const colors = [
    'white',
    'light_gray',
    'gray',
    'yellow',
    'green',
    'cyan',
  ];

  @override
  State<AmberSubtitleLook> createState() => _AmberSubtitleLookState();
}

/// A line of the look: its name, what it is now, and how to move it by one.
typedef _Row = ({
  String label,
  String value,
  Color? swatch,
  ValueChanged<int> move,
});

class _AmberSubtitleLookState extends State<AmberSubtitleLook> {
  final _font = SubtitleFontChoice();
  int _at = 0;

  @override
  void dispose() {
    _font.dispose();
    super.dispose();
  }

  T _pick<T>(T base, T hdr) => widget.hdr ? hdr : base;

  Preference<double> get _size => _pick(
    UserPreferences.subtitlesTextSize,
    UserPreferences.subtitlesHdrTextSize,
  );
  Preference<int> get _box => _pick(
    UserPreferences.subtitlesBackgroundColor,
    UserPreferences.subtitlesHdrBackgroundColor,
  );
  Preference<int> get _color => _pick(
    UserPreferences.subtitlesTextColor,
    UserPreferences.subtitlesHdrTextColor,
  );
  Preference<int> get _weight => _pick(
    UserPreferences.subtitlesTextWeight,
    UserPreferences.subtitlesHdrTextWeight,
  );
  Preference<double> get _height => _pick(
    UserPreferences.subtitlesOffsetPosition,
    UserPreferences.subtitlesHdrOffsetPosition,
  );

  Future<void> _save<T>(Preference<T> preference, T value) async {
    if (widget.prefs.get(preference) == value) return;
    final saved = widget.prefs.set(preference, value);
    if (mounted) setState(() {});
    await saved;
    await widget.apply();
  }

  /// The one [by] places from [now], going around at the ends. A value that
  /// isn't on the list counts as the first.
  static T _around<T>(List<T> all, T now, int by) {
    final at = all.indexOf(now);
    return all[((at < 0 ? 0 : at) + by) % all.length];
  }

  List<_Row> _rows(AppLocalizations l10n) {
    final prefs = widget.prefs;
    final size = prefs.get(_size);
    final box = prefs.get(_box);
    final color = prefs.get(_color);
    final bold = prefs.get(_weight) >= 600;
    final height = prefs.get(_height);
    final family = _font.fetching ?? _font.current;
    final colors = [
      for (final name in AmberSubtitleLook.colors) subtitlePresetColors[name]!,
    ];
    final colorName = subtitlePresetColors.entries
        .where((entry) => entry.value == color)
        .firstOrNull
        ?.key;
    return [
      // The phone has the fonts on a page of their own, each in its letters.
      if (!amberTouch)
        (
          label: l10n.subtitleFont,
          value: _font.failed != null
              ? l10n.subtitleFontDownloadFailed(_font.failed!)
              : _font.fetching != null
              ? '$family…'
              : family.isEmpty
              ? l10n.defaultLabel
              : family,
          swatch: null,
          move: (by) => unawaited(
            _font.pick(
              _around(
                [
                  '',
                  for (final font in subtitleFonts)
                    if (font.arabic) font.family,
                  for (final font in subtitleFonts)
                    if (!font.arabic) font.family,
                ],
                family,
                by,
              ),
            ),
          ),
        ),
      (
        label: l10n.subtitleSize,
        value: '${size.round()}',
        swatch: null,
        move: (by) => unawaited(
          _save(_size, (size + by * 2).clamp(12.0, 48.0).toDouble()),
        ),
      ),
      (
        label: l10n.subtitleLookBox,
        value: Color(box).a == 0
            ? l10n.off
            : Color(box).a == 1
            ? l10n.subtitleLookBoxFull
            : l10n.subtitleLookBoxSoft,
        swatch: null,
        move: (by) => unawaited(
          _save(
            _box,
            _around(
              const [0, AmberSubtitleLook.softBox, AmberSubtitleLook.fullBox],
              Color(box).a == 0
                  ? 0
                  : Color(box).a == 1
                  ? AmberSubtitleLook.fullBox
                  : AmberSubtitleLook.softBox,
              by,
            ),
          ),
        ),
      ),
      (
        label: l10n.textFillColor,
        value: colorName == null
            ? ''
            : subtitleColorLabel(colorName, l10n) ?? '',
        swatch: Color(color),
        move: (by) => unawaited(_save(_color, _around(colors, color, by))),
      ),
      (
        label: l10n.subtitleBold,
        value: bold ? l10n.enabled : l10n.off,
        swatch: null,
        move: (_) => unawaited(_save(_weight, bold ? 400 : 700)),
      ),
      (
        label: l10n.subtitleLookHeight,
        value: l10n.percentValue((height * 100).round()),
        swatch: null,
        move: (by) => unawaited(
          _save(
            _height,
            normalizeSteppedSubtitleOffsetChange(
              storedValue: height,
              proposedValue: height + by * 0.02,
              min: 0,
              max: primarySubtitleMaxOffset,
              step: 0.02,
            ),
          ),
        ),
      ),
    ];
  }

  KeyEventResult _onKey(KeyEvent event) {
    final rows = _rows(AppLocalizations.of(context));
    final key = event.logicalKey;
    final moves = switch (key) {
      LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.arrowDown => true,
      LogicalKeyboardKey.arrowLeft ||
      LogicalKeyboardKey.arrowRight ||
      LogicalKeyboardKey.select ||
      LogicalKeyboardKey.enter => false,
      _ => null,
    };
    if (moves == null) return KeyEventResult.ignored;
    if (event is KeyUpEvent) return KeyEventResult.handled;
    if (moves) {
      final by = key == LogicalKeyboardKey.arrowUp ? -1 : 1;
      setState(() => _at = (_at + by).clamp(0, rows.length - 1));
      return KeyEventResult.handled;
    }
    // More is to the right in every language, as on the seek bar. Holding OK
    // down doesn't run through the choices.
    final ok =
        key == LogicalKeyboardKey.select || key == LogicalKeyboardKey.enter;
    if (!(ok && event is KeyRepeatEvent)) {
      rows[_at].move(key == LogicalKeyboardKey.arrowLeft ? -1 : 1);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final on = AppColorScheme.onBackground;
    final remote = PlatformDetection.isTV;
    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) => _onKey(event),
      child: Material(
        type: MaterialType.transparency,
        child: DecoratedBox(
          // Darkest behind the words, and clear where the subtitles are.
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, 0.6, 0.78, 1],
              colors: [
                Color(0xD9000000),
                Color(0xB3000000),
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
                    heightFactor: 0.72,
                    child: Center(
                      child: FittedBox(
                        fit: remote ? BoxFit.contain : BoxFit.scaleDown,
                        child: SizedBox(
                          width: 440,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: ListenableBuilder(
                              listenable: _font,
                              builder: (context, _) => Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    l10n.subtitleLookRow,
                                    style: TextStyle(
                                      color: on,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (remote) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      l10n.subtitleLookNoteRemote,
                                      style: TextStyle(
                                        color: on.withValues(alpha: 0.7),
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  for (final (at, row) in _rows(l10n).indexed)
                                    _line(l10n, row, lit: !remote || at == _at),
                                ],
                              ),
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

  Widget _line(AppLocalizations l10n, _Row row, {required bool lit}) {
    final on = AppColorScheme.onBackground;
    final remote = PlatformDetection.isTV;
    final ink = lit ? on : on.withValues(alpha: 0.6);
    Widget arrow(int by, IconData icon, String words) => Opacity(
      opacity: lit ? 1 : 0,
      child: IconButton(
        tooltip: remote ? null : words,
        onPressed: () => row.move(by),
        iconSize: 30,
        visualDensity: VisualDensity.compact,
        color: AppColorScheme.accent,
        icon: Icon(icon),
      ),
    );
    return Semantics(
      container: true,
      label: row.label,
      value: row.value,
      child: ExcludeFocus(
        child: SizedBox(
          height: 42,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  row.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ink,
                    fontSize: 17,
                    fontWeight: lit && remote
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    arrow(
                      -1,
                      Icons.chevron_left_rounded,
                      l10n.decreaseValue(row.label),
                    ),
                    SizedBox(
                      width: 150,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 8,
                        children: [
                          if (row.swatch case final swatch?)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: swatch,
                                shape: BoxShape.circle,
                              ),
                              child: const SizedBox.square(dimension: 15),
                            ),
                          Flexible(
                            child: Text(
                              row.value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              textDirection: Directionality.of(context),
                              style: TextStyle(
                                color: lit && remote
                                    ? AppColorScheme.accent
                                    : ink,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    arrow(
                      1,
                      Icons.chevron_right_rounded,
                      l10n.increaseValue(row.label),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
