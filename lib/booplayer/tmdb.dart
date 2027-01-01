import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// One title in one language. Empty where TMDB has nothing in it.
class TmdbTitle {
  final String name;
  final String about;

  /// Paths of pictures with that language on them.
  final String poster;
  final String logo;

  /// When it was asked about.
  final int at;

  const TmdbTitle({
    this.name = '',
    this.about = '',
    this.poster = '',
    this.logo = '',
    required this.at,
  });

  bool get isEmpty =>
      name.isEmpty && about.isEmpty && poster.isEmpty && logo.isEmpty;
}

/// An episode as TMDB tells of it.
typedef TmdbEpisode = ({String name, String about});

/// What films and shows are about, in the language of the app, and their
/// Arabic names, posters and logos for who asked for them, all from TMDB. The
/// server isn't asked and nothing is changed on it, so it's the same on any
/// server, and what TMDB has nothing for stays as its server has it.
///
/// Each title takes one question, asked once it's drawn and kept on this
/// device for a month.
class Tmdb extends ChangeNotifier {
  Tmdb._();

  static final instance = Tmdb._();

  static const _host = 'https://api.themoviedb.org/3';
  static const _pictures = 'https://image.tmdb.org/t/p/original';

  /// The build is given it. Without one titles stay as the server has them.
  @visibleForTesting
  String key = const String.fromEnvironment('TMDB_KEY').trim();

  /// Set once this app's own interface is on.
  bool active = false;

  bool get ready => active && key.isNotEmpty;

  /// The two letters of the language the app is in. Set by the app.
  String Function() languageOf = () => 'en';

  static const _keep = Duration(days: 30);
  static const _most = 1500;
  static const _together = 5;

  /// How long TMDB is left alone when it doesn't answer.
  static const _rest = Duration(minutes: 5);

  /// How long an empty place is held for an answer. After it what the server
  /// has will do.
  static const patience = Duration(milliseconds: 1500);

  static final _arabic = RegExp('[\u0621-\u064A]');
  static final _latin = RegExp('[A-Za-z]');
  static final _number = RegExp(r'^\d+$');
  static final _imdbId = RegExp(r'^tt\d+$');

