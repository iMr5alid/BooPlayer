import 'package:flutter/services.dart';

/// Layali by Marwan bin Khaled, offered as a subtitle font.
///
/// It's put into builds rather than kept in the repository (see
/// assets/brand_fonts/README.md), so a build may not have it.
abstract final class BrandFont {
  static const family = 'Layali';
  static const asset = 'assets/brand_fonts/Layali.ttf';

  static bool _bundled = false;

  /// Whether this build has the font. Known once [load] is done.
  static bool get bundled => _bundled;

  static Future<void> load([AssetBundle? bundle]) async {
    if (_bundled) return;
    try {
      final data = await (bundle ?? rootBundle).load(asset);
      await (FontLoader(family)..addFont(Future.value(data))).load();
      _bundled = true;
    } catch (_) {
      // A build without it.
    }
  }
}
