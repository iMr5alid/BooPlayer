import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:server_core/server_core.dart' show AppScope;

import '../data/services/app_update_service.dart' show AppUpdateService;

/// A newer version of this app, ready to be downloaded.
class NewVersion {
  final String version;
  final Uri file;
  final int size;

  /// What the whole file adds up to, in SHA-256.
  final String checksum;

  const NewVersion({
    required this.version,
    required this.file,
    required this.size,
    required this.checksum,
  });
}

/// Looks for a newer version among this app's releases, downloads it, and
/// hands it to Android to install. Android asks before it installs anything,
/// and takes only a file signed with the same key as the app it replaces.
class AppUpdates {
  AppUpdates({
    http.Client Function()? client,
    Future<String> Function()? currentVersion,
    Future<String?> Function()? installer,
    Future<Directory> Function()? cache,
    DateTime Function()? now,
    PreferenceStore? store,
    bool? onAndroid,
  }) : _client = client ?? http.Client.new,
       _currentVersion =
           currentVersion ??
           (() async => (await PackageInfo.fromPlatform()).version),
       _installer =
           installer ??
           (() async => (await PackageInfo.fromPlatform()).installerStore),
       _cache = cache ?? getTemporaryDirectory,
       _now = now ?? DateTime.now,
       _store = store,
       _onAndroid = onAndroid ?? (!kIsWeb && Platform.isAndroid);

  static final latest = Uri.https(
    'api.github.com',
    '/repos/iMr5alid/BooPlayer/releases/latest',
  );

  /// The file's name in every release, which the Downloader code needs too.
  static const fileName = 'BooPlayer-Android.apk';

  static const _channel = MethodChannel('org.moonfin.androidtv/app_update');
  static const _laterVersion = 'booplayer_update_later_version';
  static const _laterUntil = 'booplayer_update_later_until_ms';
  static const _between = Duration(hours: 6);
  static const _later = Duration(days: 3);

  final http.Client Function() _client;
  final Future<String> Function() _currentVersion;
  final Future<String?> Function() _installer;
  final Future<Directory> Function() _cache;
  final DateTime Function() _now;
  final PreferenceStore? _store;
  final bool _onAndroid;
  DateTime? _looked;
  NewVersion? _waiting;

  /// Whether this device can take an update from the app itself. An iPhone and
  /// an Apple TV can't.
  bool get offered => _onAndroid && AppScope.current.ownInterface;

  /// The newer version to speak of, if there is one. It looks only so often,
  /// and what it found waits here until [told].
  Future<NewVersion?> due() async {
    final now = _now();
    final looked = _looked;
    if (!offered) return null;
    if (looked != null && now.difference(looked) < _between) return _waiting;
    _looked = now;
    _waiting = null;
    try {
      // A store brings its own updates.
      if (AppUpdateService.isStoreInstaller(await _installer())) return null;
      final found = await look();
      if (found == null) {
        await _clear();
        return null;
      }
      final until = _store?.getInt(_laterUntil) ?? 0;
      final putOff =
          _store?.getString(_laterVersion) == found.version &&
          now.millisecondsSinceEpoch < until;
      return _waiting = putOff ? null : found;
    } catch (_) {
      // No connection, say. The next time asks again.
      _looked = null;
      return null;
    }
  }

  /// The viewer has heard of it, which will do for now.
  void told() => _waiting = null;

  /// Keeps quiet about [version] for a few days.
  Future<void> putOff(NewVersion version) async {
    await _store?.setString(_laterVersion, version.version);
    await _store?.setInt(
      _laterUntil,
      _now().add(_later).millisecondsSinceEpoch,
    );
  }

  /// The newest version when it's newer than this one. Throws when it can't be
  /// found out.
  Future<NewVersion?> look() async {
    final client = _client();
    try {
      final answer = await client
          .get(
            latest,
            headers: const {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'BooPlayer',
            },
          )
          .timeout(const Duration(seconds: 12));
      if (answer.statusCode != 200) {
        throw HttpException('releases answered ${answer.statusCode}');
      }
      final found = read(jsonDecode(utf8.decode(answer.bodyBytes)));
      return found != null && isNewer(found.version, await _currentVersion())
          ? found
          : null;
    } finally {
      client.close();
    }
  }

