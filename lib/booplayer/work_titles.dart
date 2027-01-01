import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'arabic_art.dart';
import 'tmdb.dart';

/// Whether films and shows go by their Arabic names or their own.
///
/// A server files a title under one name, in whatever language its owner set.
/// With the switch on, a title that isn't in Arabic there is shown by its
/// Arabic name, and with it off one that was filed in Arabic gets its own name
/// back. The missing names come from Wikidata, by the title's IMDb id and in
/// batches, and are kept on this device. Where the build has a key for TMDB its
/// Arabic names come first, and episodes get theirs as well. Nothing is changed
/// on the server, and libraries keep the names they have.
class WorkTitles extends ChangeNotifier {
  WorkTitles._();

  static final instance = WorkTitles._();

  static const _switchKey = 'boo_arabic_titles_v1';
  static const _storageKey = 'boo_title_names_v1';
  static const _address = 'https://query.wikidata.org/sparql';

  /// How many ids go in one question, to keep the address short.
  static const _batch = 60;

  /// How long to wait before asking again about a title without a name.
  static const _retryAfter = Duration(days: 14);
  static const _most = 6000;

  static final _arabic = RegExp('[\u0621-\u064A]');
  static final _latin = RegExp('[A-Za-z]');
  static final _imdbId = RegExp(r'^tt\d+$');

  /// Set once this app's own interface is on. Everything passes through
  /// untouched without it.
  bool active = false;

