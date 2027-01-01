import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../../../data/models/aggregated_item.dart';
import '../../../data/services/download_service.dart';
import '../../../data/services/media_server_client_factory.dart';
import '../../../l10n/app_localizations.dart';
import '../../../preference/user_preferences.dart';
import '../../../util/download_utils.dart';
import '../../screens/downloads/downloads_panel.dart';
import '../bidi_text.dart';
import 'amber_cards.dart';

/// Keeps "282.5 MB" in that order in a line that reads the other way.
String ltrRun(String text) => '\u2066$text\u2069';

/// How far a download is, 0 to 1. Null while that isn't known.
double? downloadFraction(DownloadProgress download) =>
    download.isQueued || download.isFinalizing || download.progress < 0
    ? null
    : download.progress.clamp(0.0, 1.0);

/// "37%", or what stands in for it.
String downloadPercent(AppLocalizations l10n, DownloadProgress download) {
  if (download.isQueued) return l10n.queuedDownload;
  if (download.isFinalizing) return l10n.finalizingDownload;
  final fraction = downloadFraction(download);
  return fraction == null ? '…' : ltrRun('${(fraction * 100).floor()}%');
}

/// "20m" or "1h 5m", in the words a title's own length is given in.
String? downloadTimeLeft(AppLocalizations l10n, DownloadProgress download) {
  final seconds = download.etaSeconds;
  if (seconds == null || download.isQueued || download.isFinalizing) {
    return null;
  }
  final time = seconds < 60
      ? ltrRun(formatEta(seconds))
      : amberRuntime(l10n, Duration(seconds: seconds));
  return l10n.timeRemaining(time);
}

ImageApi? _imagesFor(AggregatedItem item) {
  final getIt = GetIt.instance;
  if (!getIt.isRegistered<MediaServerClientFactory>()) return null;
  return getIt<MediaServerClientFactory>()
      .clientForServerOrActive(item.serverId)
      .imageApi;
}

class _Poster extends StatelessWidget {
  final AggregatedItem? item;
  final String name;
  final double width;

  const _Poster({required this.item, required this.name, required this.width});

  @override
  Widget build(BuildContext context) {
    final item = this.item;
    final images = item == null ? null : _imagesFor(item);
    return SizedBox(
      width: width,
      child: AmberPicture(
        imageUrl: item == null || images == null
            ? null
            : amberPosterUrl(item, images),
        title: item?.seriesName ?? name,
      ),
    );
  }
}

/// One download that's running: its poster, and beside it how far it is and how
/// fast it goes.
class AmberDownloadCard extends StatelessWidget {
  final DownloadProgress download;
  final AggregatedItem? item;

  /// Said under the numbers, when there's something to explain.
  final String? note;
  final VoidCallback onCancel;

