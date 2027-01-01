import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:server_core/server_core.dart' show AppScope;

import '../database/offline_database.dart';
import '../repositories/offline_repository.dart';

/// The folder downloads are kept in, which the Files app shows by name.
class DownloadFolder {
  const DownloadFolder._();

  static const earlierName = 'Moonfin';
  static const ownName = 'BooPlayer';

  static String get name =>
      AppScope.current.ownInterface ? ownName : earlierName;

  /// The folder inside [base]. One still under the earlier name is used as it
  /// is, until [settle] could rename it.
  static Future<Directory> within(Directory base) async {
    final named = Directory('${base.path}/$name');
    final earlier = Directory('${base.path}/$earlierName');
    return !await named.exists() && await earlier.exists() ? earlier : named;
  }

  /// Gives the folder in [base] the app's name, and puts right the saved paths
  /// of files that are still there under another one. An iPhone may also move
  /// all of an app's files when it's updated, which changes [base] itself.
  ///
  /// The folder keeps its name while a transfer still writes to it, so it's
  /// only renamed when [idle]. Returns whether any path changed.
  static Future<bool> settle({
    required Directory base,
    required OfflineRepository repository,
    required List<DownloadedItem> items,
    required bool idle,
  }) async {
    if (idle && name != earlierName) await _rename(base);
    var changed = false;
    for (final item in items) {
      final media = await _foundAgain(item.localFilePath, base);
      final poster = await _foundAgain(item.posterPath, base);
      final backdrop = await _foundAgain(item.backdropPath, base);
      final logo = await _foundAgain(item.logoPath, base);
      final thumb = await _foundAgain(item.thumbPath, base);
      if ([media, poster, backdrop, logo, thumb].every((it) => it == null)) {
        continue;
      }
      changed = true;
      await repository.updateItemPaths(
        itemId: item.itemId,
        serverId: item.serverId,
        localFilePath: media,
        posterPath: poster,
        backdropPath: backdrop,
        logoPath: logo,
        thumbPath: thumb,
      );
    }
    return changed;
  }

  static Future<void> _rename(Directory base) async {
    final earlier = Directory('${base.path}/$earlierName');
    if (!await earlier.exists()) return;
    // The database stays open in here until a launch could take it out.
    if (await File('${earlier.path}/DB/offline.db').exists()) return;
    final named = Directory('${base.path}/$name');
    try {
      if (!await named.exists()) {
        await earlier.rename(named.path);
        return;
      }
      // A transfer that ended after the rename made the earlier one again.
      await for (final entry in earlier.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entry is! File) continue;
        final target = File(
          p.join(named.path, p.relative(entry.path, from: earlier.path)),
        );
        if (await target.exists()) continue;
        await target.parent.create(recursive: true);
        await entry.rename(target.path);
      }
      await _removeEmpty(earlier);
    } on FileSystemException {
      // What couldn't move is still found where it is.
    }
  }

  /// Takes out the folders with nothing in them, [folder] last.
  static Future<bool> _removeEmpty(Directory folder) async {
    var empty = true;
    for (final entry in await folder.list(followLinks: false).toList()) {
      if (entry is! Directory || !await _removeEmpty(entry)) empty = false;
    }
    if (empty) await folder.delete();
    return empty;
  }

  /// Where the file behind [path] is now, or null when [path] still holds or
  /// the file is nowhere to be found.
  static Future<String?> _foundAgain(String? path, Directory base) async {
    if (path == null || path.isEmpty || await File(path).exists()) return null;
    for (final was in const [earlierName, ownName]) {
      final at = path.indexOf('/$was/');
      if (at < 0) continue;
      final inside = path.substring(at + was.length + 2);
      for (final name in const [ownName, earlierName]) {
        final now = '${base.path}/$name/$inside';
        if (await File(now).exists()) return now;
      }
    }
    return null;
  }
}
