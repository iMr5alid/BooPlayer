import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'artwork_choices.dart';
import 'tmdb.dart';

/// Arabic posters and logos for films and shows, for as long as their names
/// are shown in Arabic.
///
/// TMDB is asked for them where the build has a key for it. Otherwise, and for
/// a logo it doesn't have, the server is: it already knows every
/// picture its sources have for a title, so it's asked for the ones on the
/// screen, a few at a time, and the first Arabic one stands in for its own. What it answered is kept on this device, a
/// title without one included, so each is asked about once. Nothing is changed
/// on the server, and a title without an Arabic picture keeps the one it has.
class ArabicArt {
  ArabicArt._();

  static final instance = ArabicArt._();

  // The first one also kept titles whose sources didn't answer that day.
  static const _storageKey = 'boo_arabic_art_v2';

  /// How many titles are asked about at once.
  static const _together = 3;

  /// How long to wait before asking again about a title without one.
  static const _retryAfter = Duration(days: 14);

  /// The same for a title whose sources had no picture at all. The server says
  /// that as well when it couldn't reach them, so it isn't taken at its word.
  static const _retryNothing = Duration(hours: 1);

  /// How long a server that doesn't answer is left alone.
  static const _rest = Duration(minutes: 5);
  static const _most = 4000;

  /// More drawn titles than this were scrolled past long ago.
  static const _mostWaiting = 120;

  /// Where a server is asked what its sources have. Set by the app at the
  /// start.
  AdminItemsApi Function(String serverId)? serverOf;

  /// Told when something drawn has to be drawn again.
  VoidCallback? onFound;

  bool _on = false;
  bool get on => _on;

  /// The switch for Arabic names turns this on as well.
  set on(bool value) {
    if (value == _on) return;
    _on = value;
    _waiting.clear();
    onFound?.call();
  }

  /// By `serverId/itemId` for a poster, with the kind after it for a logo. An
  /// entry without an address says when it was looked for.
  Map<String, ({String? url, int at})> _found = {};

  static String _key(String server, String itemId, ImageType type) =>
      type == ImageType.primary
      ? '$server/$itemId'
      : '$server/$itemId/${type.toServerString()}';

  /// When a title's sources had no picture of any kind, by the same key. Not
  /// kept, so the next start asks again.
  final Map<String, int> _nothing = {};

  /// Which server a film or show is on, by its id. A picture is asked for by
  /// its id alone, which says nothing about what it's the picture of.
  final Map<String, String> _servers = {};

  /// What TMDB knows it by.
  final Map<String, String> _titles = {};

  /// Drawn before it was known to be a film or a show.
  final Map<String, Set<ImageType>> _drawn = {};
  final List<(String, String, ImageType)> _waiting = [];
  final Set<String> _asking = {};
  DateTime? _restUntil;
  int _failures = 0;
  Timer? _telling;
  Timer? _saving;
  bool _writing = false;

