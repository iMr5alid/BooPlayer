import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi, MediaServerClient;

import '../../../booplayer/boo_icons.dart';
import '../../../booplayer/feelings.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../data/utils/quality_marks.dart';
import '../../../l10n/app_localizations.dart';
import '../../../util/focus/dpad_keys.dart';
import '../../../util/focus/key_event_utils.dart';
import '../../../util/tv_ui_scale.dart';
import '../../navigation/route_lifecycle_observer.dart';
import '../../widgets/amber/amber_cards.dart';
import '../../widgets/amber/amber_surface.dart';
import '../../widgets/amber/tv_hero.dart';
import '../../widgets/amber/tv_rows.dart';
import '../../widgets/focus/context_action.dart';
import '../../widgets/overlay_sheet.dart';
import '../../widgets/shuffle_options_dialog.dart';

/// What Surprise Me asks the server, which a test answers by itself.
typedef SurpriseSource = ({
  Future<List<String>> Function(String type) genres,
  Future<List<AggregatedItem>> Function() sample,
  Future<ShufflePicks> Function(ShuffleAnswers answers, List<String>? genres)
  picks,
  Future<AggregatedItem> Function(AggregatedItem item) whole,
});

SurpriseSource _server() => (
  genres: (type) => fetchShuffleGenres(type: type),
  sample: () => fetchShuffleGenreSample(type: null),
  picks: (answers, genres) => fetchShufflePicks(answers, genres: genres),
  whole: (item) async => AggregatedItem(
    id: item.id,
    serverId: item.serverId,
    rawData: await GetIt.instance<MediaServerClient>().itemsApi.getItem(
      item.id,
    ),
  ),
);

enum _Ask { type, time, started, feeling }

typedef _Answer = ({
  String value,
  String label,
  String? note,
  IconData icon,
  AggregatedItem? face,
});

/// Surprise Me for a remote. A few questions in large cards, one page each,
/// and then posters run past and stop on the title to watch.
class AmberTvSurprise extends StatefulWidget {
  final ImageApi imageApi;
  final SurpriseSource? source;

  const AmberTvSurprise({super.key, required this.imageApi, this.source});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, _, _) => AmberTvSurprise(
        imageApi: GetIt.instance<MediaServerClient>().imageApi,
      ),
      transitionsBuilder: (_, shown, _, child) =>
          FadeTransition(opacity: shown, child: child),
    ),
  );

  @override
  State<AmberTvSurprise> createState() => _AmberTvSurpriseState();
}

class _AmberTvSurpriseState extends State<AmberTvSurprise> {
  /// A title has to be rated this much to come before the others.
  static const _good = 6.5;

  /// How many posters run past before the one that stays.
  static const _passing = 9;
  static const _buttons = 4;

  late final SurpriseSource _source = widget.source ?? _server();
  final _node = FocusNode(debugLabel: 'AmberTvSurprise');
  final Map<_Ask, String> _answers = {};
  final Map<String, List<String>> _genres = {};
  List<AggregatedItem> _sample = const [];

  _Ask? _ask = _Ask.type;
  int _at = 0;

  /// Bumped with every question and pick, so an old answer can't land.
  int _request = 0;
  bool _failed = false;
  ShufflePicks? _picks;
  int _pick = 0;
  int _turn = 0;
  bool _running = false;
  List<String> _marks = const [];

  AggregatedItem? get _item => _picks?.matches.elementAtOrNull(_pick);

  @override
  void initState() {
    super.initState();
    InlineBackInterceptor.push(_onBack, wouldHandle: _wouldTakeBack);
    unawaited(
      _source.sample().then((items) {
        if (!mounted) return;
        setState(
          () => _sample = [
            for (final item in items)
              if (item.backdropImageTags.isNotEmpty) item,
          ],
        );
      }, onError: (Object _) {}),
    );
  }

  @override
  void dispose() {
    InlineBackInterceptor.remove(_onBack);
    _node.dispose();
    super.dispose();
  }

  // --- The questions ------------------------------------------------------

  String get _type => _answers[_Ask.type] ?? 'either';

  List<_Ask> get _asks => [
    _Ask.type,
    if (_type == 'movie') _Ask.time,
    if (_type == 'show') _Ask.started,
    _Ask.feeling,
  ];

  String _question(AppLocalizations l10n, _Ask ask) => switch (ask) {
    _Ask.type => l10n.surpriseWhat,
    _Ask.time => l10n.surpriseTime,
    _Ask.started => l10n.surpriseStarted,
    _Ask.feeling => l10n.surpriseFeel,
  };