  @visibleForTesting
  Dio dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 12),
    ),
  );

  /// By language, then by [keyOf].
  final Map<String, Map<String, TmdbTitle>> _kept = {};

  /// By language and season, such as `ar/tv/1399/2`. Not kept on the device.
  final Map<String, Map<int, TmdbEpisode>> _seasons = {};

  /// The Arabic names of a title's people, by their own in small letters. Not
  /// kept on the device either.
  final Map<String, Map<String, String>> _people = {};

  /// TMDB's own numbers, for what's only known by an IMDb id.
  final Map<String, String> _numbers = {};

  final List<String> _waiting = [];
  final Set<String> _asking = {};

  /// Didn't get an answer since the app was started.
  final Set<String> _missed = {};

  /// Waited for long enough, by the same names as [_asking].
  final Set<String> _late = {};
  final Map<String, Timer> _patience = {};
  int _failures = 0;
  DateTime? _restUntil;
  Timer? _telling;
  Timer? _saving;

  @visibleForTesting
  bool get busy =>
      _asking.isNotEmpty || _waiting.isNotEmpty || _telling != null;

  /// [words] when they're written in [language], and nothing otherwise. TMDB
  /// answers in English where it has nothing else, and servers do the same.
  static String inLanguage(Object? words, String language) {
    if (words is! String) return '';
    final letters = language == 'ar' ? _arabic : _latin;
    return letters.hasMatch(words) ? words.trim() : '';
  }

  /// The language what titles are about is wanted in, or null for one that
  /// can't be told from others by its letters.
  String? get _spoken {
    final language = languageOf();
    return language == 'ar' || language == 'en' ? language : null;
  }

  static String _tongue(String language) =>
      language == 'ar' ? 'ar-SA' : 'en-US';

  // --- What titles go by ------------------------------------------------

  static String? _idOf(Map<String, dynamic> raw, String name) {
    final ids = raw['ProviderIds'];
    if (ids is! Map) return null;
    for (final MapEntry(:key, :value) in ids.entries) {
      if ('$key'.toLowerCase() == name) return '$value';
    }
    return null;
  }

  /// What a film or a show is kept under, or null for one TMDB can't be asked
  /// about.
  static String? keyOf(Map<String, dynamic> raw) {
    final kind = switch (raw['Type']) {
      'Movie' => 'movie',
      'Series' => 'tv',
      _ => null,
    };
    if (kind == null) return null;
    final tmdb = _idOf(raw, 'tmdb');
    if (tmdb != null && _number.hasMatch(tmdb)) return '$kind/$tmdb';
    final imdb = _idOf(raw, 'imdb');
    return imdb != null && _imdbId.hasMatch(imdb) ? '$kind/$imdb' : null;
  }

  // --- What's known -----------------------------------------------------

  /// What's known of [key] in [language]. Asks for it when that hasn't been
  /// done, so only what's drawn is asked about.
  TmdbTitle? titleOf(String? key, String language) {
    if (key == null || !ready) return null;
    final known = _kept[language]?[key];
    if (known == null ||
        DateTime.now().millisecondsSinceEpoch - known.at >
            _keep.inMilliseconds) {
      _want('$language/$key');
    }
    return known;
  }

  /// Whether an answer about [key] may still come.
  bool isComing(String? key, String language) =>
      key != null &&
      ready &&
      !(_kept[language]?.containsKey(key) ?? false) &&
      _mayCome('$language/$key');

  bool _mayCome(String name) => !_missed.contains(name) && !_resting;

  bool get _resting {
    final until = _restUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  /// What to show as what a title is about, in place of [has], what its
  /// server says. Empty for as long as an answer is waited for, so one
  /// language isn't seen turning into the other.
  String? aboutOf(Map<String, dynamic> raw, String? has) {
    final language = _spoken;
    if (!ready || language == null) return has;
    if (inLanguage(has, language).isNotEmpty) return has;
    final key = keyOf(raw);
    if (key == null) return has;
    final known = titleOf(key, language);
    if (known != null) return known.about.isEmpty ? has : known.about;
    return _heldFor('$language/$key') ? '' : has;
  }

  /// The same for an episode of [show], and its Arabic name.
  TmdbEpisode? episodeOf(
    Map<String, dynamic> raw,
    Map<String, dynamic> show,
    String language,
  ) {
    final name = _seasonOf(raw, show, language);
    if (name == null || !ready) return null;
    final season = _seasons[name];
    if (season == null) {
      _want(name);
      return null;
    }
    return season[(raw['IndexNumber'] as num?)?.toInt()] ??
        (name: '', about: '');
  }

  String? _seasonOf(
    Map<String, dynamic> raw,
    Map<String, dynamic> show,
    String language,
  ) {
    final key = keyOf(show);
    final season = raw['ParentIndexNumber'];
    return key == null || season is! num || raw['IndexNumber'] is! num
        ? null
        : '$language/$key/${season.toInt()}';
  }

  /// What an episode is about. [showOf] answers with its show, or with null
  /// while that's still being read from the server.
  String? episodeAbout(
    Map<String, dynamic> raw,
    Map<String, dynamic>? Function() showOf,
    String? has,
  ) {
    final language = _spoken;
    if (!ready || language == null) return has;
    if (inLanguage(has, language).isNotEmpty) return has;
    final show = showOf();
    if (show == null) return has;
    final name = _seasonOf(raw, show, language);
    if (name == null) return has;
    final known = episodeOf(raw, show, language);
    if (known != null) return known.about.isEmpty ? has : known.about;
    return _heldFor(name) ? '' : has;
  }

  /// Whether the place of [name] is still held, which starts with the first
  /// one to ask.
  bool _heldFor(String name) {
    if (_late.contains(name) || !_mayCome(name)) return false;
    _patience[name] ??= Timer(patience, () {
      _patience.remove(name);
      _late.add(name);
      _tell();
    });
    return true;
  }

  static String picture(String path) => '$_pictures$path';

  // --- Asking -----------------------------------------------------------

  void _want(String name) {
    if (_asking.contains(name) || _waiting.contains(name) || _resting) return;
    if (_missed.contains(name)) return;
    _waiting.add(name);
    // Not while the page is still being built.
    scheduleMicrotask(_next);
  }

  void _next() {
    while (_asking.length < _together && _waiting.isNotEmpty) {
      // The last one drawn is the likeliest to still be on the screen.
      unawaited(_answer(_waiting.removeLast()));
    }
  }

  Future<void> _answer(String name) async {
    _asking.add(name);
    // `ar/movie/12`, `ar/tv/12/3` for a season, or `ar/movie/12/people`.
    final [language, kind, id, ...part] = name.split('/');
    final key = '$kind/$id';
    try {
      if (part.isEmpty) {
        final title = await _look(key, language);
        (_kept[language] ??= {})[key] = title;
        _saveSoon(language);
      } else if (part.single == 'people') {
        _people[key] = await _lookAtPeople(key);
      } else {
        _seasons[name] = await _lookAtSeason(key, part.single, language);
      }
      _failures = 0;
    } catch (error) {
      // Never the address, which has the key in it.
      debugPrint('[TMDB] No answer about a title: ${_reasonOf(error)}');
      _missed.add(name);
      if (++_failures >= _together) {
        _failures = 0;
        _waiting.clear();
        _missed.clear();
        _restUntil = DateTime.now().add(_rest);
      }
    }
    _patience.remove(name)?.cancel();
    _asking.remove(name);
    _tell();
    _next();
  }

  static String _reasonOf(Object error) => error is DioException
      ? '${error.type.name} ${error.response?.statusCode ?? ''}'
      : '${error.runtimeType}';

  Future<Map<String, dynamic>> _ask(
    String path, [
    Map<String, String> values = const {},
  ]) async {
    final answer = await dio.get<dynamic>(
      '$_host$path',
      queryParameters: {'api_key': key, ...values},
    );
    final data = answer.data;
    return Map<String, dynamic>.from(
      (data is String ? jsonDecode(data) : data) as Map,
    );
  }

  /// TMDB's own number for [key].
  Future<String?> _numberOf(String key) async {
    final [kind, id] = key.split('/');
    if (!id.startsWith('tt')) return id;
    if (_numbers[key] case final known?) return known;
    final found = await _ask('/find/$id', {'external_source': 'imdb_id'});
    final all = found[kind == 'movie' ? 'movie_results' : 'tv_results'];
    final number = all is List && all.isNotEmpty
        ? '${(all.first as Map)['id']}'
        : null;
    if (number != null) _numbers[key] = number;
    return number;
  }

  Future<TmdbTitle> _look(String key, String language) async {
    final at = DateTime.now().millisecondsSinceEpoch;
    final number = await _numberOf(key);
    if (number == null) return TmdbTitle(at: at);
    final title = await _ask('/${key.split('/').first}/$number', {
      'language': _tongue(language),
      'append_to_response': 'images',
      'include_image_language': language,
    });
    final images = title['images'];
    String first(String kind) {
      for (final one in (images is Map ? images[kind] : null) as List? ?? []) {
        if (one is! Map || one['iso_639_1'] != language) continue;
        final path = '${one['file_path'] ?? ''}';
        // Nothing here draws one of these.
        if (path.startsWith('/') && !path.endsWith('.svg')) return path;
      }
      return '';
    }

    return TmdbTitle(
      name: inLanguage(title['title'] ?? title['name'], language),
      about: inLanguage(title['overview'], language),
      poster: first('posters'),
      logo: first('logos'),
      at: at,
    );
  }

  /// An episode nobody named is called "Episode 3", which its card says
  /// already.
  static final _unnamed = RegExp(
    r'^(الحلقة|Episode)\s*\d+$',
    caseSensitive: false,
  );

  Future<Map<int, TmdbEpisode>> _lookAtSeason(
    String key,
    String season,
    String language,
  ) async {
    final number = await _numberOf(key);
    if (number == null) return const {};
    final Map<String, dynamic> all;
    try {
      all = await _ask('/tv/$number/season/$season', {
        'language': _tongue(language),
      });
    } on DioException catch (error) {
      // Servers number some seasons in their own way.
      if (error.response?.statusCode == 404) return const {};
      rethrow;
    }
    return {
      for (final one in all['episodes'] as List? ?? const [])
        if (one is Map && one['episode_number'] is num)
          (one['episode_number'] as num).toInt(): (
            name: switch (inLanguage(one['name'], language)) {
              final name when _unnamed.hasMatch(name) => '',
              final name => name,
            },
            about: inLanguage(one['overview'], language),
          ),
    };
  }

  /// The TMDB numbers of what Arabic [words] find there, since most servers
  /// only know titles by their English names.
  Future<({List<String> movies, List<String> series})> numbersFor(
    String words,
  ) async {
    if (!ready || !_arabic.hasMatch(words)) {
      return (movies: const <String>[], series: const <String>[]);
    }
    final Map<String, dynamic> found;
    try {
      found = await _ask('/search/multi', {
        'query': words,
        'language': _tongue('ar'),
      });
    } catch (error) {
      debugPrint('[TMDB] No answer to a search: ${_reasonOf(error)}');
      return (movies: const <String>[], series: const <String>[]);
    }
    List<String> of(String kind) => [
      for (final one in found['results'] as List? ?? const [])
        if (one is Map && one['media_type'] == kind) '${one['id']}',
    ];
    return (movies: of('movie'), series: of('tv'));
  }

  /// The Arabic name of someone who's in the title [raw], or null when there's
  /// none or it isn't here yet.
  String? personIn(Map<String, dynamic> raw, String name) {
    final key = keyOf(raw);
    if (key == null || !ready) return null;
    final people = _people[key];
    if (people == null) _want('ar/$key/people');
    return people?[name.toLowerCase()];
  }

  Future<Map<String, String>> _lookAtPeople(String key) async {
    final number = await _numberOf(key);
    if (number == null) return const {};
    final all = await _ask('/${key.split('/').first}/$number/credits', {
      'language': _tongue('ar'),
    });
    return {
      for (final kind in const ['cast', 'crew'])
        for (final one in all[kind] as List? ?? const [])
          if (one is Map && one['original_name'] is String)
            if (inLanguage(one['name'], 'ar') case final name
                when name.isNotEmpty)
              '${one['original_name']}'.toLowerCase(): name,
    };
  }

  /// Answers arrive one after the other, and the page is drawn again for
  /// several of them together.
  void _tell() {
    _telling ??= Timer(const Duration(milliseconds: 250), () {
      _telling = null;
      notifyListeners();
    });
  }

  // --- On this device ---------------------------------------------------

  Future<File?> _file(String language) async {
    if (kIsWeb) return null;
    final folder = await getApplicationSupportDirectory();
    return File('${folder.path}/boo_tmdb_$language.json');
  }

  Future<void> load() async {
    for (final language in const ['ar', 'en']) {
      try {
        final file = await _file(language);
        if (file == null || !await file.exists()) continue;
        final all = jsonDecode(await file.readAsString()) as Map;
        _kept[language] = {
          for (final MapEntry(:key, :value) in all.entries)
            '$key': switch (value as List) {
              [
                final String name,
                final String about,
                final String poster,
                final String logo,
                final num at,
              ] =>
                TmdbTitle(
                  name: name,
                  about: about,
                  poster: poster,
                  logo: logo,
                  at: at.toInt(),
                ),
              _ => const TmdbTitle(at: 0),
            },
        };
      } catch (error) {
        debugPrint('[TMDB] What was kept could not be read: $error');
      }
    }
  }

  final Set<String> _unsaved = {};

  void _saveSoon(String language) {
    _unsaved.add(language);
    _saving ??= Timer(const Duration(seconds: 3), () {
      _saving = null;
      final languages = _unsaved.toList();
      _unsaved.clear();
      for (final language in languages) {
        unawaited(_save(language));
      }
    });
  }

  Future<void> _save(String language) async {
    final all = _kept[language];
    if (all == null) return;
    if (all.length > _most) {
      final oldest = all.entries.toList()
        ..sort((a, b) => a.value.at.compareTo(b.value.at));
      for (final entry in oldest.take(all.length - _most)) {
        all.remove(entry.key);
      }
    }
    try {
      final file = await _file(language);
      if (file == null) return;
      await file.writeAsString(
        jsonEncode({
          for (final MapEntry(:key, value: title) in all.entries)
            key: [title.name, title.about, title.poster, title.logo, title.at],
        }),
      );
    } catch (error) {
      debugPrint('[TMDB] Could not be kept: $error');
    }
  }

  @visibleForTesting
  void reset() {
    for (final timer in [..._patience.values, ?_telling, ?_saving]) {
      timer.cancel();
    }
    _patience.clear();
    _telling = null;
    _saving = null;
    key = '';
    active = false;
    languageOf = () => 'en';
    _kept.clear();
    _seasons.clear();
    _people.clear();
    _numbers.clear();
    _waiting.clear();
    _asking.clear();
    _missed.clear();
    _late.clear();
    _unsaved.clear();
    _failures = 0;
    _restUntil = null;
  }
}