  @visibleForTesting
  Dio dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 20),
      headers: {
        'Accept': 'application/sparql-results+json',
        // Wikidata turns away a client that doesn't say what it is.
        if (!kIsWeb) 'User-Agent': 'MediaPlayer/1.0 (title names)',
      },
    ),
  );

  /// Reads shows by their ids from the server they're on. An episode carries
  /// its show's name and id and nothing to look the name up by.
  Future<List<Map<String, dynamic>>> Function(
    String serverId,
    List<String> ids,
  )?
  readShows;

  bool _wanted = false;

  /// Arabic names wherever there is one.
  bool get arabic => _wanted;

  /// By IMDb id. An entry without a name says when it was looked for.
  Map<String, ({String? ar, String? en, int at})> _names = {};

  /// What an episode needs of its show, by the show's id.
  final Map<String, Map<String, dynamic>> _shows = {};

  final Set<String> _wantedNames = {};
  final Set<(String, String)> _wantedShows = {};
  final Set<String> _askedShows = {};
  Timer? _timer;
  bool _asking = false;

  /// Whether a question is on its way, or about to be.
  @visibleForTesting
  bool get busy => _asking || _timer != null;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _wanted = prefs.getBool(_switchKey) ?? false;
      final raw = prefs.getString(_storageKey);
      if (raw == null) return;
      _names = {
        for (final MapEntry(:key, :value) in (jsonDecode(raw) as Map).entries)
          '$key': (
            ar: (value as List)[0] as String?,
            en: value[1] as String?,
            at: (value[2] as num).toInt(),
          ),
      };
    } catch (error) {
      debugPrint('[Titles] The kept names could not be read: $error');
    }
  }

  Future<void> setArabic(bool on) async {
    if (on == _wanted) return;
    _wanted = on;
    ArabicArt.instance.on = on && active;
    _wantedNames.clear();
    _wantedShows.clear();
    _askedShows.clear();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_switchKey, on);
  }

  /// The name to show for [raw], a film or a show as the server sent it. Null
  /// to leave the one it has.
  String? nameOf(Map<String, dynamic> raw, [String serverId = '']) {
    if (!active) return null;
    final type = raw['Type'];
    if (type == 'Episode') return _episodeName(raw, serverId);
    if (type != 'Movie' && type != 'Series') return null;
    final key = _wanted ? Tmdb.keyOf(raw) : null;
    if (_wanted) ArabicArt.instance.saw('${raw['Id']}', serverId, key);
    final name = raw['Name'];
    if (name is! String || name.isEmpty) return null;
    if (type == 'Series') {
      final id = raw['Id'];
      if (id != null && raw['ProviderIds'] is Map) _shows['$id'] ??= raw;
    }
    if (key != null && _isOff(name)) {
      final told = Tmdb.instance.titleOf(key, 'ar');
      if (told != null && told.name.isNotEmpty) return told.name;
      if (Tmdb.instance.isComing(key, 'ar')) return null;
    }
    final original = raw['OriginalTitle'];
    final ids = raw['ProviderIds'];
    final imdb = ids is Map ? ids['Imdb'] ?? ids['imdb'] ?? ids['IMDB'] : null;
    return _choose(
      name,
      original is String && original.isNotEmpty ? original : null,
      imdb is String && _imdbId.hasMatch(imdb) ? imdb : null,
    );
  }

  /// The name to show for the show of [raw], an episode or a season.
  String? showNameOf(Map<String, dynamic> raw, String serverId) {
    if (!active) return null;
    final name = raw['SeriesName'];
    final id = raw['SeriesId'];
    if (name is! String || id == null) return null;
    final off = _isOff(name);
    if (_wanted) {
      // What its pictures are looked up by is on the show itself.
      final show = off || Tmdb.instance.ready ? showOf(raw, serverId) : null;
      if (show != null || !Tmdb.instance.ready) {
        ArabicArt.instance.saw(
          '$id',
          serverId,
          show == null ? null : Tmdb.keyOf(show),
        );
      }
    }
    if (!off) return null;
    final show = showOf(raw, serverId);
    return show == null ? null : nameOf(show, serverId);
  }

  /// The show of [raw], an episode or a season, as its server has it. Null for
  /// one that has to be read first, which is on its way then.
  Map<String, dynamic>? showOf(Map<String, dynamic> raw, String serverId) {
    final id = raw['SeriesId'];
    if (!active || id == null) return null;
    final show = _shows['$id'];
    if (show == null && serverId.isNotEmpty && _askedShows.add('$id')) {
      _wantedShows.add((serverId, '$id'));
      _askSoon();
    }
    return show;
  }

  /// What to call someone of the cast of [raw] in place of [name], or null to
  /// leave it.
  String? personIn(Map<String, dynamic> raw, String serverId, String name) {
    if (!_wanted || !Tmdb.instance.ready || !_isOff(name)) return null;
    final title = switch (raw['Type']) {
      'Movie' || 'Series' => raw,
      _ => showOf(raw, serverId),
    };
    return title == null ? null : Tmdb.instance.personIn(title, name);
  }

  String? _episodeName(Map<String, dynamic> raw, String serverId) {
    final name = raw['Name'];
    if (!_wanted || !Tmdb.instance.ready) return null;
    if (name is! String || !_isOff(name)) return null;
    final show = showOf(raw, serverId);
    if (show == null) return null;
    final told = Tmdb.instance.episodeOf(raw, show, 'ar')?.name ?? '';
    return told.isEmpty ? null : told;
  }

  /// Whether [name] is in the other language than the one wanted.
  bool _isOff(String name) => _arabic.hasMatch(name) != _wanted;

  String? _choose(String name, String? original, String? imdb) {
    if (!_isOff(name)) return null;
    // An Arabic film keeps its Arabic name either way.
    if (original != null && _arabic.hasMatch(original)) {
      return _wanted ? original : null;
    }
    if (!_wanted && original != null && _latin.hasMatch(original)) {
      return original;
    }
    if (imdb == null) return null;
    final known = _names[imdb];
    final found = _wanted ? known?.ar : known?.en;
    if (found != null) return found;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (known == null || now - known.at > _retryAfter.inMilliseconds) {
      if (_wantedNames.add(imdb)) _askSoon();
    }
    return null;
  }

  /// Waits for the rest of the page, so its titles go in one question.
  void _askSoon() {
    _timer ??= Timer(const Duration(milliseconds: 350), () {
      _timer = null;
      unawaited(_ask());
    });
  }

  Future<void> _ask() async {
    if (_asking) return;
    _asking = true;
    var learned = false;
    try {
      learned = await _askShows();
      while (_wantedNames.isNotEmpty) {
        final ids = _wantedNames.take(_batch).toList();
        final found = await _lookUp(ids);
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final id in ids) {
          _names[id] = (ar: found[id]?.ar, en: found[id]?.en, at: now);
        }
        _wantedNames.removeAll(ids);
        learned = true;
      }
      if (learned) await _save();
    } catch (error) {
      // Asked again the next time one of them is shown.
      debugPrint('[Titles] Names could not be read: $error');
      _wantedNames.clear();
    }
    _asking = false;
    if (learned) notifyListeners();
    // Asked for while the last answer was being kept.
    if (_wantedShows.isNotEmpty || _wantedNames.isNotEmpty) _askSoon();
  }

  Future<bool> _askShows() async {
    final read = readShows;
    if (_wantedShows.isEmpty || read == null) return false;
    final byServer = <String, List<String>>{};
    for (final (server, id) in _wantedShows) {
      byServer.putIfAbsent(server, () => []).add(id);
    }
    _wantedShows.clear();
    var found = false;
    for (final MapEntry(key: server, value: ids) in byServer.entries) {
      for (var start = 0; start < ids.length; start += 100) {
        final part = ids.skip(start).take(100).toList();
        try {
          for (final show in await read(server, part)) {
            _shows['${show['Id']}'] = show;
            // Puts the show's own name on the list when it's needed.
            nameOf(show);
            found = true;
          }
        } catch (error) {
          debugPrint('[Titles] Shows could not be read: $error');
        }
      }
    }
    return found;
  }

  Future<Map<String, ({String? ar, String? en})>> _lookUp(
    List<String> ids,
  ) async {
    final response = await dio.get<dynamic>(
      _address,
      queryParameters: {
        'format': 'json',
        'query':
            'SELECT ?i ?a ?e WHERE { VALUES ?i { '
            '${ids.map((id) => '"$id"').join(' ')} } ?w wdt:P345 ?i . '
            'OPTIONAL { ?w rdfs:label ?a FILTER(LANG(?a) = "ar") } '
            'OPTIONAL { ?w rdfs:label ?e FILTER(LANG(?e) = "en") } }',
      },
    );
    final data = response.data is String
        ? jsonDecode(response.data as String)
        : response.data;
    final rows = (data as Map)['results']['bindings'] as List;
    String? text(Object? row, String key) =>
        (((row as Map)[key] as Map?)?['value'] as String?)?.trim();
    final found = <String, ({String? ar, String? en})>{};
    for (final row in rows) {
      final id = text(row, 'i');
      if (id == null) continue;
      final ar = _tidy(text(row, 'a'), _arabic);
      final en = _tidy(text(row, 'e'), _latin);
      found.update(
        id,
        (so) => (ar: so.ar ?? ar, en: so.en ?? en),
        ifAbsent: () => (ar: ar, en: en),
      );
    }
    return found;
  }

  /// Drops what a label adds to tell it from others, such as "(film)", and a
  /// label that's written in other letters than it says.
  static String? _tidy(String? label, RegExp letters) {
    if (label == null || !letters.hasMatch(label)) return null;
    final short = label.replaceFirst(RegExp(r'\s*\([^()]*\)$'), '').trim();
    return short.isEmpty ? label : short;
  }

  Future<void> _save() async {
    if (_names.length > _most) {
      final oldest = _names.entries.toList()
        ..sort((a, b) => a.value.at.compareTo(b.value.at));
      for (final entry in oldest.take(_names.length - _most)) {
        _names.remove(entry.key);
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode({
        for (final MapEntry(:key, :value) in _names.entries)
          key: [value.ar, value.en, value.at],
      }),
    );
  }

  @visibleForTesting
  void reset() {
    _timer?.cancel();
    _timer = null;
    _wanted = false;
    active = false;
    readShows = null;
    _asking = false;
    _names = {};
    _shows.clear();
    _wantedNames.clear();
    _wantedShows.clear();
    _askedShows.clear();
  }
}
