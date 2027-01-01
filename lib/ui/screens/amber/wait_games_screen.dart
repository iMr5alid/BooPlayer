import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../../../booplayer/wait_games.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../data/services/amber_catalog.dart';
import '../../../data/services/download_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../preference/user_preferences.dart';
import '../../../util/download_utils.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_downloads.dart';
import '../../widgets/amber/amber_page_header.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/offline_aware_image.dart';

/// Opens the games over everything, for as long as a download takes.
Future<void> openWaitGames(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const WaitGamesScreen(),
      ),
    );

class WaitGamesScreen extends StatefulWidget {
  /// Titles to play with, in place of the server's own pick.
  final Future<List<AggregatedItem>> Function()? titles;
  final ImageApi? images;

  const WaitGamesScreen({super.key, this.titles, this.images});

  @override
  State<WaitGamesScreen> createState() => _WaitGamesScreenState();
}

class _WaitGamesScreenState extends State<WaitGamesScreen> {
  final _random = math.Random();
  List<AggregatedItem> _titles = const [];
  ImageApi? _images;
  bool _loading = true;
  WaitGame? _game;

  /// Starts a game over when it changes.
  int _round = 0;
  ({int score, bool best})? _result;

  UserPreferences get _prefs => GetIt.instance<UserPreferences>();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    var found = const <AggregatedItem>[];
    try {
      if (widget.titles case final titles?) {
        _images = widget.images;
        found = await titles();
      } else {
        final catalog = AmberCatalog(GetIt.instance<MediaServerClient>());
        _images = catalog.imageApi;
        found = await catalog
            .ask(sortBy: 'Random', limit: 60)
            .timeout(const Duration(seconds: 12));
      }
    } catch (_) {
      // The popcorn needs no server.
    }
    if (!mounted) return;
    setState(() {
      _titles = found;
      _loading = false;
    });
  }

  List<AggregatedItem> get _forGuess => [
    for (final title in _titles)
      if (title.backdropImageTags.isNotEmpty) title,
  ];

  List<AggregatedItem> get _forPairs => [
    for (final title in _titles)
      if (title.primaryImageTag != null) title,
  ];

  bool _canPlay(WaitGame game) => switch (game) {
    WaitGame.guess => _forGuess.length >= 8,
    WaitGame.pairs => _forPairs.length >= 6,
    WaitGame.popcorn => true,
  };

  void _start(WaitGame game) {
    HapticFeedback.selectionClick();
    setState(() {
      _game = game;
      _result = null;
      _round++;
    });
  }

  void _finish(WaitGame game, int score) {
    final scores = BestScores.parse(_prefs.get(UserPreferences.waitGameScores));
    final best = scores.offer(game, score);
    if (best) {
      unawaited(_prefs.set(UserPreferences.waitGameScores, scores.save()));
    }
    HapticFeedback.mediumImpact();
    setState(() => _result = (score: score, best: best));
  }

  void _back() {
    if (_game == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _game = null;
      _result = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final game = _game;
    return PopScope(
      canPop: game == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: Scaffold(
        backgroundColor: AppColorScheme.background,
        body: Column(
          children: [
            AmberPageHeader(
              title: game == null ? l10n.waitGames : _name(l10n, game),
              onBack: _back,
            ),
            const _DownloadLine(),
            Expanded(
              child: SafeArea(
                top: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: _body(l10n, game),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(AppLocalizations l10n, WaitGame? game) {
    if (game == null) return _menu(l10n);
    if (_result case final result?) {
      return _Result(
        game: game,
        score: result.score,
        best: result.best,
        onAgain: () => _start(game),
        onOther: _back,
      );
    }
    final key = ValueKey(_round);
    void finish(int score) => _finish(game, score);
    return switch (game) {
      WaitGame.guess => _Guess(
        key: key,
        rounds: GuessRound.deal(
          _forGuess,
          _random,
          nameOf: (title) => title.name,
        ),
        images: _images!,
        onDone: finish,
      ),
      WaitGame.pairs => _Pairs(
        key: key,
        titles: ([..._forPairs]..shuffle(_random)).take(6).toList(),
        images: _images!,
        random: _random,
        onDone: finish,
      ),
      WaitGame.popcorn => _Popcorn(key: key, random: _random, onDone: finish),
    };
  }

  Widget _menu(AppLocalizations l10n) {
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final scores = BestScores.parse(_prefs.get(UserPreferences.waitGameScores));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: [
        for (final game in WaitGame.values)
          Opacity(
            opacity: _canPlay(game) ? 1 : 0.4,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: _canPlay(game) ? () => _start(game) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 14,
                  horizontal: 4,
                ),
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: 64,
                      child: CustomPaint(painter: _GamePicture(game)),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _name(l10n, game),
                            style: text.titleLarge?.copyWith(
                              color: on,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            switch (game) {
                              WaitGame.guess => l10n.waitGameGuessHint,
                              WaitGame.pairs => l10n.waitGamePairsHint,
                              WaitGame.popcorn => l10n.waitGamePopcornHint,
                            },
                            style: text.bodyMedium?.copyWith(
                              color: on.withValues(alpha: 0.66),
                            ),
                          ),
                          if (scores[game] case final best?)
                            Text(
                              l10n.waitGameBest(ltrRun('$best')),
                              style: text.bodySmall?.copyWith(
                                color: AppColorScheme.accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.play_arrow_rounded,
                      size: 30,
                      color: AppColorScheme.accent,
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }
}

String _name(AppLocalizations l10n, WaitGame game) => switch (game) {
  WaitGame.guess => l10n.waitGameGuess,
  WaitGame.pairs => l10n.waitGamePairs,
  WaitGame.popcorn => l10n.waitGamePopcorn,
};

/// How the download is doing, over the game that passes the time.
class _DownloadLine extends StatefulWidget {
  const _DownloadLine();

  @override
  State<_DownloadLine> createState() => _DownloadLineState();
}

class _DownloadLineState extends State<_DownloadLine> {
  /// Whether one was running since the games were opened.
  bool _sawOne = false;

  @override
  Widget build(BuildContext context) {
    if (!GetIt.instance.isRegistered<DownloadService>()) {
      return const SizedBox.shrink();
    }
    final service = GetIt.instance<DownloadService>();
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final text = Theme.of(context).textTheme;
        final on = AppColorScheme.onBackground;
        final running = [
          for (final download in service.activeDownloads.values)
            if (download.isInFlight) download,
        ];
        if (running.isEmpty && !_sawOne) return const SizedBox.shrink();
        final current =
            running.where((download) => !download.isQueued).firstOrNull ??
            running.firstOrNull;
        if (current != null) _sawOne = true;
        final item = current == null ? null : service.itemOf(current.itemId);
        final speed = current?.bytesPerSecond;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (current == null) ...[
                    Icon(
                      Icons.check_circle_rounded,
                      size: 20,
                      color: AppColorScheme.statusAvailable,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: BidiText(
                      current == null
                          ? l10n.waitGameDownloadDone
                          : item?.seriesName ?? item?.name ?? current.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(
                        color: on.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (speed != null) ...[
                    const SizedBox(width: 10),
                    Text(
                      ltrRun(l10n.downloadSpeed(formatBytes(speed))),
                      style: text.bodySmall?.copyWith(
                        color: on.withValues(alpha: 0.62),
                      ),
                    ),
                  ],
                  if (current != null) ...[
                    const SizedBox(width: 10),
                    Text(
                      downloadPercent(l10n, current),
                      style: text.bodyMedium?.copyWith(
                        color: AppColorScheme.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
              if (current != null) ...[
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: current.isQueued ? 0 : downloadFraction(current),
                    minHeight: 3,
                    color: AppColorScheme.accent,
                    backgroundColor: on.withValues(alpha: 0.16),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Result extends StatelessWidget {
  final WaitGame game;
  final int score;
  final bool best;
  final VoidCallback onAgain;
  final VoidCallback onOther;

  const _Result({
    required this.game,
    required this.score,
    required this.best,
    required this.onAgain,
    required this.onOther,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox.square(
            dimension: 110,
            child: CustomPaint(painter: _GamePicture(game)),
          ),
          const SizedBox(height: 18),
          Text(
            ltrRun('$score'),
            style: text.displayLarge?.copyWith(
              color: AppColorScheme.accent,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
          Text(
            game == WaitGame.pairs ? l10n.waitGameTurns : l10n.waitGamePoints,
            style: text.titleMedium?.copyWith(color: on.withValues(alpha: 0.7)),
          ),
          if (best)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                l10n.waitGameNewBest,
                style: text.titleMedium?.copyWith(
                  color: on,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          const SizedBox(height: 28),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColorScheme.accent,
              foregroundColor: AppColorScheme.onAccent,
              minimumSize: const Size(220, 52),
              shape: const StadiumBorder(),
            ),
            onPressed: onAgain,
            child: Text(l10n.waitGameAgain),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: onOther,
            child: Text(
              l10n.waitGameOther,
              style: TextStyle(color: on.withValues(alpha: 0.85)),
            ),
          ),
        ],
      ),
    );
  }
}

/// A picture that comes clear while its name is looked for.
class _Guess extends StatefulWidget {
  final List<GuessRound<AggregatedItem>> rounds;
  final ImageApi images;
  final ValueChanged<int> onDone;

  const _Guess({
    super.key,
    required this.rounds,
    required this.images,
    required this.onDone,
  });

  @override
  State<_Guess> createState() => _GuessState();
}

class _GuessState extends State<_Guess> with SingleTickerProviderStateMixin {
  late final _clear = AnimationController(
    vsync: this,
    duration: const Duration(seconds: GuessRound.seconds),
  )..forward();
  int _at = 0;
  int _score = 0;
  AggregatedItem? _picked;
  Timer? _next;

  GuessRound<AggregatedItem> get _round => widget.rounds[_at];

  @override
  void dispose() {
    _next?.cancel();
    _clear.dispose();
    super.dispose();
  }

  void _pick(AggregatedItem title) {
    if (_picked != null) return;
    final right = title == _round.answer;
    if (right) {
      _score += GuessRound.pointsAfter(_clear.value * GuessRound.seconds);
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.heavyImpact();
    }
    _clear.stop();
    setState(() => _picked = title);
    _next = Timer(const Duration(milliseconds: 1300), () {
      if (_at + 1 >= widget.rounds.length) {
        widget.onDone(_score);
        return;
      }
      setState(() {
        _at++;
        _picked = null;
      });
      _clear.forward(from: 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final url = amberBackdropUrl(_round.answer, widget.images);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                ltrRun('${_at + 1} / ${widget.rounds.length}'),
                style: text.titleSmall?.copyWith(
                  color: on.withValues(alpha: 0.7),
                ),
              ),
              Text(
                ltrRun('$_score'),
                style: text.titleLarge?.copyWith(
                  color: AppColorScheme.accent,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: AnimatedBuilder(
              animation: _clear,
              builder: (context, child) {
                final blur = _picked != null
                    ? 0.0
                    : 26 * math.pow(1 - _clear.value, 1.4).toDouble();
                return ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(
                    sigmaX: blur,
                    sigmaY: blur,
                    tileMode: TileMode.mirror,
                  ),
                  enabled: blur > 0.1,
                  child: child,
                );
              },
              child: url == null
                  ? ColoredBox(color: on.withValues(alpha: 0.1))
                  : OfflineAwareImage(
                      key: ValueKey(url),
                      imageUrl: url,
                      fit: BoxFit.cover,
                      placeholder: (_, _) =>
                          ColoredBox(color: on.withValues(alpha: 0.08)),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        for (final choice in _round.choices)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _Answer(
              name: choice.name,
              state: _picked == null
                  ? null
                  : choice == _round.answer
                  ? true
                  : choice == _picked
                  ? false
                  : null,
              onTap: () => _pick(choice),
            ),
          ),
      ],
    );
  }
}

class _Answer extends StatelessWidget {
  final String name;

  /// True for the right one and false for a wrong pick, once it's over.
  final bool? state;
  final VoidCallback onTap;

  const _Answer({required this.name, required this.state, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final color = switch (state) {
      true => AppColorScheme.statusAvailable,
      false => AppColorScheme.statusRequested,
      null => on.withValues(alpha: 0.1),
    };
    return Material(
      color: state == null ? color : color.withValues(alpha: 0.3),
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: BidiText(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: on,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                ),
                if (state != null)
                  Icon(
                    state! ? Icons.check_rounded : Icons.close_rounded,
                    color: color,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Six posters, twice each, face down.
class _Pairs extends StatefulWidget {
  final List<AggregatedItem> titles;
  final ImageApi images;
  final math.Random random;
  final ValueChanged<int> onDone;

  const _Pairs({
    super.key,
    required this.titles,
    required this.images,
    required this.random,
    required this.onDone,
  });

  @override
  State<_Pairs> createState() => _PairsState();
}

class _PairsState extends State<_Pairs> {
  late final _game = PairsGame<AggregatedItem>(widget.titles, widget.random);
  Timer? _wait;

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  void _turn(int index) {
    final matched = _game.turn(index);
    setState(() {});
    if (matched == null) {
      HapticFeedback.selectionClick();
    } else if (matched) {
      HapticFeedback.mediumImpact();
      if (_game.won) {
        _wait = Timer(
          const Duration(milliseconds: 900),
          () => widget.onDone(_game.turns),
        );
      }
    } else {
      _wait = Timer(const Duration(milliseconds: 850), () {
        setState(_game.turnBack);
      });
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 10.0;
      const columns = 3;
      final rows = (_game.cards.length / columns).ceil();
      // As large as all of them fit without scrolling.
      final width = math.min(
        (box.maxWidth - 32 - gap * (columns - 1)) / columns,
        (box.maxHeight - 24 - gap * (rows - 1)) / rows * 2 / 3,
      );
      return Center(
        child: SizedBox(
          width: width * columns + gap * (columns - 1),
          child: Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (var i = 0; i < _game.cards.length; i++)
                SizedBox(
                  width: width - 0.01,
                  height: width * 1.5,
                  child: _PairCard(
                    key: ValueKey(i),
                    up: _game.isUp(i),
                    found: _game.found.contains(i),
                    title: _game.cards[i],
                    images: widget.images,
                    onTap: () => _turn(i),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _PairCard extends StatelessWidget {
  final bool up;
  final bool found;
  final AggregatedItem title;
  final ImageApi images;
  final VoidCallback onTap;

  const _PairCard({
    super.key,
    required this.up,
    required this.found,
    required this.title,
    required this.images,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: up ? title.name : AppLocalizations.of(context).waitGameHidden,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: up ? 1 : 0),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeInOut,
        builder: (context, turn, _) {
          final front = turn > 0.5;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateY((front ? turn - 1 : turn) * math.pi),
            child: front
                ? AnimatedOpacity(
                    opacity: found ? 0.55 : 1,
                    duration: const Duration(milliseconds: 250),
                    child: AmberPicture(
                      imageUrl: amberPosterUrl(title, images),
                      title: title.name,
                    ),
                  )
                : const CustomPaint(
                    painter: _CardBack(),
                    child: SizedBox.expand(),
                  ),
          );
        },
      ),
    ),
  );
}

class _CardBack extends CustomPainter {
  const _CardBack();

  @override
  void paint(Canvas canvas, Size size) {
    final card = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(14),
    );
    final gold = AppColorScheme.accent;
    canvas.drawRRect(
      card,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          size.bottomRight(Offset.zero),
          [gold, Color.lerp(gold, AppColors.black, 0.45)!],
        ),
    );
    _popcornAt(
      canvas,
      size.center(Offset.zero),
      size.width * 0.2,
      color: AppColors.black.withValues(alpha: 0.32),
      flat: true,
    );
  }

  @override
  bool shouldRepaint(_CardBack old) => false;
}

/// Popcorn falls, and a finger moves the bucket under it.
class _Popcorn extends StatefulWidget {
  final math.Random random;
  final ValueChanged<int> onDone;

  const _Popcorn({super.key, required this.random, required this.onDone});

  @override
  State<_Popcorn> createState() => _PopcornState();
}

class _PopcornState extends State<_Popcorn>
    with SingleTickerProviderStateMixin {
  late final _game = PopcornGame(widget.random);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  final _frame = ValueNotifier<int>(0);
  bool _told = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  void _tick(Duration now) {
    // A frame after the app was away would drop everything at once.
    final seconds = math.min(0.05, (now - _last).inMicroseconds / 1e6);
    _last = now;
    final lives = _game.livesLeft;
    final taken = _game.tick(seconds);
    if (_game.livesLeft < lives) {
      HapticFeedback.heavyImpact();
    } else if (taken.isNotEmpty) {
      HapticFeedback.selectionClick();
    }
    _frame.value++;
    if (_game.over && !_told) {
      _told = true;
      _ticker.stop();
      scheduleMicrotask(() {
        if (mounted) widget.onDone(_game.caught);
      });
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanDown: (d) => _game.moveTo(d.localPosition.dx / box.maxWidth),
      onPanUpdate: (d) => _game.moveTo(d.localPosition.dx / box.maxWidth),
      child: CustomPaint(
        painter: _PopcornField(
          _game,
          _frame,
          Theme.of(context).textTheme.displaySmall,
        ),
        child: const SizedBox.expand(),
      ),
    ),
  );
}

class _PopcornField extends CustomPainter {
  final PopcornGame game;
  final TextStyle? style;

  _PopcornField(this.game, Listenable frame, this.style) : super(repaint: frame);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final gold = AppColorScheme.accent;
    final score = TextPainter(
      text: TextSpan(
        text: '${game.caught}',
        style: style?.copyWith(color: gold, fontWeight: FontWeight.w800),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    score.paint(canvas, Offset((size.width - score.width) / 2, 8));
    for (var i = 0; i < PopcornGame.lives; i++) {
      canvas.drawCircle(
        Offset(size.width / 2 + (i - 1) * 16, score.height + 20),
        4.5,
        Paint()
          ..color = i < game.livesLeft
              ? gold
              : AppColorScheme.onBackground.withValues(alpha: 0.2),
      );
    }
    final radius = math.min(size.width, 460) * 0.042;
    for (final kernel in game.kernels) {
      _popcornAt(
        canvas,
        Offset(kernel.x * size.width, kernel.y * size.height),
        radius,
        color: kernel.burnt ? const Color(0xFF4A352A) : const Color(0xFFFFF3D6),
        turn: kernel.y * kernel.spin,
      );
    }
    _bucketAt(
      canvas,
      Rect.fromLTWH(
        (game.bucket - PopcornGame.bucketWidth / 2) * size.width,
        PopcornGame.rim * size.height,
        PopcornGame.bucketWidth * size.width,
        size.height * (1 - PopcornGame.rim) - 6,
      ),
    );
  }

  @override
  bool shouldRepaint(_PopcornField old) => old.game != game;
}

/// A popped kernel: a few rounds in one, with a darker heart.
void _popcornAt(
  Canvas canvas,
  Offset center,
  double radius, {
  required Color color,
  double turn = 0,
  bool flat = false,
}) {
  final shade = Paint()
    ..color = flat ? color : Color.lerp(color, const Color(0xFF8A5A1E), 0.35)!;
  final light = Paint()..color = color;
  final puffs = Path();
  for (var i = 0; i < 4; i++) {
    final angle = turn + i * math.pi / 2 + 0.4;
    puffs.addOval(
      Rect.fromCircle(
        center: center + Offset.fromDirection(angle, radius * 0.62),
        radius: radius * (i.isEven ? 0.66 : 0.56),
      ),
    );
  }
  if (!flat) canvas.drawPath(puffs.shift(Offset(0, radius * 0.16)), shade);
  canvas.drawPath(puffs, light);
  if (flat) return;
  canvas.drawCircle(
    center + Offset.fromDirection(turn + 1.2, radius * 0.2),
    radius * 0.2,
    shade,
  );
}

/// The striped bucket, wider at its rim.
void _bucketAt(Canvas canvas, Rect rect) {
  final inset = rect.width * 0.13;
  final body = Path()
    ..moveTo(rect.left, rect.top)
    ..lineTo(rect.right, rect.top)
    ..lineTo(rect.right - inset, rect.bottom)
    ..lineTo(rect.left + inset, rect.bottom)
    ..close();
  canvas.save();
  canvas.clipPath(body);
  canvas.drawRect(rect, Paint()..color = const Color(0xFFFFF3D6));
  final stripe = Paint()..color = const Color(0xFFC9952F);
  const stripes = 7;
  for (var i = 0; i < stripes; i += 2) {
    double top(int n) => rect.left + rect.width * n / stripes;
    double foot(int n) =>
        rect.left + inset + (rect.width - inset * 2) * n / stripes;
    canvas.drawPath(
      Path()
        ..moveTo(top(i), rect.top)
        ..lineTo(top(i + 1), rect.top)
        ..lineTo(foot(i + 1), rect.bottom)
        ..lineTo(foot(i), rect.bottom)
        ..close(),
      stripe,
    );
  }
  canvas.restore();
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(
        rect.left - 3,
        rect.top - 4,
        rect.width + 6,
        math.max(6, rect.height * 0.1),
      ),
      const Radius.circular(4),
    ),
    Paint()..color = const Color(0xFFE0B25C),
  );
}

/// The small drawing that stands for a game.
class _GamePicture extends CustomPainter {
  final WaitGame game;

  const _GamePicture(this.game);

  @override
  void paint(Canvas canvas, Size size) {
    final gold = AppColorScheme.accent;
    final on = AppColorScheme.onBackground;
    final w = size.width;
    switch (game) {
      case WaitGame.guess:
        final frame = RRect.fromRectAndRadius(
          Rect.fromLTWH(0, w * 0.18, w, w * 0.64),
          Radius.circular(w * 0.12),
        );
        canvas.drawRRect(frame, Paint()..color = on.withValues(alpha: 0.14));
        canvas.save();
        canvas.clipRRect(frame);
        final soft = Paint()
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.09);
        canvas.drawCircle(
          Offset(w * 0.3, w * 0.62),
          w * 0.24,
          soft..color = gold,
        );
        canvas.drawCircle(
          Offset(w * 0.74, w * 0.42),
          w * 0.2,
          soft..color = const Color(0xFF78521C),
        );
        canvas.restore();
        final mark = TextPainter(
          text: TextSpan(
            text: '?',
            style: TextStyle(
              color: on,
              fontSize: w * 0.46,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        mark.paint(canvas, Offset((w - mark.width) / 2, (w - mark.height) / 2));
      case WaitGame.pairs:
        void card(double x, double angle, Color color) {
          canvas.save();
          canvas.translate(x, w * 0.52);
          canvas.rotate(angle);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: w * 0.46,
                height: w * 0.69,
              ),
              Radius.circular(w * 0.09),
            ),
            Paint()..color = color,
          );
          canvas.restore();
        }
        card(w * 0.34, -0.16, const Color(0xFF78521C));
        card(w * 0.64, 0.14, gold);
        _popcornAt(
          canvas,
          Offset(w * 0.64, w * 0.52),
          w * 0.1,
          color: AppColors.black.withValues(alpha: 0.35),
          flat: true,
        );
      case WaitGame.popcorn:
        for (final (x, y) in const [(0.3, 0.3), (0.5, 0.2), (0.7, 0.31)]) {
          _popcornAt(
            canvas,
            Offset(w * x, w * y),
            w * 0.13,
            color: const Color(0xFFFFF3D6),
            turn: x * 5,
          );
        }
        _bucketAt(
          canvas,
          Rect.fromLTWH(w * 0.17, w * 0.42, w * 0.66, w * 0.54),
        );
    }
  }

  @override
  bool shouldRepaint(_GamePicture old) => old.game != game;
}
