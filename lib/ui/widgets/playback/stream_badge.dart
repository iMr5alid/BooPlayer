import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:playback_core/playback_core.dart';

import '../../../l10n/app_localizations.dart';
import '../bidi_text.dart';

/// What the player says about the stream: how it plays, what the picture is
/// and, when it isn't the file as it is, why.
class StreamBadgeInfo {
  final StreamPlayMethod method;

  /// Short facts about the picture, such as `4K`, `Dolby Vision` and a bitrate.
  final List<String> facts;

  /// One line per reason the file isn't played as it is.
  final List<String> why;

  /// What stands at the top of the picture: its size, its range and its sound,
  /// as short as they go, like `4K`, `DV` and `ATMOS`.
  final List<String> marks;

  /// Whether the server converts the picture or the sound.
  bool get converted => method == StreamPlayMethod.transcode;

  /// The way it plays, in words.
  String word(AppLocalizations l10n) => switch (method) {
    StreamPlayMethod.directPlay => l10n.directPlay,
    StreamPlayMethod.directStream => l10n.directStream,
    StreamPlayMethod.transcode => l10n.transcoding,
  };

  const StreamBadgeInfo({
    required this.method,
    this.facts = const [],
    this.why = const [],
    this.marks = const [],
  });

  /// Reads the rows of the playback information panel, so the badge can't say
  /// anything the panel doesn't. Null until the way it plays is known.
  static StreamBadgeInfo? fromSections(
    List<Map<String, dynamic>> sections,
    AppLocalizations l10n,
  ) {
    String? row(String title, String label) {
      for (final section in sections) {
        if (section['title'] != title) continue;
        for (final row in section['rows'] as List) {
          if ((row as Map)['label'] == label) return row['value'] as String?;
        }
      }
      return null;
    }

    final played = row(l10n.playback, l10n.playMethod);
    final method = played == l10n.directPlay
        ? StreamPlayMethod.directPlay
        : played == l10n.directStream
        ? StreamPlayMethod.directStream
        : played == l10n.transcoding
        ? StreamPlayMethod.transcode
        : null;
    if (method == null) return null;
    final range = row(l10n.video, l10n.hdr);
    // The rows spell out sizes and what was converted from what, in brackets.
    // The badge only has room for what comes first.
    String brief(String value) => value.split(' (').first.trim();
    return StreamBadgeInfo(
      method: method,
      facts: [
        if (row(l10n.video, l10n.resolution) case final value?) brief(value),
        if (range != null && range != 'SDR') brief(range),
        if (row(l10n.playback, l10n.bitrate) case final value?) brief(value),
      ],
      marks: [
        if (row(l10n.video, l10n.resolution) case final value?)
          brief(value).toUpperCase(),
        if (range != null && range != 'SDR')
          switch (brief(range)) {
            final value when value.startsWith('Dolby Vision') => 'DV',
            final value => value.toUpperCase(),
          },
        ?_soundMark(
          row(l10n.audio, l10n.format),
          row(l10n.audio, l10n.channels),
          l10n,
        ),
      ],
      why: [
        ...?row(
          l10n.playback,
          l10n.playbackInfoWhy,
        )?.split('\n').where((line) => line.trim().isNotEmpty),
      ],
    );
  }

  static String? _soundMark(
    String? format,
    String? channels,
    AppLocalizations l10n,
  ) {
    // What's converted reads "to from", and the first part is what's heard.
    final heard = format?.split(' (').first ?? '';
    if (heard.contains('Atmos')) return 'ATMOS';
    if (heard.contains('DTS:X')) return 'DTS:X';
    if (channels == null) return null;
    if (channels.startsWith(l10n.playbackInfoSurround71)) return '7.1';
    if (channels.startsWith(l10n.playbackInfoSurround51)) return '5.1';
    return null;
  }
}

/// The marks at the top of the picture: what the picture and the sound are,
/// then whether the file plays as it is, with the reason under them when it
/// doesn't. A tap opens the whole story.
class StreamBadge extends StatelessWidget {
  final StreamBadgeInfo info;

  /// Null on a television, where the badge is only there to be read and a
  /// remote passes it by.
  final VoidCallback? onTap;

  /// How much larger than on a phone it's drawn.
  final double scale;

  const StreamBadge({
    super.key,
    required this.info,
    required this.onTap,
    this.scale = 1,
  });

  /// Direct play is good news, so it isn't the accent, which marks choices.
  static const direct = Color(0xFF7FD6A4);
  static const converted = Color(0xFFF0B45E);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final transcode = info.converted;
    final color = transcode ? converted : direct;
    final word = info.word(l10n);
    final shade = [
      Shadow(blurRadius: 5, color: AppColors.black.withValues(alpha: 0.8)),
    ];
    TextStyle? sized(TextStyle? style) =>
        style?.copyWith(fontSize: (style.fontSize ?? 12) * scale);
    final marks = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6 * scale,
            runSpacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final mark in info.marks) _Mark(mark, scale),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    transcode ? Icons.sync_rounded : Icons.bolt_rounded,
                    size: 16 * scale,
                    color: color,
                    shadows: shade,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    word,
                    maxLines: 1,
                    style: sized(text.labelMedium)?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                      shadows: shade,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (info.why.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: BidiText(
                info.why.join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: sized(text.labelSmall)?.copyWith(
                  color: AppColors.white.withValues(alpha: 0.78),
                  height: 1.35,
                  shadows: shade,
                ),
              ),
            ),
        ],
      ),
    );
    if (onTap == null) return marks;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: marks,
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  final String word;
  final double scale;

  const _Mark(this.word, this.scale);

  @override
  Widget build(BuildContext context) {
    final color = AppColors.white.withValues(alpha: 0.82);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.55), width: 1.3),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 6 * scale,
          vertical: 1.5 * scale,
        ),
        child: Text(
          word,
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: color,
            fontSize: 11 * scale,
            height: 1.25,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }
}
