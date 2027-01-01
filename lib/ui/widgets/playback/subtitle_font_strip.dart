import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../l10n/app_localizations.dart';
import '../../../playback/subtitle_fonts.dart';
import '../../../preference/user_preferences.dart';
import '../amber/amber_surface.dart';
import '../overlay_sheet.dart';

/// Opens the subtitle fonts along the top of the player, clear of the subtitles
/// under it, so a tap shows on the line being read.
Future<void> showSubtitleFontStrip(
  BuildContext context, {
  bool useRootNavigator = true,
}) => showFocusRestoringDialog<void>(
  context: context,
  useRootNavigator: useRootNavigator,
  useSafeArea: false,
  barrierColor: Colors.transparent,
  builder: (_) => const Align(
    alignment: Alignment.topCenter,
    child: SubtitleFontStrip(),
  ),
);

/// Opens the same fonts as a sheet, for the settings page.
Future<void> showSubtitleFontSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColorScheme.surface,
      builder: (context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: const SafeArea(top: false, child: SubtitleFontList()),
      ),
    );

/// What a font is shown with before its own letters: a line in the script it
/// draws. Not translated, since it's there for its letters.
String subtitleFontSample(SubtitleFont font) =>
    font.arabic ? 'هكذا تظهر الترجمة' : 'Subtitles look like this';

/// Holds the choice of a font: which one is on, which is being fetched and
/// which couldn't be. The preference only changes once the font is on the
/// device, so a failed download leaves the old one in place.
class SubtitleFontChoice extends ChangeNotifier {
  final _prefs = GetIt.instance<UserPreferences>();
  final fonts = SubtitleFonts.instance;
  String? fetching;
  String? failed;
  bool _closed = false;

  String get current => _prefs.get(UserPreferences.subtitlesFont);

  Future<void> pick(String family) async {
    failed = null;
    fetching = null;
    if (family.isNotEmpty && fonts.flutterFamily(family) == null) {
      fetching = family;
      _notify();
      final loaded = await fonts.load(family);
      // Another one was picked while this came down.
      if (_closed || fetching != family) return;
      fetching = null;
      if (!loaded) {
        failed = family;
        _notify();
        return;
      }
    }
    await _prefs.set(UserPreferences.subtitlesFont, family);
    _notify();
  }

  void _notify() {
    if (!_closed) notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}

/// A line drawn in [font] as soon as it's here. Fetches it when first shown,
/// so only the fonts scrolled to are downloaded.
class _FontSample extends StatefulWidget {
  final SubtitleFont font;
  final TextStyle style;

  const _FontSample({required this.font, required this.style});

  @override
  State<_FontSample> createState() => _FontSampleState();
}

class _FontSampleState extends State<_FontSample> {
  @override
  void initState() {
    super.initState();
    if (SubtitleFonts.instance.flutterFamily(widget.font.family) == null) {
      unawaited(
        SubtitleFonts.instance.load(widget.font.family).then((_) {
          if (mounted) setState(() {});
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final family = SubtitleFonts.instance.flutterFamily(widget.font.family);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: family == null ? 0.35 : 1,
      child: Text(
        subtitleFontSample(widget.font),
        textDirection: widget.font.arabic
            ? TextDirection.rtl
            : TextDirection.ltr,
        maxLines: 1,
        style: widget.style.copyWith(fontFamily: family),
      ),
    );
  }
}

/// The fonts in one line that scrolls sideways, over a shade rather than in a
/// box.
class SubtitleFontStrip extends StatefulWidget {
  const SubtitleFontStrip({super.key});

  @override
  State<SubtitleFontStrip> createState() => _SubtitleFontStripState();
}

class _SubtitleFontStripState extends State<SubtitleFontStrip> {
  final _choice = SubtitleFontChoice();
  final _selected = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _selected.currentContext;
      if (context != null) Scrollable.ensureVisible(context, alignment: 0.5);
    });
  }

