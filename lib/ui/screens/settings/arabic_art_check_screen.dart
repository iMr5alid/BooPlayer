import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show MediaServerClient;

import '../../../booplayer/arabic_art_check.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/amber/gold_button.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/focus/request_initial_focus.dart';
import '../../widgets/settings/clean_settings_typography.dart';
import 'settings_app_bar.dart';

/// Says why Arabic posters are missing, from what the server answers about a
/// few titles.
class ArabicArtCheckScreen extends StatefulWidget {
  /// For tests. Made from the active server without one.
  final ArabicArtCheck? check;

  const ArabicArtCheckScreen({super.key, this.check});

  @override
  State<ArabicArtCheckScreen> createState() => _ArabicArtCheckScreenState();
}

class _ArabicArtCheckScreenState extends State<ArabicArtCheckScreen> {
  ArabicArtReport? _report;
  (int, int)? _progress;
  bool _busy = false;

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _report = null;
      _progress = null;
    });
    final check =
        widget.check ??
        ArabicArtCheck(
          items: GetIt.instance<MediaServerClient>().itemsApi,
          pictures: GetIt.instance<MediaServerClient>().adminItemsApi,
        );
    final report = await check.run(
      onProgress: (done, of) {
        if (mounted) setState(() => _progress = (done, of));
      },
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _report = report;
    });
  }

  Future<void> _copy(ArabicArtReport report) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    String? version;
    try {
      final info = await GetIt.instance<MediaServerClient>().systemApi
          .getPublicSystemInfo()
          .timeout(const Duration(seconds: 5));
      version = info['Version']?.toString();
    } catch (_) {
      // The rest of the result is worth copying without it.
    }
    await Clipboard.setData(
      ClipboardData(text: report.toText(server: 'Emby ${version ?? '?'}')),
    );
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l10n.arabicArtCheckCopied)));
  }

  String _verdict(AppLocalizations l10n, ArabicArtReport report) =>
      switch (report.verdict) {
        ArabicArtVerdict.working => l10n.arabicArtCheckWorking(
          report.withArabic,
          report.answers.length,
        ),
        ArabicArtVerdict.pictureBlocked => l10n.arabicArtCheckBlocked,
        ArabicArtVerdict.noneInArabic => l10n.arabicArtCheckNone,
        ArabicArtVerdict.noPictures => l10n.arabicArtCheckNoPictures,
        ArabicArtVerdict.refused => l10n.arabicArtCheckRefused,
        ArabicArtVerdict.unreachable => l10n.arabicArtCheckUnreachable,
        ArabicArtVerdict.noTitles => l10n.arabicArtCheckNoTitles,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final quiet = text.bodyMedium?.copyWith(
      color: AppColorScheme.onBackground.withValues(alpha: 0.6),
    );
    final report = _report;
    final progress = _progress;
    return RequestInitialFocus(
      child: withCleanSettingsTypography(
        context,
        Scaffold(
          appBar: buildSettingsAppBar(context, Text(l10n.arabicArtCheck)),
          body: ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              if (report == null)
                Text(l10n.arabicArtCheckNote, style: quiet)
              else ...[
                Text(_verdict(l10n, report), style: text.titleMedium),
                if (!report.on) ...[
                  const SizedBox(height: 10),
                  Text(l10n.arabicArtCheckOff, style: quiet),
                ],
              ],
              const SizedBox(height: 20),
              Center(
                child: GoldButton(
                  label: report == null
                      ? l10n.arabicArtCheckStart
                      : l10n.arabicArtCheckCopy,
                  busy: _busy,
                  onPressed: () =>
                      unawaited(report == null ? _run() : _copy(report)),
                ),
              ),
              if (_busy && progress != null) ...[
                const SizedBox(height: 12),
                Text(
                  l10n.arabicArtCheckProgress(progress.$1, progress.$2),
                  textAlign: TextAlign.center,
                  style: quiet,
                ),
              ],
              if (report != null) ...[
                const SizedBox(height: 6),
                Center(
                  child: TextButton(
                    onPressed: () => unawaited(_run()),
                    child: Text(l10n.arabicArtCheckAgain),
                  ),
                ),
                const SizedBox(height: 6),
                Text(l10n.arabicArtCheckContents, style: quiet),
                const SizedBox(height: 18),
                for (final answer in report.answers)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: BidiText(
                            answer.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodyLarge,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          answer.failure != null
                              ? l10n.arabicArtCheckLineFailed
                              : l10n.arabicArtCheckLine(
                                  answer.arabic,
                                  answer.pictures,
                                ),
                          style: quiet?.copyWith(
                            color: answer.arabic > 0
                                ? AppColorScheme.accent
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
