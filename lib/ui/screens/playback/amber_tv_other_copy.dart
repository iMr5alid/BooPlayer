import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:playback_core/playback_core.dart';
import 'package:server_core/server_core.dart' show ImageApi, MediaServerClient;

import '../../../data/models/aggregated_item.dart';
import '../../../data/services/media_server_client_factory.dart';
import '../../../data/services/other_copy.dart';
import '../../../l10n/app_localizations.dart';
import '../../../playback/playback_info_sections.dart';
import '../../../preference/user_preferences.dart';
import '../../../util/focus/dpad_keys.dart';
import '../../../util/focus/key_event_utils.dart';
import '../../../util/tv_ui_scale.dart';
import '../../widgets/amber/tv_hero.dart';
import '../../widgets/amber/tv_rows.dart';

/// The copy the viewer was taken to, which isn't left for another in turn.
String? _takenTo;

/// Asks a viewer on a TV what to do about a file with something in it that
/// the device lacks, before the server begins to convert it. Where the server
/// has the title in a file that plays as it is, that's where they're taken.
Future<({ConversionVerdict verdict, OtherCopy? moveTo})> reviewConversion(
  BuildContext context, {
  required dynamic item,
  required StreamResolutionResult resolution,
  required String? clientReason,
  required PlaybackManager manager,
}) async {
  const goOn = (verdict: ConversionAccepted(), moveTo: null);
  if (item is! AggregatedItem) return goOn;
  final features = unsupportedFeatures(
    AppLocalizations.of(context),
    resolution: resolution,
    clientReason: clientReason,
    qualityLimitMbps: userQualityLimitMbps(
      manager.maxBitrateOverrideMbps,
      GetIt.instance<UserPreferences>().get(UserPreferences.maxBitrate),
    ),
  );
  if (features == null) return goOn;
  final client =
      GetIt.instance<MediaServerClientFactory>().getClientIfExists(
        item.serverId,
      ) ??
      GetIt.instance<MediaServerClient>();
  OtherCopy? copy;
  if (_takenTo != item.id) {
    try {
      copy = await findOtherCopy(
        client,
        item,
        refusedSourceId: resolution.mediaSourceId,
        refused: resolution.mediaStreams,
        reasons: features.reasons,
      ).timeout(const Duration(seconds: 5));
    } catch (error) {
      debugPrint('[OtherCopy] The search did not finish: $error');
    }
  }
  if (!context.mounted) return goOn;
  final choice = await Navigator.of(context, rootNavigator: true)
      .push<OtherCopyChoice>(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 260),
          pageBuilder: (_, _, _) => AmberTvOtherCopy(
            item: item,
            imageApi: client.imageApi,
            features: features.names,
            quality: copy?.quality,
          ),
          transitionsBuilder: (_, shown, _, child) =>
              FadeTransition(opacity: shown, child: child),
        ),
      );
  switch (choice) {
    case OtherCopyChoice.lower:
      return goOn;
    case OtherCopyChoice.copy when copy != null:
      _takenTo = copy.item.id;
      return copy.item.id == item.id
          ? (verdict: ConversionReplaced(copy.sourceId), moveTo: null)
          : (verdict: const ConversionStopped(), moveTo: copy);
    default:
      return (verdict: const ConversionStopped(), moveTo: null);
  }
}

enum OtherCopyChoice { copy, lower }

/// Says what in a file the device lacks, each with a red cross, and counts
/// down to the version it can play. Closed without a choice, nothing plays.
class AmberTvOtherCopy extends StatefulWidget {
  final AggregatedItem item;
  final ImageApi imageApi;
  final List<String> features;

  /// What the other version is in, or null where there is none.
  final String? quality;

  const AmberTvOtherCopy({
    super.key,
    required this.item,
    required this.imageApi,
    required this.features,
    required this.quality,
  });

  static const from = 3;

  @override
  State<AmberTvOtherCopy> createState() => _AmberTvOtherCopyState();
}