  @override
  void dispose() {
    _choice.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final padding = MediaQuery.paddingOf(context);
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.black.withValues(alpha: 0.92),
              AppColors.black.withValues(alpha: 0.78),
              AppColors.black.withValues(alpha: 0),
            ],
            stops: const [0, 0.65, 1],
          ),
        ),
        child: Padding(
          padding: EdgeInsets.only(top: padding.top + 8, bottom: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(
                  left: padding.left + 20,
                  right: padding.right + 20,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.subtitleFontPlayerTitle,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: AppColors.white,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.close,
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColors.white,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              ListenableBuilder(
                listenable: _choice,
                builder: (context, _) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.only(
                    left: padding.left + 10,
                    right: padding.right + 10,
                  ),
                  child: Row(
                    children: [
                      _stripItem(context, null, l10n.defaultLabel),
                      for (final font in subtitleFonts)
                        _stripItem(context, font, font.family),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stripItem(BuildContext context, SubtitleFont? font, String name) {
    final l10n = AppLocalizations.of(context);
    final family = font?.family ?? '';
    final selected = family == _choice.current;
    final text = Theme.of(context).textTheme;
    final sample = text.titleLarge!.copyWith(
      color: AppColors.white,
      height: 1.35,
    );
    return Semantics(
      key: selected ? _selected : null,
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => unawaited(_choice.pick(family)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 40,
                child: Center(
                  child: font == null
                      ? Text(l10n.defaultLabel, style: sample)
                      : _FontSample(font: font, style: sample),
                ),
              ),
              _status(l10n, font, name, selected, text.bodySmall!),
              AmberUnderline(shown: selected),
            ],
          ),
        ),
      ),
    );
  }

  Widget _status(
    AppLocalizations l10n,
    SubtitleFont? font,
    String name,
    bool selected,
    TextStyle style,
  ) {
    if (font == null) return Text('', style: style);
    final failed = _choice.failed == font.family;
    return Text(
      failed ? l10n.subtitleFontDownloadFailed(name) : name,
      style: style.copyWith(
        color: failed
            ? AppColorScheme.statusRequested
            : selected
            ? AppColorScheme.accent
            : AppColors.white.withValues(alpha: 0.6),
      ),
    );
  }
}

/// The fonts down a page, the ones that draw Arabic first.
class SubtitleFontList extends StatefulWidget {
  const SubtitleFontList({super.key});

  @override
  State<SubtitleFontList> createState() => _SubtitleFontListState();
}

class _SubtitleFontListState extends State<SubtitleFontList> {
  final _choice = SubtitleFontChoice();

  @override
  void dispose() {
    _choice.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rows = <Widget Function(BuildContext)>[
      (_) => _heading(l10n.subtitleFont, large: true),
      (context) => _row(context, null, l10n.defaultLabel),
      (_) => _heading(l10n.subtitleFontArabicGroup),
      for (final font in subtitleFonts)
        if (font.arabic) (context) => _row(context, font, font.family),
      (_) => _heading(l10n.subtitleFontLatinGroup),
      for (final font in subtitleFonts)
        if (!font.arabic) (context) => _row(context, font, font.family),
    ];
    return ListenableBuilder(
      listenable: _choice,
      builder: (context, _) => ListView.builder(
        padding: const EdgeInsets.only(bottom: 16),
        itemCount: rows.length,
        itemBuilder: (context, index) => rows[index](context),
      ),
    );
  }

  Widget _heading(String label, {bool large = false}) => Padding(
    padding: EdgeInsets.fromLTRB(24, large ? 0 : 18, 24, 6),
    child: Text(
      label,
      style: large
          ? Theme.of(context).textTheme.titleLarge?.copyWith(
              color: AppColorScheme.onSurface,
              fontWeight: FontWeight.w700,
            )
          : Theme.of(context).textTheme.labelLarge?.copyWith(
              color: AppColorScheme.onSurface.withValues(alpha: 0.55),
            ),
    ),
  );

  Widget _row(BuildContext context, SubtitleFont? font, String name) {
    final l10n = AppLocalizations.of(context);
    final family = font?.family ?? '';
    final selected = family == _choice.current;
    final failed = font != null && _choice.failed == family;
    final text = Theme.of(context).textTheme;
    final sample = text.titleLarge!.copyWith(
      color: AppColorScheme.onSurface,
      height: 1.4,
    );
    return Semantics(
      selected: selected,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
        onTap: () => unawaited(_choice.pick(family)),
        title: Align(
          alignment: AlignmentDirectional.centerStart,
          child: font == null
              ? Text(name, style: sample)
              : _FontSample(font: font, style: sample),
        ),
        subtitle: font == null
            ? null
            : Text(
                failed ? l10n.subtitleFontDownloadFailed(name) : name,
                style: text.bodySmall?.copyWith(
                  color: failed
                      ? AppColorScheme.statusRequested
                      : selected
                      ? AppColorScheme.accent
                      : AppColorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
        trailing: _choice.fetching == family && family.isNotEmpty
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : selected
            ? Icon(Icons.check_rounded, color: AppColorScheme.accent)
            : null,
      ),
    );
  }
}