  /// The version a release holds, or null while its file isn't there yet.
  @visibleForTesting
  static NewVersion? read(Object? release) {
    if (release is! Map || release['assets'] is! List) return null;
    final version = '${release['tag_name'] ?? ''}'.trim().replaceFirst(
      RegExp('^[vV]'),
      '',
    );
    for (final asset in release['assets'] as List) {
      if (asset is! Map || asset['name'] != fileName) continue;
      final file = Uri.tryParse('${asset['browser_download_url']}');
      final size = asset['size'];
      final checksum = '${asset['digest'] ?? ''}';
      if (version.isEmpty ||
          asset['state'] != 'uploaded' ||
          file == null ||
          !file.isScheme('https') ||
          file.host != 'github.com' ||
          size is! int ||
          size <= 0 ||
          !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(checksum)) {
        return null;
      }
      return NewVersion(
        version: version,
        file: file,
        size: size,
        checksum: checksum.substring('sha256:'.length),
      );
    }
    return null;
  }

  @visibleForTesting
  static bool isNewer(String candidate, String current) {
    List<int> parts(String version) => [
      for (final part in version.split(RegExp('[-+]')).first.split('.'))
        int.tryParse(part) ?? 0,
    ];
    final a = parts(candidate), b = parts(current);
    for (var i = 0; i < a.length || i < b.length; i++) {
      final left = i < a.length ? a[i] : 0, right = i < b.length ? b[i] : 0;
      if (left != right) return left > right;
    }
    return false;
  }

  /// Downloads [version] and tells [onProgress] how far along it is, from 0 to
  /// 1. Null when [stopped] says so, and it throws when the file didn't arrive
  /// whole. One already here isn't downloaded again: Android may close the app
  /// when it's allowed to install, and then the viewer comes back to this.
  Future<File?> fetch(
    NewVersion version, {
    required void Function(double done) onProgress,
    required bool Function() stopped,
  }) async {
    final folder = await _folder();
    final file = File('${folder.path}/BooPlayer-${version.checksum}.apk');
    if (await file.exists()) {
      if (await file.length() == version.size &&
          '${await sha256.bind(file.openRead()).first}' == version.checksum) {
        onProgress(1);
        return file;
      }
    }
    await _clear();
    await folder.create(recursive: true);
    final part = File('${file.path}.part');
    final client = _client();
    IOSink? sink;
    try {
      final answer = await client
          .send(http.Request('GET', version.file))
          .timeout(const Duration(seconds: 20));
      if (answer.statusCode != 200) {
        throw HttpException('the file answered ${answer.statusCode}');
      }
      sink = part.openWrite();
      Digest? sum;
      final adding = sha256.startChunkedConversion(
        ChunkedConversionSink.withCallback((sums) => sum = sums.single),
      );
      var got = 0;
      await for (final bytes in answer.stream.timeout(
        const Duration(seconds: 30),
      )) {
        if (stopped()) return null;
        got += bytes.length;
        if (got > version.size) break;
        sink.add(bytes);
        adding.add(bytes);
        // Waits for the storage, or a fast connection fills the memory.
        if (got % (4 << 20) < bytes.length) await sink.flush();
        onProgress(got / version.size);
      }
      adding.close();
      await sink.close();
      sink = null;
      if (got != version.size || '$sum' != version.checksum) {
        throw const FileSystemException('the update did not arrive whole');
      }
      return stopped() ? null : await part.rename(file.path);
    } finally {
      client.close();
      await sink?.close();
      if (await part.exists()) await part.delete();
    }
  }

  /// Opens Android's own installer on [file]. False when there is none.
  Future<bool> install(File file) async =>
      await _channel.invokeMethod<bool>('install', {'path': file.path}) ??
      false;

  Future<Directory> _folder() async =>
      Directory('${(await _cache()).path}/update');

  /// Takes away what an earlier update left behind.
  Future<void> _clear() async {
    try {
      final folder = await _folder();
      if (await folder.exists()) await folder.delete(recursive: true);
    } on FileSystemException {
      // It's in the cache, which Android empties by itself.
    }
  }
}