  /// A title for each card's picture, and none twice while there are others.
  List<_Answer> _choices(AppLocalizations l10n, _Ask ask) {
    final used = <String>{};
    AggregatedItem? face([bool Function(AggregatedItem item)? fits]) {
      for (final item in _sample) {
        if ((fits == null || fits(item)) && used.add(item.id)) return item;
      }
      return null;
    }

    _Answer one(
      String value,
      String label,
      IconData icon, [
      String? note,
      bool Function(AggregatedItem item)? fits,
    ]) =>
        (value: value, label: label, note: note, icon: icon, face: face(fits));

    bool film(AggregatedItem item) => item.type == 'Movie';
    bool show(AggregatedItem item) => item.type == 'Series';
    switch (ask) {
      case _Ask.type:
        return [
          one('movie', l10n.shufflePickMovie, Icons.movie_rounded, null, film),
          one('show', l10n.shufflePickShow, Icons.live_tv_rounded, null, show),
          one('either', l10n.shufflePickEither, Icons.shuffle_rounded),
        ];
      case _Ask.time:
        return [
          one(
            'short',
            l10n.shufflePickTimeShort,
            Icons.bolt_rounded,
            l10n.shufflePickTimeShortHint,
            film,
          ),
          one(
            'normal',
            l10n.shufflePickTimeNormal,
            Icons.schedule_rounded,
            l10n.shufflePickTimeNormalHint,
            film,
          ),
          one(
            'long',
            l10n.shufflePickTimeLong,
            Icons.bedtime_rounded,
            l10n.shufflePickTimeLongHint,
            film,
          ),
          one(
            'any',
            l10n.shufflePickDoesntMatter,
            Icons.all_inclusive_rounded,
            l10n.shufflePickAnyLength,
            film,
          ),
        ];
      case _Ask.started:
        return [
          one(
            'new',
            l10n.shufflePickStartNew,
            Icons.auto_awesome_rounded,
            null,
            show,
          ),
          one(
            'started',
            l10n.shufflePickKeepWatching,
            Icons.play_circle_rounded,
            null,
            show,
          ),
          one(
            'either',
            l10n.shufflePickEither,
            Icons.shuffle_rounded,
            null,
            show,
          ),
        ];
      case _Ask.feeling:
        final genres = _genres[_type];
        if (genres == null) return const [];
        return [
          for (final feeling in Feeling.values)
            if (feeling.among(genres) case final own when own.isNotEmpty)
              one(
                feeling.name,
                feeling.label(l10n),
                feeling.icon,
                null,
                (item) => item.genres.any(own.contains),
              ),
          one('any', l10n.feelAny, Icons.shuffle_rounded),
        ];
    }
  }

  /// How many cards stand beside each other, for rows that come out even.
  static int _across(int count) =>
      const {1, 2, 3, 5, 6, 9}.contains(count) ? 3 : 4;

  void _goTo(_Ask ask) {
    _request++;
    final choices = ask == _Ask.feeling && _genres[_type] == null
        ? const <_Answer>[]
        : _choices(AppLocalizations.of(context), ask);
    setState(() {
      _ask = ask;
      _failed = false;
      _picks = null;
      _running = false;
      _at = math.max(
        0,
        choices.indexWhere((one) => one.value == _answers[ask]),
      );
    });
    if (ask == _Ask.feeling) unawaited(_readGenres());
  }

  Future<void> _readGenres() async {
    final type = _type;
    if (_genres[type] != null) return;
    final request = _request;
    try {
      final genres = await _source.genres(type);
      if (!mounted) return;
      setState(() => _genres[type] = genres);
    } catch (error) {
      debugPrint('[Surprise] The genres did not load: $error');
      // Any feeling will do then.
      if (!mounted || request != _request) return;
      setState(() => _genres[type] = const []);
    }
  }

  void _take(_Ask ask, _Answer answer) {
    if (ask == _Ask.type && _answers[ask] != answer.value) _answers.clear();
    _answers[ask] = answer.value;
    final asks = _asks;
    final next = asks.indexOf(ask) + 1;
    next < asks.length ? _goTo(asks[next]) : unawaited(_choose());
  }

  // --- The pick -----------------------------------------------------------

