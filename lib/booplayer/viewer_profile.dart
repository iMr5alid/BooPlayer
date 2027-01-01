import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What a viewer goes by in this app: a name and a picture of their choosing.
typedef ViewerProfile = ({String? name, String? avatar});

/// The names and pictures viewers picked, in place of the ones their accounts
/// have. They're kept on this device, a pair for each account, and the server
/// never hears of them.
class ViewerProfiles extends ChangeNotifier {
  ViewerProfiles._();

  static final instance = ViewerProfiles._();

  static const _storageKey = 'boo_viewer_profiles_v1';

  /// No longer than fits beside the picture.
  static const longestName = 24;

  /// Set once this app's own interface is on.
  bool active = false;

  /// By account id. One that was asked and picked nothing is in here as well.
  Map<String, ViewerProfile> _profiles = {};

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null) return;
      _profiles = {
        for (final MapEntry(:key, :value) in (jsonDecode(raw) as Map).entries)
          '$key': (
            name: (value as Map)['name'] as String?,
            avatar: value['avatar'] as String?,
          ),
      };
    } catch (error) {
      debugPrint('[Profile] Could not be read: $error');
    }
  }

  ViewerProfile? of(String? userId) => active ? _profiles[userId] : null;

  /// The picture picked for [userId].
  String? avatarOf(String? userId) => of(userId)?.avatar;

  /// What to call the account [userId], which the server knows as
  /// [accountName]. Many accounts are named by an email address, and the part
  /// before the @ is all of it that reads as a name.
  String nameOf(String? userId, String accountName) {
    if (!active) return accountName;
    if (of(userId)?.name case final name?) return name;
    final at = accountName.indexOf('@');
    return at > 0 ? accountName.substring(0, at) : accountName;
  }

  /// Whether to offer [userId] a name and a picture. Asked once.
  bool shouldAsk(String? userId) =>
      active && userId != null && !_profiles.containsKey(userId);

  Future<void> save(String userId, {String? name, String? avatar}) async {
    final trimmed = name?.trim().replaceAll(RegExp(r'\s+'), ' ') ?? '';
    final short = trimmed.characters(longestName);
    _profiles[userId] = (name: short.isEmpty ? null : short, avatar: avatar);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode({
        for (final MapEntry(:key, :value) in _profiles.entries)
          key: {'name': ?value.name, 'avatar': ?value.avatar},
      }),
    );
  }

  @visibleForTesting
  void reset() {
    active = false;
    _profiles = {};
  }
}

extension on String {
  /// The first [count] whole characters, so nothing made of several is cut.
  String characters(int count) {
    final runes = this.runes;
    return runes.length <= count
        ? this
        : String.fromCharCodes(runes.take(count)).trim();
  }
}
