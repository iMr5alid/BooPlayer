/// The limits worth offering, highest first, in Mbps. Close enough together
/// that one step down is hard to see.
const qualityLadderMbps = [
  160, 120, 100, 80, 60, 50, 40, 30, 25, 20, 16, 12, 10, 8, 6, 4, 3, 2, //
];

/// The next limit under [bps] that helps without costing much of the picture:
/// about a fifth to a third less. Null when there's nothing below.
int? gentleStepDown(int? bps) {
  // Every server says how large its files are, so this is a rare unknown.
  if (bps == null || bps <= 0) return 20;
  final most = bps * 0.8 / 1000000;
  for (final rung in qualityLadderMbps) {
    if (rung <= most) return rung;
  }
  return null;
}

/// Notices a stream that keeps the viewer waiting, and works out what to offer.
///
/// Playback starts at the file's own quality and stays there. Nothing is
/// lowered on its own: after half a minute of waiting the viewer is asked, and
/// the step is a small one.
class StallOffer {
  /// How much waiting it takes, and the stretch it's counted over, so short
  /// stops one after another count like a long one.
  static const patience = Duration(seconds: 30);
  static const window = Duration(minutes: 3);

  /// How long the picture has to run before the offer goes away by itself.
  static const recovered = Duration(seconds: 15);

  /// How long it stays quiet once the viewer has said no.
  static const quiet = Duration(minutes: 5);

  final _waits = <int>[];
  int _second = 0;
  int _smooth = 0;
  int _quietUntil = 0;
  int? _offerMbps;

  /// The limit on offer, in Mbps, while there's one to show.
  int? get offerMbps => _offerMbps;

  /// Counts one second of watching. Returns whether [offerMbps] changed.
  bool tick({required bool waiting, required int? rateBps}) {
    _second++;
    final before = _offerMbps;
    if (waiting) {
      _smooth = 0;
      _waits.add(_second);
    } else {
      _smooth++;
      if (_smooth >= recovered.inSeconds) _offerMbps = null;
    }
    _waits.removeWhere((second) => second <= _second - window.inSeconds);
    if (waiting &&
        _offerMbps == null &&
        _second >= _quietUntil &&
        _waits.length >= patience.inSeconds) {
      _offerMbps = gentleStepDown(rateBps);
    }
    return before != _offerMbps;
  }

  /// The viewer would rather wait.
  void decline() {
    _clear();
    _quietUntil = _second + quiet.inSeconds;
  }

  /// The limit was taken, or something else is playing.
  void reset() {
    _clear();
    _quietUntil = 0;
  }

  void _clear() {
    _offerMbps = null;
    _waits.clear();
    _smooth = 0;
  }
}
