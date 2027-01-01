final _arabic = RegExp('[\u0600-\u06FF]');
final _percent = RegExp(r'\d{1,3}\s?[%٪]');

/// The half of [text] that's in the app's language, where a server says the
/// same thing twice: "Subtitle synced | تمت المزامنة". Anything else stays as
/// it is.
String inOneLanguage(String text, {required bool arabic}) {
  final parts = text.split(RegExp(r'\s*\|\s*'));
  if (parts.length != 2) return text.trim();
  final first = _arabic.hasMatch(parts[0]);
  if (first == _arabic.hasMatch(parts[1])) return text.trim();
  final kept = first == arabic ? parts[0].trim() : parts[1].trim();
  final other = first == arabic ? parts[1] : parts[0];
  // How far along it is may only be written once.
  final done = _percent.firstMatch(other)?.group(0);
  return done == null || _percent.hasMatch(kept) ? kept : '$kept $done';
}

/// Whether a message is about something still going on.
bool saysInProgress(String text) =>
    _percent.hasMatch(text) ||
    text.contains('...') ||
    text.contains('…') ||
    text.startsWith('جار');
