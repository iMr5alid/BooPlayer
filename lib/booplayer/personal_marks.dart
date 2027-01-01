import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/aggregated_item.dart';

/// What one viewer thinks of a title.
class PersonalMark {
  final bool liked;

  /// One to five, or null while it isn't rated.
  final int? stars;
  final DateTime at;

  /// Enough of the title to draw it without asking the server.
  final Map<String, dynamic> item;

  const PersonalMark({
    required this.liked,
    required this.stars,
    required this.at,
    required this.item,
  });

  bool get isEmpty => !liked && stars == null;

  Map<String, dynamic> toJson() => {
    if (liked) 'l': true,
    'st': ?stars,
    'at': at.millisecondsSinceEpoch,
    'i': item,
  };

  static PersonalMark? fromJson(Object? json) {
    if (json is! Map || json['i'] is! Map) return null;
    return PersonalMark(
      liked: json['l'] == true,
      stars: (json['st'] as num?)?.toInt().clamp(1, 5),
      at: DateTime.fromMillisecondsSinceEpoch(
        (json['at'] as num?)?.toInt() ?? 0,
      ),
      item: Map<String, dynamic>.from(json['i'] as Map),
    );
  }
}

/// Likes and stars. Emby answers a rating with success and stores nothing, so
/// they're kept on this device, a set for each viewer.
class PersonalMarks extends ChangeNotifier {
  PersonalMarks._();

  static final instance = PersonalMarks._();

  static const _keyPrefix = 'boo_marks_v1_';

  /// What a card needs to draw a title.
  static const _kept = [
    'Name',
    'OriginalTitle',
    'Type',
    'Genres',
    'ProductionYear',
    'ImageTags',
    'BackdropImageTags',
    'ProviderIds',
    'ServerId',
    'SeriesId',
    'SeriesName',
  ];

  String? _user;
  Map<String, PersonalMark> _marks = {};
  Future<void>? _loading;

  static String _key(AggregatedItem item) => '${item.serverId}/${item.id}';

  /// Shows [userId]'s marks. Asking again for the same one costs nothing.
  Future<void> open(String? userId) {
    if (userId == _user && _loading != null) return _loading!;
    _user = userId;
    _marks = {};
    return _loading = _load(userId);
  }

  Future<void> _load(String? userId) async {
    // Pages open these while they're being built, so nobody is told before
    // that's done.
    final prefs = await SharedPreferences.getInstance();
    if (_user != userId) return;
    if (userId == null) return notifyListeners();
    final loaded = <String, PersonalMark>{};
    try {
      final raw = jsonDecode(prefs.getString('$_keyPrefix$userId') ?? '{}');
      for (final MapEntry(:key, :value) in (raw as Map).entries) {
        if (PersonalMark.fromJson(value) case final mark?) {
          loaded['$key'] = mark;
        }
      }
    } catch (error) {
      debugPrint('[Marks] Could not be read: $error');
    }
    // Something marked before this finished stays.
    _marks = {...loaded, ..._marks};
    notifyListeners();
  }

  PersonalMark? of(AggregatedItem item) => _marks[_key(item)];

  bool isLiked(AggregatedItem item) => of(item)?.liked ?? false;

  int? starsOf(AggregatedItem item) => of(item)?.stars;

  /// Newest first.
  List<AggregatedItem> get liked => _items((mark) => mark.liked);

  /// What there is to go by for suggestions: liked, or given four or more.
  List<AggregatedItem> get loved =>
      _items((mark) => mark.liked || (mark.stars ?? 0) >= 4);

  /// Everything that was liked or rated.
  List<AggregatedItem> get marked => _items((mark) => !mark.isEmpty);

  List<AggregatedItem> _items(bool Function(PersonalMark) test) {
    final marks = _marks.entries.where((entry) => test(entry.value)).toList()
      ..sort((a, b) => b.value.at.compareTo(a.value.at));
    return [
      for (final entry in marks)
        AggregatedItem(
          id: entry.key.split('/').last,
          serverId: entry.value.item['ServerId']?.toString() ?? '',
          rawData: {...entry.value.item, 'Id': entry.key.split('/').last},
        ),
    ];
  }

  Future<void> toggleLike(AggregatedItem item) => _put(
    item,
    (mark) => (liked: !(mark?.liked ?? false), stars: mark?.stars),
  );

  Future<void> setStars(AggregatedItem item, int? stars) =>
      _put(item, (mark) => (liked: mark?.liked ?? false, stars: stars));

  Future<void> _put(
    AggregatedItem item,
    ({bool liked, int? stars}) Function(PersonalMark?) change,
  ) async {
    final user = _user;
    final key = _key(item);
    final next = change(_marks[key]);
    final mark = PersonalMark(
      liked: next.liked,
      stars: next.stars,
      at: DateTime.now(),
      item: {
        for (final field in _kept)
          if (item.rawData[field] != null) field: item.rawData[field],
        'ServerId': item.serverId,
      },
    );
    if (mark.isEmpty) {
      _marks.remove(key);
    } else {
      _marks[key] = mark;
    }
    notifyListeners();
    if (user == null) return;
    // Everything has to be read before it's written back.
    await _loading;
    if (_user != user) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_keyPrefix$user',
      jsonEncode({for (final e in _marks.entries) e.key: e.value.toJson()}),
    );
  }

  @visibleForTesting
  void reset() {
    _user = null;
    _marks = {};
    _loading = null;
  }
}