  const AmberDownloadCard({
    super.key,
    required this.download,
    required this.item,
    required this.onCancel,
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final quiet = text.bodyMedium?.copyWith(color: on.withValues(alpha: 0.68));
    final series = item?.seriesName;
    final season = item?.parentIndexNumber;
    final episode = item?.indexNumber;
    final name = item?.name ?? download.fileName;
    final underTitle = series == null
        ? null
        : [
            if (season != null && episode != null)
              l10n.seasonEpisodeLabel(season, episode),
            name,
          ].join(' · ');
    final received = download.bytesReceived;
    final total = download.totalBytes;
    final speed = download.bytesPerSecond;
    final fraction = downloadFraction(download);
    final waiting = download.isFinalizing || fraction == null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Poster(item: item, name: name, width: 136),
          const SizedBox(width: 18),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 204),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              BidiText(
                                series ?? name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleMedium?.copyWith(
                                  color: on,
                                  fontWeight: FontWeight.w600,
                                  height: 1.25,
                                ),
                              ),
                              if (underTitle != null)
                                BidiText(
                                  underTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: quiet,
                                ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        color: on.withValues(alpha: 0.8),
                        tooltip: l10n.savedMediaCancelDownload,
                        onPressed: onCancel,
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        downloadPercent(l10n, download),
                        style: (waiting ? text.titleMedium : text.displaySmall)
                            ?.copyWith(
                              color: AppColorScheme.accent,
                              fontWeight: FontWeight.w700,
                              height: 1.15,
                            ),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: download.isQueued ? 0 : fraction,
                          minHeight: 4,
                          color: AppColorScheme.accent,
                          backgroundColor: on.withValues(alpha: 0.16),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (speed != null && !download.isFinalizing)
                        Row(
                          children: [
                            Icon(
                              Icons.arrow_downward_rounded,
                              size: 17,
                              color: on.withValues(alpha: 0.9),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                ltrRun(l10n.downloadSpeed(formatBytes(speed))),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleSmall?.copyWith(
                                  color: on.withValues(alpha: 0.95),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      if (received > 0 && total > 0)
                        Text(
                          l10n.downloadBytesOfTotal(
                            ltrRun(formatBytes(received)),
                            ltrRun(formatBytes(total)),
                          ),
                          style: quiet,
                        ),
                      if (downloadTimeLeft(l10n, download) case final left?)
                        Text(left, style: quiet),
                      if (note case final note?) Text(note, style: quiet),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What helps a download along, over the ones that run.
class DownloadAdvice extends StatelessWidget {
  /// Whether closing the app has already stopped some.
  final bool stopped;

  /// Whether closing the app would stop these.
  final bool endsWithApp;

  const DownloadAdvice({
    super.key,
    required this.stopped,
    required this.endsWithApp,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    Widget line(IconData icon, Color color, String words) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              words,
              style: text.bodyMedium?.copyWith(
                color: on.withValues(alpha: 0.82),
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      child: Column(
        children: [
          line(
            Icons.bolt_rounded,
            AppColorScheme.accent,
            l10n.downloadAdviceOpen,
          ),
          if (stopped || endsWithApp)
            line(
              Icons.error_outline_rounded,
              AppColorScheme.statusRequested,
              stopped ? l10n.downloadStoppedBody : l10n.downloadAdviceClose,
            ),
        ],
      ),
    );
  }
}

/// One download that waits for its turn.
class AmberWaitingDownload extends StatelessWidget {
  final DownloadProgress download;
  final AggregatedItem? item;
  final VoidCallback onCancel;

  const AmberWaitingDownload({
    super.key,
    required this.download,
    required this.item,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final series = item?.seriesName;
    final season = item?.parentIndexNumber;
    final episode = item?.indexNumber;
    final name = item?.name ?? download.fileName;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Row(
        children: [
          _Poster(item: item, name: name, width: 54),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BidiText(
                  series == null
                      ? name
                      : [
                          series,
                          if (season != null && episode != null)
                            l10n.seasonEpisodeLabel(season, episode),
                        ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyLarge?.copyWith(
                    color: on,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  l10n.queuedDownload,
                  style: text.bodySmall?.copyWith(
                    color: on.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded),
            color: on.withValues(alpha: 0.8),
            tooltip: l10n.savedMediaCancelDownload,
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}

/// What's downloading, in a small pill over the tabs. Its X puts it away until
/// something else is downloaded, and Settings has a switch for good.
class AmberDownloadPill extends StatefulWidget {
  const AmberDownloadPill({super.key});

  @override
  State<AmberDownloadPill> createState() => _AmberDownloadPillState();
}

/// The downloads the pill was put away for, which every tab keeps to.
final _putAwayFor = ValueNotifier<Set<String>>(const {});

class _AmberDownloadPillState extends State<AmberDownloadPill> {
  @override
  Widget build(BuildContext context) {
    final getIt = GetIt.instance;
    if (!getIt.isRegistered<DownloadService>()) return const SizedBox.shrink();
    final service = getIt<DownloadService>();
    final prefs = getIt<UserPreferences>();
    return ListenableBuilder(
      listenable: Listenable.merge([service, prefs, _putAwayFor]),
      builder: (context, _) {
        final inFlight = [
          for (final download in service.activeDownloads.values)
            if (download.isInFlight) download,
        ];
        final current =
            inFlight.where((download) => !download.isQueued).firstOrNull ??
            inFlight.firstOrNull;
        final shown =
            current != null &&
            prefs.get(UserPreferences.showDownloadProgress) &&
            !inFlight.every((d) => _putAwayFor.value.contains(d.itemId));
        return AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomCenter,
          child: shown
              ? _pill(context, service, current, inFlight)
              : const SizedBox(width: double.infinity),
        );
      },
    );
  }

  Widget _pill(
    BuildContext context,
    DownloadService service,
    DownloadProgress current,
    List<DownloadProgress> inFlight,
  ) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final item = service.itemOf(current.itemId);
    final name = item?.seriesName ?? item?.name ?? current.fileName;
    final more = inFlight.length - 1;
    final fraction = downloadFraction(current);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Material(
            color: Color.alphaBlend(
              on.withValues(alpha: 0.1),
              AppColorScheme.background,
            ).withValues(alpha: 0.96),
            shape: StadiumBorder(
              side: BorderSide(color: on.withValues(alpha: 0.14)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => showDownloadsDialog(context),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 10, end: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox.square(
                      dimension: 24,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: current.isQueued ? 0 : fraction,
                            strokeWidth: 2.4,
                            color: AppColorScheme.accent,
                            backgroundColor: on.withValues(alpha: 0.18),
                          ),
                          Icon(
                            Icons.arrow_downward_rounded,
                            size: 13,
                            color: on.withValues(alpha: 0.9),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: BidiText(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyMedium?.copyWith(
                          color: on,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (more > 0) ...[
                      const SizedBox(width: 6),
                      Text(
                        ltrRun('+$more'),
                        style: text.bodySmall?.copyWith(
                          color: on.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                    const SizedBox(width: 10),
                    Text(
                      downloadPercent(l10n, current),
                      style: text.bodyMedium?.copyWith(
                        color: AppColorScheme.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      visualDensity: VisualDensity.compact,
                      color: on.withValues(alpha: 0.7),
                      tooltip: l10n.hideDownloadProgress,
                      onPressed: () => _putAwayFor.value = {
                        for (final download in inFlight) download.itemId,
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
