import 'package:server_core/server_core.dart' show AppScope;

/// The time left as a clock, ":05" or "1:05".
///
/// This app's own look is read right to left as well, where a clock that
/// starts with a colon comes out backwards, so it's whole there and kept in
/// one piece.
String countdownClock(int seconds) {
  final minutes = seconds ~/ 60;
  final rest = (seconds % 60).toString().padLeft(2, '0');
  if (AppScope.current.ownInterface) return '\u2066$minutes:$rest\u2069';
  return seconds >= 60 ? '$minutes:$rest' : ':$rest';
}
