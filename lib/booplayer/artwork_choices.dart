import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The pictures this viewer picked for titles, in place of the server's. Only
/// this device shows them, so nobody else on the server sees a change, and an
/// account that can't edit the library can still have its own posters.
class ArtworkChoices extends ChangeNotifier {
  ArtworkChoices._();

  static final instance = ArtworkChoices._();

  static const _storageKey = 'boo_artwork_v1';

  /// Address by `itemId/kind`.
  Map<String, String> _picked = {};

  static String _key(String itemId, String kind) => '$itemId/$kind';

  /// Reads what was picked and hands it to whatever draws pictures. Runs
  /// before the first screen, so nothing swaps in front of the viewer.
  Future<void> load() async {
    PictureChoice.lookup = _lookup;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = jsonDecode(prefs.getString(_storageKey) ?? '{}') as Map;
      _picked = {
        for (final MapEntry(:key, :value) in raw.entries)
          if (_usable('$value')) '$key': '$value',
      };
    } catch (error) {
      debugPrint('[Artwork] Could not be read: $error');
    }
  }

  String? of(String itemId, ImageType type) =>
      _picked[_key(itemId, type.toServerString())];

  String? _lookup(String itemId, String kind, int? maxWidth) {
    if (_picked.isEmpty) return null;
    final url = _picked[_key(itemId, kind)];
    return url == null ? null : sized(url, maxWidth);
  }

  /// Picks [url] for [itemId], or goes back to the server's with null.
  Future<void> pick(String itemId, ImageType type, String? url) async {
    final key = _key(itemId, type.toServerString());
    if (url == null) {
      if (_picked.remove(key) == null) return;
    } else {
      if (!_usable(url) || _picked[key] == url) return;
      _picked[key] = url;
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(_picked));
  }

  static bool _usable(String url) {
    final uri = Uri.tryParse(url);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  /// [url] at a size near [maxWidth], from the sites that keep several. The
  /// originals run to many megabytes, and a card is a few hundred points wide.
  static String sized(String url, int? maxWidth) {
    if (maxWidth == null) return url;
    final tmdb = _tmdb.firstMatch(url);
    if (tmdb == null) return url;
    // The widths TMDB keeps for every kind of picture.
    const widths = [300, 500, 780, 1280];
    final width = widths.where((width) => width >= maxWidth).firstOrNull;
    return width == null
        ? url
        : url.replaceRange(tmdb.start, tmdb.end, '/t/p/w$width/');
  }

  static final _tmdb = RegExp(r'/t/p/(original|w\d+)/');

  @visibleForTesting
  void reset() => _picked = {};
}

/// One picture a source offers for a title.
class ArtworkOffer {
  final String url;
  final String thumbnail;
  final String source;

  /// Two letters, or null for a picture with no words on it.
  final String? language;
  final double aspectRatio;

  const ArtworkOffer({
    required this.url,
    required this.thumbnail,
    required this.source,
    required this.language,
    required this.aspectRatio,
  });

  /// Reads the server's answer, keeping only what can be drawn, with
  /// [language] first and pictures without words after it.
  static List<ArtworkOffer> parse(
    Map<String, dynamic> response,
    ImageType type, {
    required String language,
  }) {
    final usual = switch (type) {
      ImageType.primary => 2 / 3,
      ImageType.logo => 2.6,
      _ => 16 / 9,
    };
    final offers = <ArtworkOffer>[];
    final seen = <String>{};
    for (final image in response['Images'] as List? ?? const []) {
      if (image is! Map) continue;
      final url = _secure(image['Url']);
      if (!ArtworkChoices._usable(url) || !seen.add(url)) continue;
      // Nothing here draws one of these.
      if (Uri.parse(url).path.toLowerCase().endsWith('.svg')) continue;
      final width = (image['Width'] as num?)?.toDouble() ?? 0;
      final height = (image['Height'] as num?)?.toDouble() ?? 0;
      final spoken = image['Language']?.toString().trim().toLowerCase() ?? '';
      final small = _secure(image['ThumbnailUrl']);
      offers.add(
        ArtworkOffer(
          url: url,
          thumbnail: ArtworkChoices._usable(small)
              ? small
              : ArtworkChoices.sized(url, type == ImageType.primary ? 300 : 500),
          source: image['ProviderName']?.toString() ?? '',
          language: spoken.isEmpty || spoken == '00' || spoken == 'xx'
              ? null
              : spoken.split(RegExp('[-_]')).first,
          aspectRatio: width > 0 && height > 0 ? width / height : usual,
        ),
      );
    }
    int rank(ArtworkOffer offer) => switch (offer.language) {
      final spoken? when spoken == language => 0,
      'en' => 1,
      null => 2,
      _ => 3,
    };
    // Sorting isn't stable, and the server's order is its own ranking.
    final order = [for (var i = 0; i < offers.length; i++) i]
      ..sort((a, b) {
        final by = rank(offers[a]).compareTo(rank(offers[b]));
        return by != 0 ? by : a.compareTo(b);
      });
    return [for (final i in order) offers[i]];
  }

  /// Some sources still hand out plain addresses for pictures they serve
  /// either way.
  static String _secure(Object? url) =>
      (url?.toString() ?? '').replaceFirst(RegExp('^http://'), 'https://');
}
