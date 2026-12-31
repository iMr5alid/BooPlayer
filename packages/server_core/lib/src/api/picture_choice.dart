/// A picture the viewer picked over the one the server has.
///
/// The addresses of pictures are made in one place for each server, so asking
/// here covers every screen that draws one.
abstract final class PictureChoice {
  /// Answers with the address of the picture picked for [itemId], or null to
  /// use the server's. [kind] is `Primary`, `Backdrop` or `Logo`, and
  /// [maxWidth] is how wide it will be drawn. Set by the app at the start.
  static String? Function(String itemId, String kind, int? maxWidth)? lookup;

  static bool _paused = false;

  static String? of(String itemId, String kind, int? maxWidth) =>
      _paused ? null : lookup?.call(itemId, kind, maxWidth);

  /// Runs [body], which can't wait for anything, with the server's own
  /// pictures.
  static T withoutPicks<T>(T Function() body) {
    final before = _paused;
    _paused = true;
    try {
      return body();
    } finally {
      _paused = before;
    }
  }
}
