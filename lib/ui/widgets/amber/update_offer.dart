import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../booplayer/app_update.dart';
import '../../../l10n/app_localizations.dart';
import '../overlay_sheet.dart';
import 'amber_notice.dart';
import 'amber_question.dart';
import 'ghost_launch.dart';

/// Tells the viewer of a newer version while [child] is the page they're on.
/// It waits for the opening to finish, and for them to come back from a title
/// or the player.
class UpdateWatch extends StatefulWidget {
  final Widget child;

  const UpdateWatch({super.key, required this.child});

  @override
  State<UpdateWatch> createState() => _UpdateWatchState();
}

class _UpdateWatchState extends State<UpdateWatch> with WidgetsBindingObserver {
  /// Long enough for a page to have slid away.
  static const _settles = Duration(seconds: 1);

  Timer? _timer;
  bool _speaking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GhostLaunch.over.addListener(_soon);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_onTop()) _soon();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _soon();
  }

  @override
  void dispose() {
    _timer?.cancel();
    GhostLaunch.over.removeListener(_soon);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Whether nothing stands over this page.
  bool _onTop() => ModalRoute.isCurrentOf(context) ?? true;

  void _soon() {
    _timer?.cancel();
    _timer = Timer(_settles, () => unawaited(_speak()));
  }

  Future<void> _speak() async {
    if (_speaking ||
        !GhostLaunch.over.value ||
        !GetIt.instance.isRegistered<AppUpdates>()) {
      return;
    }
    _speaking = true;
    try {
      final updates = GetIt.instance<AppUpdates>();
      final found = await updates.due();
      if (found == null || !mounted || !_onTop()) return;
      updates.told();
      await _show(context, updates, found);
    } finally {
      _speaking = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Looks for a newer version because the viewer asked, and answers either way.
Future<void> checkForAppUpdate(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final updates = GetIt.instance<AppUpdates>();
  NewVersion? found;
  try {
    found = await updates.look();
  } catch (_) {
    AmberNotice.show(l10n.couldNotCheckForUpdates);
    return;
  }
  if (found == null) {
    AmberNotice.show(l10n.youAreUpToDate);
  } else if (context.mounted) {
    await _show(context, updates, found);
  }
}

Future<void> _show(
  BuildContext context,
  AppUpdates updates,
  NewVersion version,
) => showFocusRestoringDialog<void>(
  context: context,
  builder: (_) => UpdateOffer(updates: updates, version: version),
);

enum _Step { asks, downloads, installs, failed }

/// Offers [version], downloads it, and opens Android's installer. Leaving it
/// stops the download.
class UpdateOffer extends StatefulWidget {
  final AppUpdates updates;
  final NewVersion version;

  const UpdateOffer({super.key, required this.updates, required this.version});

  @override
  State<UpdateOffer> createState() => _UpdateOfferState();
}

class _UpdateOfferState extends State<UpdateOffer> {
  final _done = ValueNotifier<double>(0);
  var _step = _Step.asks;

  Future<void> _update() async {
    _done.value = 0;
    setState(() => _step = _Step.downloads);
    try {
      final file = await widget.updates.fetch(
        widget.version,
        onProgress: (done) {
          if (mounted) _done.value = done;
        },
        stopped: () => !mounted,
      );
      if (file == null || !mounted) return;
      final opened = await widget.updates.install(file);
      if (mounted) setState(() => _step = opened ? _Step.installs : _Step.failed);
    } catch (_) {
      if (mounted) setState(() => _step = _Step.failed);
    }
  }

  void _notNow() {
    unawaited(widget.updates.putOff(widget.version));
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _done.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AmberQuestion(
      icon: Icons.system_update_alt_rounded,
      title: l10n.updateOfferTitle(widget.version.version),
      body: switch (_step) {
        _Step.asks => l10n.updateOfferBody,
        _Step.downloads => l10n.downloadingUpdate,
        _Step.installs => l10n.updateOfferAllow,
        _Step.failed => l10n.updateDownloadFailed,
      },
      children: _step == _Step.downloads
          ? [
              _Progress(done: _done),
              AmberAnswer(
                key: const ValueKey('stop'),
                label: l10n.cancel,
                advised: true,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ]
          : [
              AmberAnswer(
                key: ValueKey(_step),
                label: _step == _Step.failed ? l10n.tryAgain : l10n.update,
                advised: true,
                onPressed: () => unawaited(_update()),
              ),
              AmberAnswer(label: l10n.notNow, onPressed: _notNow),
            ],
    );
  }
}

class _Progress extends StatelessWidget {
  final ValueNotifier<double> done;

  const _Progress({required this.done});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: done,
    builder: (context, value, _) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        spacing: 10,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 6,
              color: AppColorScheme.accent,
              backgroundColor: AppColorScheme.onSurface.withValues(alpha: 0.12),
            ),
          ),
          Text(
            '${(value * 100).floor()}%',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}
