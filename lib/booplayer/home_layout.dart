import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The parts of Home, in the order it starts with. The names are what's
/// stored, so renaming one drops what the viewer had set for it.
enum HomeSection {
  resume,
  forYou,
  added,
  topMovies,
  genre,
  topSeries,
  platforms,
  platform,
  collections,
  genres,
  libraries(shownAtFirst: false),
  libraryRows(shownAtFirst: false);

  const HomeSection({this.shownAtFirst = true});

  /// The last two repeat what the others and the menu hold, so they wait to
  /// be asked for.
  final bool shownAtFirst;
}

/// Which parts of Home this viewer wants, and in what order.
class HomeLayout extends ChangeNotifier {
  HomeLayout._();

  static final instance = HomeLayout._();

  static const _storageKey = 'boo_home_layout_v1';

  List<HomeSection> _order = HomeSection.values.toList();
  Set<HomeSection> _shown = _shownAtFirst();

  static Set<HomeSection> _shownAtFirst() => {
    for (final section in HomeSection.values)
      if (section.shownAtFirst) section,
  };

  /// Every part, shown or not.
  List<HomeSection> get order => List.unmodifiable(_order);

  bool shows(HomeSection section) => _shown.contains(section);

  List<HomeSection> get visible => [
    for (final section in _order)
      if (_shown.contains(section)) section,
  ];

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null) return;
      final data = jsonDecode(raw) as Map;
      final names = HomeSection.values.asNameMap();
      final order = [
        for (final name in data['order'] as List) ?names['$name'],
      ].toSet().toList();
      // A part added since it was stored goes after the one it follows here.
      for (final section in HomeSection.values) {
        if (order.contains(section)) continue;
        final before = HomeSection.values
            .take(section.index)
            .where(order.contains)
            .lastOrNull;
        order.insert(before == null ? 0 : order.indexOf(before) + 1, section);
      }
      final known = {for (final name in data['order'] as List) names['$name']};
      _order = order;
      _shown = {
        for (final name in data['shown'] as List) ?names['$name'],
        for (final section in _shownAtFirst())
          if (!known.contains(section)) section,
      };
      notifyListeners();
    } catch (error) {
      debugPrint('[Home] The layout could not be read: $error');
    }
  }

  Future<void> setShown(HomeSection section, bool shown) {
    shown ? _shown.add(section) : _shown.remove(section);
    return _save();
  }

  /// Moves the part at [from] so it ends up at [to].
  Future<void> move(int from, int to) {
    _order.insert(to, _order.removeAt(from));
    return _save();
  }

  Future<void> reset() async {
    _order = HomeSection.values.toList();
    _shown = _shownAtFirst();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  }

  Future<void> _save() async {
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode({
        'order': [for (final section in _order) section.name],
        'shown': [for (final section in _shown) section.name],
      }),
    );
  }
}
