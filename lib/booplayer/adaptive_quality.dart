/// BooPlayer adaptive-quality policy (Silo parity, client-only).
///
/// Silo lowers quality automatically when playback keeps buffering and has
/// separate Wi-Fi/cellular quality settings. Moonfin has a single streaming
/// cap. This pure policy decides the next bitrate cap; the player layer
/// applies it by restarting the Emby stream at the same position.
enum BooNetwork { wifi, cellular, ethernet, unknown }

class BooAdaptiveQuality {
  const BooAdaptiveQuality({
    required this.wifiCapBps,
    required this.cellularCapBps,
    this.ladderBps = const [
      120000000, 80000000, 40000000, 20000000, 12000000, 8000000, 4000000,
      2000000, 1000000,
    ],
    this.bufferEventsToStepDown = 2,
  });

  final int wifiCapBps;
  final int cellularCapBps;
  final List<int> ladderBps;
  final int bufferEventsToStepDown;

  int capFor(BooNetwork network) =>
      network == BooNetwork.cellular ? cellularCapBps : wifiCapBps;

  /// Next cap after [bufferEvents] stalls at [currentCapBps], never above
  /// the network cap and never below the lowest ladder rung.
  int afterBuffering({
    required BooNetwork network,
    required int currentCapBps,
    required int bufferEvents,
  }) {
    final ceiling = capFor(network);
    var cap = currentCapBps > ceiling ? ceiling : currentCapBps;
    if (bufferEvents < bufferEventsToStepDown) return cap;
    for (final rung in ladderBps) {
      if (rung < cap) return rung;
    }
    return ladderBps.last;
  }
}
