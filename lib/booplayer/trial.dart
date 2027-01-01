import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A build that is handed to testers: it opens one server alone, with a code
/// that is an account there, and closes itself on a day that's set.
///
/// Which server and which day is in `assets/trial.json`, as
/// `{"server": "https://…", "ends": "2027-02-01"}`. It's empty in every other
/// build, where nothing here does anything. `scripts/make_trial.py` writes it
/// into a file that was built already, so an address is never in the project.
class Trial extends ChangeNotifier {
  Trial({this.server = '', this.ends, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static Trial current = Trial();

  static const _file = 'assets/trial.json';

  /// Reads what this build is, once, before anything is opened.
  static Future<void> start({AssetBundle? bundle}) async {
    try {
      final text = await (bundle ?? rootBundle).loadString(_file, cache: false);
      final told = jsonDecode(text) as Map<String, dynamic>;
      final server = told['server'] as String? ?? '';
      if (server.isEmpty) return;
      // A day on its own is that day everywhere, not by each device's zone.
      current = Trial(
        server: server,
        ends: DateTime.parse('${told['ends']}T00:00:00Z'),
      );
      await current.load();
    } catch (error) {
      debugPrint('Trial: $error');
    }
  }

  /// The address of the testers' server.
  final String server;

  /// The day it closes.
  final DateTime? ends;
  final DateTime Function() _clock;

  static const _seenKey = 'boo_trial_seen';
  static const _homeKey = 'boo_trial_server_id';

  bool get isOn => server.isNotEmpty;

  /// The newest time the server gave, and the device's own when it did.
  /// Turning a device's clock back doesn't bring more days.
  DateTime? _seen;
  DateTime? _seenAt;
  bool _fresh = false;
  Timer? _watch;

  /// The server's id in this app, once a code opened it.
  String? _homeId;

  DateTime get _now {
    final device = _clock();
    final seen = _seen;
    if (seen == null) return device;
    // What the server said a moment ago counts over a clock that's off.
    if (_fresh) {
      final since = device.difference(_seenAt!);
      return since.isNegative ? seen : seen.add(since);
    }
    return device.isAfter(seen) ? device : seen;
  }

  bool get hasEnded {
    final ends = this.ends;
    return isOn && ends != null && !_now.isBefore(ends);
  }

  /// Whether [serverId] is the one this build is for.
  bool opens(String? serverId) =>
      !isOn || (serverId != null && serverId == _homeId);

  Future<void> load() async {
    if (!isOn) return;
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getInt(_seenKey);
    if (seen != null) _seen = DateTime.fromMillisecondsSinceEpoch(seen);
    _homeId = prefs.getString(_homeKey);
    unawaited(askTheTime());
    _watch ??= Timer.periodic(const Duration(minutes: 10), (_) {
      unawaited(askTheTime());
    });
  }

  Future<void> entered(String serverId) async {
    _homeId = serverId;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_homeKey, serverId);
  }

  /// Asks the server what day it is, and tells when that closes the build.
  Future<void> askTheTime({Dio? dio}) async {
    try {
      final asked = dio ?? Dio();
      final answer = await asked.get<dynamic>(
        '${server.replaceFirst(RegExp(r'/+$'), '')}/System/Info/Public',
        options: Options(
          receiveTimeout: const Duration(seconds: 10),
          validateStatus: (_) => true,
        ),
      );
      if (dio == null) asked.close();
      final time = readHttpDate(answer.headers.value('date'));
      if (time != null) {
        _seen = time;
        _seenAt = _clock();
        _fresh = true;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_seenKey, time.millisecondsSinceEpoch);
      }
    } catch (_) {
      // Nothing opens without the server anyway.
    }
    if (!_isDisposed && hasEnded) notifyListeners();
  }

  bool _isDisposed = false;

  @override
  void dispose() {
    _isDisposed = true;
    _watch?.cancel();
    super.dispose();
  }

  /// A code however it was typed: small letters, spaces and dashes don't count.
  static String clean(String typed) =>
      typed.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

  /// `Fri, 01 Jan 2027 09:22:27 GMT`, the way servers write the time.
  @visibleForTesting
  static DateTime? readHttpDate(String? text) {
    final match = RegExp(r'(\d{1,2}) (\w{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2})')
        .firstMatch(text ?? '');
    if (match == null) return null;
    final at = 'JanFebMarAprMayJunJulAugSepOctNovDec'.indexOf(match[2]!);
    if (at < 0) return null;
    int part(int n) => int.parse(match[n]!);
    return DateTime.utc(
      part(3),
      at ~/ 3 + 1,
      part(1),
      part(4),
      part(5),
      part(6),
    );
  }
}
