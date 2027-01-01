import 'dart:math' as math;

/// The small games to pass a download with.
enum WaitGame { guess, pairs, popcorn }

/// One question of the guessing game: the title to find among [choices].
class GuessRound<T> {
  final T answer;
  final List<T> choices;

  const GuessRound(this.answer, this.choices);

  /// How long a picture takes to come clear.
  static const seconds = 10;

  /// The sooner it's known, the more it's worth.
  static int pointsAfter(double elapsed) =>
      math.max(1, seconds - elapsed.floor());

  /// Up to [count] questions out of [titles], none asked twice. Wrong answers
  /// with the right one's name are left out, since both would be right.
  static List<GuessRound<T>> deal<T>(
    List<T> titles,
    math.Random random, {
    required String Function(T title) nameOf,
    int count = 10,
  }) {
    final byName = <String, T>{
      for (final title in titles) nameOf(title).trim().toLowerCase(): title,
    };
    final pool = byName.values.toList()..shuffle(random);
    if (pool.length < 4) return const [];
    return [
      for (final answer in pool.take(count))
        GuessRound(
          answer,
          [
            answer,
            ...([...pool]
                  ..remove(answer)
                  ..shuffle(random))
                .take(3),
          ]..shuffle(random),
        ),
    ];
  }
}

/// Cards face down, two of each, turned over two at a time.
class PairsGame<T> {
  PairsGame(List<T> faces, math.Random random)
    : cards = [...faces, ...faces]..shuffle(random);

  final List<T> cards;
  final Set<int> found = {};
  final List<int> open = [];
  int turns = 0;

  bool get won => found.length == cards.length;
  bool isUp(int index) => found.contains(index) || open.contains(index);

  /// Whether the two that are open don't match, and wait to be turned back.
  bool get missed => open.length == 2;

  /// Turns one over. Returns whether it finished a pair, or null when nothing
  /// was decided.
  bool? turn(int index) {
    if (missed || isUp(index)) return null;
    open.add(index);
    if (open.length < 2) return null;
    turns++;
    if (cards[open.first] != cards[open.last]) return false;
    found.addAll(open);
    open.clear();
    return true;
  }

  void turnBack() => open.clear();
}

/// One thing that falls in the popcorn game, placed from 0 to 1 across and
/// down.
class FallingKernel {
  FallingKernel(this.x, this.speed, this.spin, {required this.burnt});

  final double x;
  final double speed;
  final double spin;

  /// A burnt one costs a life when it's caught. A good one costs nothing when
  /// it's missed.
  final bool burnt;
  double y = -0.06;
}

/// Popcorn to catch in a bucket, without the burnt ones.
class PopcornGame {
  PopcornGame(this._random);

  final math.Random _random;

  static const lives = 3;

  /// The bucket's width and how high its rim stands.
  static const bucketWidth = 0.24;
  static const rim = 0.86;

  final List<FallingKernel> kernels = [];
  double bucket = 0.5;
  int caught = 0;
  int lost = 0;
  double _time = 0;
  double _next = 0.4;

  bool get over => lost >= lives;
  int get livesLeft => lives - lost;

  void moveTo(double x) =>
      bucket = x.clamp(bucketWidth / 2, 1 - bucketWidth / 2);

  /// Moves everything on by [seconds]. Returns what was caught.
  List<FallingKernel> tick(double seconds) {
    if (over) return const [];
    _time += seconds;
    _next -= seconds;
    if (_next <= 0) {
      // Faster and thicker as it goes, up to a point that can still be played.
      final pace = math.min(1.0, _time / 75);
      _next = 0.75 - 0.42 * pace + _random.nextDouble() * 0.2;
      kernels.add(
        FallingKernel(
          0.06 + _random.nextDouble() * 0.88,
          0.34 + 0.34 * pace + _random.nextDouble() * 0.12,
          (_random.nextDouble() - 0.5) * 6,
          burnt: _random.nextDouble() < 0.14 + 0.16 * pace,
        ),
      );
    }
    final taken = <FallingKernel>[];
    for (final kernel in kernels) {
      final before = kernel.y;
      kernel.y += kernel.speed * seconds;
      if (before < rim &&
          kernel.y >= rim &&
          (kernel.x - bucket).abs() <= bucketWidth / 2) {
        taken.add(kernel);
        kernel.burnt ? lost++ : caught++;
      }
      if (over) break;
    }
    kernels.removeWhere((kernel) => taken.contains(kernel) || kernel.y > 1.1);
    return taken;
  }
}

/// The best result of each game, kept as "guess:72,popcorn:31". Fewer turns
/// are better in pairs, and more points everywhere else.
class BestScores {
  BestScores._(this._best);

  factory BestScores.parse(String saved) => BestScores._({
    for (final part in saved.split(','))
      if (part.split(':') case [final name, final score])
        if (WaitGame.values.asNameMap()[name] case final game?)
          if (int.tryParse(score) case final points?) game: points,
  });

  final Map<WaitGame, int> _best;

  int? operator [](WaitGame game) => _best[game];

  /// Whether [score] is a new best, which is then kept.
  bool offer(WaitGame game, int score) {
    final best = _best[game];
    final better =
        best == null || (game == WaitGame.pairs ? score < best : score > best);
    if (better) _best[game] = score;
    return better;
  }

  String save() =>
      [for (final e in _best.entries) '${e.key.name}:${e.value}'].join(',');
}