  Future<void> _choose() async {
    final request = ++_request;
    setState(() {
      _ask = null;
      _failed = false;
      _picks = null;
      _pick = 0;
      _at = 0;
      _marks = const [];
    });
    final feeling = Feeling.values
        .where((one) => one.name == _answers[_Ask.feeling])
        .firstOrNull;
    try {
      final found = await _source.picks({
        ShuffleStep.type: _type,
        ShuffleStep.time: ?_answers[_Ask.time],
        ShuffleStep.progress: ?_answers[_Ask.started],
        // Something they've seen is no surprise.
        if (_type != 'show') ShuffleStep.seen: 'new',
      }, feeling?.among(_genres[_type] ?? const []));
      if (!mounted || request != _request) return;
      // The better ones first, each half in its chance order.
      bool good(AggregatedItem item) =>
          (item.communityRating ?? 0) >= _good &&
          item.backdropImageTags.isNotEmpty;
      _picks = ShufflePicks(
        [
          ...found.matches.where(good),
          ...found.matches.where((item) => !good(item)),
        ],
        found.total,
        found.relaxed,
        found.startedSeries,
      );
      _land();
    } catch (error) {
      debugPrint('[Surprise] Nothing was picked: $error');
      if (!mounted || request != _request) return;
      setState(() => _failed = true);
    }
  }

  /// Sets the posters running toward the title that was picked.
  void _land() {
    final item = _item;
    setState(() {
      _at = 0;
      _turn++;
      _marks = const [];
      _running = (_picks?.matches.length ?? 0) > 2;
    });
    if (item == null) return;
    final turn = _turn;
    unawaited(
      _source.whole(item).then((whole) {
        if (!mounted || turn != _turn) return;
        setState(() => _marks = amberQualityOfItem(whole));
      }, onError: (Object _) {}),
    );
  }

  void _another() {
    final picks = _picks;
    if (picks == null || picks.matches.length < 2) return;
    if (_pick + 1 >= picks.matches.length) return unawaited(_choose());
    _pick++;
    _land();
  }

  void _startOver() {
    _answers.clear();
    _goTo(_Ask.type);
  }

  /// The posters that run past, the one that stays last.
  List<AggregatedItem> get _reel {
    final matches = _picks?.matches ?? const [];
    if (matches.isEmpty) return const [];
    final others = [
      for (final (index, item) in matches.indexed)
        if (index != _pick) item,
    ];
    return [
      for (var i = 0; i < _passing; i++) others[(_pick + i) % others.length],
      matches[_pick],
    ];
  }

  // --- Keys ---------------------------------------------------------------

  bool _wouldTakeBack() =>
      mounted &&
      _ask != _Ask.type &&
      (RouteListener.routeOf(context)?.isCurrent ?? true);

  bool _onBack() {
    if (!_wouldTakeBack()) return false;
    final ask = _ask, asks = _asks;
    _goTo(ask == null ? asks.last : asks[asks.indexOf(ask) - 1]);
    return true;
  }