class _AmberTvOtherCopyState extends State<AmberTvOtherCopy>
    with SingleTickerProviderStateMixin {
  /// A moment to see what the page is about before it counts.
  static const _reading = Duration(milliseconds: 1400);
  static const _red = Color(0xFFFF5A52);

  final _node = FocusNode(debugLabel: 'AmberTvOtherCopy');
  late final AnimationController _count = AnimationController(
    vsync: this,
    duration: const Duration(seconds: AmberTvOtherCopy.from),
  );
  Timer? _start;
  late bool _counting = widget.quality != null;
  bool _done = false;
  int _at = 0;

  @override
  void initState() {
    super.initState();
    if (!_counting) return;
    _count.addStatusListener((status) {
      if (status.isCompleted) _choose(OtherCopyChoice.copy);
    });
    _start = Timer(_reading, () {
      if (mounted && _counting) {
        unawaited(_count.forward().orCancel.catchError((Object _) {}));
      }
    });
  }

  @override
  void dispose() {
    _start?.cancel();
    _count.dispose();
    _node.dispose();
    super.dispose();
  }

  void _choose(OtherCopyChoice? choice) {
    if (_done || !mounted) return;
    _done = true;
    Navigator.of(context).pop(choice);
  }

  void _stop() {
    _start?.cancel();
    _count.stop();
    setState(() {
      _counting = false;
      _at = 0;
    });
  }

  List<(String, VoidCallback)> _buttons(AppLocalizations l10n) {
    final quality = widget.quality;
    return [
      if (quality != null)
        (
          _counting ? l10n.otherCopyNow : l10n.otherCopyGo(quality),
          () => _choose(OtherCopyChoice.copy),
        ),
      if (_counting)
        (l10n.cancel, _stop)
      else ...[
        (l10n.otherCopyLower, () => _choose(OtherCopyChoice.lower)),
        (l10n.back, () => _choose(null)),
      ],
    ];
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final buttons = _buttons(AppLocalizations.of(context));
    final pressed = handleOneShotSelect(event, buttons[_at].$2);
    if (pressed != KeyEventResult.ignored) return pressed;
    if (!event.isActionable) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key.isUpKey || key.isDownKey) return KeyEventResult.handled;
    if (!key.isLeftKey && !key.isRightKey) return KeyEventResult.ignored;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final to = _at + (key.isRightKey != rtl ? 1 : -1);
    if (to >= 0 && to < buttons.length) setState(() => _at = to);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final quality = widget.quality;
    final words = text.headlineSmall?.copyWith(
      color: on,
      height: 1.4,
      fontWeight: FontWeight.w600,
    );
    return Material(
      color: AppColorScheme.background,
      child: Focus(
        focusNode: _node,
        autofocus: true,
        // The buttons change, and the remote with them if one had it.
        descendantsAreFocusable: false,
        onKeyEvent: _onKey,
        child: Stack(
          fit: StackFit.expand,
          children: [
            TvHeroArt(item: widget.item, imageApi: widget.imageApi),
            ColoredBox(color: AppColorScheme.background.withValues(alpha: 0.5)),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: tvSide,
                vertical: tvPx(60),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: tvPx(1240)),
                    child: Text(
                      l10n.otherCopyTitle,
                      style: text.displaySmall?.copyWith(
                        color: on,
                        fontSize: 36,
                        height: 1.4,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  SizedBox(height: tvPx(34)),
                  for (final feature in widget.features.take(5))
                    Padding(
                      padding: EdgeInsets.only(bottom: tvPx(18)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: tvPx(18),
                        children: [
                          Icon(
                            Icons.close_rounded,
                            size: tvPx(50),
                            color: _red,
                          ),
                          Flexible(child: Text(feature, style: words)),
                        ],
                      ),
                    ),
                  SizedBox(height: tvPx(30)),
                  Row(
                    spacing: tvPx(28),
                    children: [
                      if (_counting) _clock(text, on),
                      Flexible(
                        child: Text(
                          quality == null
                              ? l10n.otherCopyNone
                              : _counting
                              ? l10n.otherCopyMoving(quality)
                              : l10n.otherCopyThere(quality),
                          style: words?.copyWith(
                            color: quality == null
                                ? on.withValues(alpha: 0.8)
                                : AppColorScheme.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: tvPx(44)),
                  Row(
                    spacing: tvPx(18),
                    children: [
                      for (final (index, (label, press)) in _buttons(
                        l10n,
                      ).indexed)
                        TvHeroButton(
                          label: label,
                          lit: index == _at,
                          onTap: press,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The ring that empties, with the seconds left in it.
  Widget _clock(TextTheme text, Color on) => AnimatedBuilder(
    animation: _count,
    builder: (context, _) {
      final left = (AmberTvOtherCopy.from * (1 - _count.value)).ceil();
      return SizedBox.square(
        dimension: tvPx(112),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: 1 - _count.value,
              strokeWidth: tvPx(8),
              strokeCap: StrokeCap.round,
              color: AppColorScheme.accent,
              backgroundColor: on.withValues(alpha: 0.16),
            ),
            Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (child, shown) => ScaleTransition(
                  scale: shown,
                  child: FadeTransition(opacity: shown, child: child),
                ),
                child: Text(
                  '${left.clamp(1, AmberTvOtherCopy.from)}',
                  key: ValueKey(left),
                  style: text.headlineMedium?.copyWith(
                    color: on,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