  @visibleForTesting
  bool get busy =>
      _asking.isNotEmpty ||
      _waiting.isNotEmpty ||
      _telling != null ||
      _saving != null ||
      _writing;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null) return;
      _found = {
        for (final MapEntry(:key, :value) in (jsonDecode(raw) as Map).entries)
          '$key': (
            url: (value as List)[0] as String?,
            at: (value[1] as num).toInt(),
          ),
      };
    } catch (error) {
      debugPrint('[Arabic art] The kept ones could not be read: $error');
    }
  }

  /// Says that [itemId] is a film or a show on [serverId], which [title] names
  /// for TMDB.
  void saw(String itemId, String serverId, [String? title]) {
    if (!_on || itemId.isEmpty || serverId.isEmpty) return;
    if (_servers[itemId] == serverId &&
        (title == null || _titles[itemId] == title)) {
      return;
    }
    _servers[itemId] = serverId;
    if (title != null) _titles[itemId] = title;
    if (title != null && Tmdb.instance.ready) {
      if (_drawn.remove(itemId) != null) _tell();
      return;
    }
    for (final type in _drawn.remove(itemId) ?? const <ImageType>{}) {
      if (_found[_key(serverId, itemId, type)]?.url != null) {
        _tell();
      } else {
        _want(serverId, itemId, type);
      }
    }
  }

  /// The Arabic poster or logo of [itemId], or null for the server's own. Asks
  /// for it when that hasn't been done, so only what's drawn is looked for.
  String? of(String itemId, ImageType type) {
    assert(type == ImageType.primary || type == ImageType.logo);
    if (!_on) return null;
    final server = _servers[itemId];
    if (server == null) {
      if (_drawn.length < 1000) (_drawn[itemId] ??= {}).add(type);
      return null;
    }
    final title = _titles[itemId];
    if (title != null && Tmdb.instance.ready) {
      final told = Tmdb.instance.titleOf(title, 'ar');
      if (told == null && Tmdb.instance.isComing(title, 'ar')) return null;
      final logo = type == ImageType.logo;
      final path = (logo ? told?.logo : told?.poster) ?? '';
      if (path.isNotEmpty) return Tmdb.picture(path);
      // Other sources have logos it doesn't. Posters they hardly do.
      if (told != null && !logo) return null;
    }
    final known = _found[_key(server, itemId, type)];
    if (known?.url case final url?) return url;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (known == null || now - known.at > _retryAfter.inMilliseconds) {
      _want(server, itemId, type);
    }
    return null;
  }

  void _want(String server, String itemId, ImageType type) {
    final key = _key(server, itemId, type);
    if (serverOf == null || _asking.contains(key)) return;
    final nothing = _nothing[key];
    if (nothing != null &&
        DateTime.now().millisecondsSinceEpoch - nothing <
            _retryNothing.inMilliseconds) {
      return;
    }
    final rest = _restUntil;
    if (rest != null && DateTime.now().isBefore(rest)) return;
    final title = (server, itemId, type);
    if (_waiting.contains(title)) return;
    _waiting.add(title);
    if (_waiting.length > _mostWaiting) _waiting.removeAt(0);
    // Not while the page is still being built.
    scheduleMicrotask(_next);
  }

  void _next() {
    while (_asking.length < _together && _waiting.isNotEmpty) {
      // The last one drawn is the likeliest to still be on the screen.
      final (server, itemId, type) = _waiting.removeLast();
      unawaited(_askAbout(server, itemId, type));
    }
  }

  /// The Arabic one among [offers], if there is one.
  static String? pick(List<ArtworkOffer> offers, ImageType type) => offers
      .where(
        (offer) =>
            offer.language == 'ar' &&
            // A poster that lies on its side isn't one.
            (type == ImageType.logo || offer.aspectRatio < 1),
      )
      .firstOrNull
      ?.url;

  /// How many pictures are kept, and how many titles are known to have none.
  ({int found, int without}) get kept {
    final found = _found.values.where((entry) => entry.url != null).length;
    return (found: found, without: _found.length - found);
  }

  /// Forgets which titles had no Arabic picture, so they're asked about again.
  void askAgain() {
    _nothing.clear();
    _restUntil = null;
    _failures = 0;
    _found.removeWhere((_, entry) => entry.url == null);
    _saveSoon();
    onFound?.call();
  }

  Future<void> _askAbout(String server, String itemId, ImageType type) async {
    final serverOf = this.serverOf;
    final key = _key(server, itemId, type);
    if (serverOf == null || !_asking.add(key)) return;
    try {
      final offers = ArtworkOffer.parse(
        await serverOf(
          server,
        ).getRemoteImages(itemId, imageType: type, includeAllLanguages: true),
        type,
        language: 'ar',
      );
      final url = pick(offers, type);
      _failures = 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (offers.isEmpty) {
        _nothing[key] = now;
      } else {
        _nothing.remove(key);
        _found[key] = (url: url, at: now);
        _saveSoon();
      }
      if (url != null) _tell();
    } catch (error) {
      debugPrint('[Arabic art] Could not be looked for: $error');
      if (++_failures >= _together) {
        _failures = 0;
        _waiting.clear();
        _restUntil = DateTime.now().add(_rest);
      }
    }
    _asking.remove(key);
    _next();
  }

  /// Pictures arrive one after the other, and the page is drawn again for
  /// several of them together.
  void _tell() {
    _telling ??= Timer(const Duration(milliseconds: 400), () {
      _telling = null;
      onFound?.call();
    });
  }

  void _saveSoon() {
    _saving ??= Timer(const Duration(seconds: 2), () {
      _saving = null;
      _writing = true;
      unawaited(_save().whenComplete(() => _writing = false));
    });
  }

  Future<void> _save() async {
    if (_found.length > _most) {
      final oldest = _found.entries.toList()
        ..sort((a, b) => a.value.at.compareTo(b.value.at));
      for (final entry in oldest.take(_found.length - _most)) {
        _found.remove(entry.key);
      }
    }
    final kept = jsonEncode({
      for (final MapEntry(:key, :value) in _found.entries)
        key: [value.url, value.at],
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, kept);
  }

  @visibleForTesting
  void reset() {
    _telling?.cancel();
    _telling = null;
    _saving?.cancel();
    _saving = null;
    _on = false;
    serverOf = null;
    onFound = null;
    _restUntil = null;
    _failures = 0;
    _found = {};
    _nothing.clear();
    _servers.clear();
    _titles.clear();
    _drawn.clear();
    _waiting.clear();
    _asking.clear();
  }
}