  void _press() {
    final ask = _ask;
    if (ask != null) {
      final choices = _choices(AppLocalizations.of(context), ask);
      if (_at < choices.length) _take(ask, choices[_at]);
      return;
    }
    if (_running) return setState(() => _running = false);
    final item = _item;
    if (item == null) {
      if (_failed) return unawaited(_choose());
      if (_picks != null) _startOver();
      return;
    }
    switch (_at) {
      case 0:
        unawaited(playOnDetails(context, item));
      case 1:
        openAmberItem(context, item);
      case 2:
        _another();
      default:
        _startOver();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final pressed = handleOneShotSelect(event, _press);
    if (pressed != KeyEventResult.ignored) return pressed;
    if (!event.isActionable) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final ask = _ask;
    final count = ask == null
        ? _item == null
              ? 1
              : _buttons
        : _choices(AppLocalizations.of(context), ask).length;
    final across = ask == null ? count : _across(count);
    var to = _at;
    if (key.isLeftKey || key.isRightKey) {
      final on = key.isRightKey != rtl;
      to += on ? 1 : -1;
      // A row ends where it ends.
      if (to < 0 || to ~/ across != _at ~/ across) to = _at;
    } else if (key.isUpKey) {
      to -= across;
    } else if (key.isDownKey) {
      to += across;
      if (to >= count && _at ~/ across < (count - 1) ~/ across) to = count - 1;
    } else {
      return KeyEventResult.ignored;
    }
    if (to >= 0 && to < count && to != _at) setState(() => _at = to);
    return KeyEventResult.handled;
  }

  // --- Drawing ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ask = _ask;
    final item = _item;
    final Widget page;
    if (ask != null) {
      page = KeyedSubtree(key: ValueKey(ask), child: _asking(l10n, ask));
    } else if (item != null && _running) {
      page = _Reel(
        key: ValueKey('reel $_turn'),
        items: _reel,
        imageApi: widget.imageApi,
        onDone: () {
          if (mounted && _running) setState(() => _running = false);
        },
      );
    } else if (item != null) {
      page = KeyedSubtree(
        key: ValueKey('pick $_turn'),
        child: _picked(l10n, item),
      );
    } else {
      page = KeyedSubtree(
        key: ValueKey('none $_failed ${_picks == null}'),
        child: _nothing(l10n),
      );
    }
    return Material(
      color: AppColorScheme.background,
      child: Focus(
        focusNode: _node,
        autofocus: true,
        // The cards come and go, and the remote with them if one had it.
        descendantsAreFocusable: false,
        onKeyEvent: _onKey,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          layoutBuilder: (now, before) =>
              Stack(fit: StackFit.expand, children: [...before, ?now]),
          child: page,
        ),
      ),
    );
  }

  TextStyle? get _large => Theme.of(context).textTheme.displaySmall?.copyWith(
    color: AppColorScheme.onBackground,
    fontSize: 40,
    height: 1.35,
    fontWeight: FontWeight.w800,
  );

  Widget _asking(AppLocalizations l10n, _Ask ask) {
    final choices = _choices(l10n, ask);
    final asks = _asks;
    final said = [
      for (final before in asks.take(asks.indexOf(ask)))
        for (final one in _choices(l10n, before))
          if (one.value == _answers[before]) one.label,
    ].join(' · ');
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final at = choices.elementAtOrNull(_at);
    final api = widget.imageApi;
    return Stack(
      fit: StackFit.expand,
      children: [
        AmberAmbient(
          imageUrl: at?.face == null ? null : amberBackdropUrl(at!.face!, api),
        ),
        ColoredBox(color: AppColorScheme.background.withValues(alpha: 0.5)),
        Padding(
          padding: EdgeInsets.fromLTRB(tvSide, tvPx(70), tvSide, tvPx(50)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                spacing: tvPx(10),
                children: [
                  for (final (index, _) in asks.indexed)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      width: tvPx(index == asks.indexOf(ask) ? 54 : 22),
                      height: tvPx(8),
                      decoration: BoxDecoration(
                        color: index <= asks.indexOf(ask)
                            ? AppColorScheme.accent
                            : on.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(tvPx(4)),
                      ),
                    ),
                  SizedBox(width: tvPx(6)),
                  Text(
                    said.isEmpty ? l10n.shufflePickSurprise : said,
                    style: text.titleSmall?.copyWith(
                      color: on.withValues(alpha: 0.7),
                      height: 1.2,
                    ),
                  ),
                ],
              ),
              SizedBox(height: tvPx(16)),
              Text(_question(l10n, ask), style: _large),
              SizedBox(height: tvPx(30)),
              Expanded(
                child: choices.isEmpty
                    ? Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppColorScheme.accent,
                        ),
                      )
                    : _cards(choices),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// As large as they all fit, in the middle of what's left of the page.
  Widget _cards(List<_Answer> choices) => LayoutBuilder(
    builder: (context, room) {
      final gap = tvPx(28);
      final across = _across(choices.length);
      final down = (choices.length / across).ceil();
      final width = math.min(
        (room.maxWidth - gap * (across - 1)) / across,
        // Clear of the edge with the ring around it.
        ((room.maxHeight - tvPx(20)) - gap * (down - 1)) / down * 16 / 9,
      );
      final rows = [
        for (var i = 0; i < choices.length; i += across)
          choices.indexed.skip(i).take(across).toList(),
      ];
      return Align(
        alignment: down > 1
            ? AlignmentDirectional.topStart
            : const AlignmentDirectional(-1, -0.35),
        child: Padding(
          padding: EdgeInsets.only(top: tvPx(10)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: gap,
            children: [
              for (final row in rows)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: gap,
                  children: [
                    for (final (index, one) in row)
                      SizedBox(
                        width: width,
                        child: AmberCardFocus(
                          lit: index == _at,
                          child: AmberTileCard(
                            name: one.label,
                            note: one.note,
                            face: one.face,
                            icon: one.icon,
                            imageApi: widget.imageApi,
                            onTap: () => _take(_ask!, one),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _nothing(AppLocalizations l10n) {
    if (!_failed && _picks == null) {
      return Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: AppColorScheme.accent,
        ),
      );
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: tvPx(34),
        children: [
          Text(
            _failed ? l10n.shufflePickLoadFailed : l10n.shufflePickNothing,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(color: AppColorScheme.onBackground),
          ),
          TvHeroButton(
            label: _failed ? l10n.retry : l10n.shufflePickStartOver,
            icon: (ink) => Icon(Icons.refresh_rounded, size: 20, color: ink),
            lit: true,
            onTap: _press,
          ),
        ],
      ),
    );
  }

  Widget _picked(AppLocalizations l10n, AggregatedItem item) {
    final text = Theme.of(context).textTheme;
    final buttons = [
      (
        amberProgress(item) == null ? l10n.play : l10n.continueWatchingAction,
        (Color ink) => BooIcon(BooIcons.play, size: 19, color: ink),
      ),
      (
        l10n.details,
        (Color ink) => BooIcon(BooIcons.info, size: 20, color: ink),
      ),
      (
        l10n.surpriseAnother,
        (Color ink) => BooIcon(BooIcons.shuffle, size: 20, color: ink),
      ),
      (
        l10n.shufflePickStartOver,
        (Color ink) => Icon(Icons.restart_alt_rounded, size: 21, color: ink),
      ),
    ];
    return Stack(
      fit: StackFit.expand,
      children: [
        TvHeroArt(item: item, imageApi: widget.imageApi),
        Align(
          alignment: AlignmentDirectional.bottomStart,
          child: Padding(
            padding: EdgeInsets.fromLTRB(tvSide, tvPx(80), tvSide, tvPx(90)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _picks!.relaxed.any((step) => step != ShuffleStep.seen)
                      ? l10n.shufflePickClosest
                      : l10n.shufflePickPicked,
                  style: text.titleMedium?.copyWith(
                    color: AppColorScheme.accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: tvPx(20)),
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: tvPx(960)),
                    child: TvHeroWords(
                      item: item,
                      imageApi: widget.imageApi,
                      marks: _marks,
                      aboutLines: 3,
                    ),
                  ),
                ),
                SizedBox(height: tvPx(36)),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: tvPx(18),
                  children: [
                    for (final (index, (label, icon)) in buttons.indexed)
                      TvHeroButton(
                        label: label,
                        icon: icon,
                        lit: index == _at,
                        onTap: () {
                          setState(() => _at = index);
                          _press();
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Posters running past a place in the middle, slower and slower, until the
/// last of them stands there.
class _Reel extends StatefulWidget {
  final List<AggregatedItem> items;
  final ImageApi imageApi;
  final VoidCallback onDone;

  const _Reel({
    super.key,
    required this.items,
    required this.imageApi,
    required this.onDone,
  });

  @override
  State<_Reel> createState() => _ReelState();
}

class _ReelState extends State<_Reel> with SingleTickerProviderStateMixin {
  /// A moment for the pictures to come in, the run, and a rest on the last.
  static const _before = 300, _run = 2100, _after = 420;
  static const _whole = _before + _run + _after;
  static const _slowing = Cubic(0.16, 0.72, 0.16, 1);

  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _whole),
  );
  late final Animation<double> _way = CurvedAnimation(
    parent: _time,
    curve: const Interval(
      _before / _whole,
      (_before + _run) / _whole,
      curve: _slowing,
    ),
  );

  @override
  void initState() {
    super.initState();
    _time.addStatusListener((status) {
      if (!status.isCompleted) return;
      SchedulerBinding.instance.addPostFrameCallback((_) => widget.onDone());
    });
    unawaited(_time.forward().orCancel.catchError((Object _) {}));
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final width = tvPx(400);
    final posters = [
      for (final item in widget.items)
        RepaintBoundary(
          child: AmberPicture(
            imageUrl: amberPosterUrl(item, widget.imageApi, width: 500),
            title: item.name,
          ),
        ),
    ];
    return ColoredBox(
      color: AppColorScheme.background,
      child: AnimatedBuilder(
        animation: _way,
        builder: (context, _) {
          final at = _way.value * (posters.length - 1);
          return Stack(
            alignment: Alignment.center,
            children: [
              for (final (index, poster) in posters.indexed)
                if ((index - at).abs() < 3.2)
                  Transform.translate(
                    offset: Offset(
                      (index - at) * (width + tvPx(36)) * (rtl ? -1 : 1),
                      0,
                    ),
                    child: Transform.scale(
                      scale: 1.08 - 0.24 * math.min(1, (index - at).abs()),
                      child: Opacity(
                        opacity: 1 - 0.55 * math.min(1, (index - at).abs()),
                        child: SizedBox(width: width, child: poster),
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
