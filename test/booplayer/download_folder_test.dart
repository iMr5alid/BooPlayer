import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/database/offline_database.dart';
import 'package:moonfin/data/repositories/offline_repository.dart';
import 'package:moonfin/data/services/download_folder.dart';
import 'package:server_core/server_core.dart' show AppScope;

void main() {
  late Directory base;
  late OfflineDatabase db;
  late OfflineRepository repository;

  setUp(() {
    AppScope.current = const AppScope.embyPlayer();
    base = Directory.systemTemp.createTempSync('download_folder');
    db = OfflineDatabase(DatabaseConnection(NativeDatabase.memory()));
    repository = OfflineRepository(db);
  });
  tearDown(() async {
    AppScope.current = const AppScope.everything();
    await db.close();
    base.deleteSync(recursive: true);
  });

  File write(String path) => File('${base.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(path);

  Future<void> save(String id, {String? file, String? poster}) =>
      repository.upsertItem(
        DownloadedItemsCompanion.insert(
          itemId: id,
          serverId: 's',
          type: 'Movie',
          name: id,
          metadataJson: '{}',
          downloadStatus: 2,
          localFilePath: Value(file),
          posterPath: Value(poster),
        ),
      );

  Future<bool> settle({bool idle = true}) async => DownloadFolder.settle(
    base: base,
    repository: repository,
    items: await repository.getItems(),
    idle: idle,
  );

  test('the folder takes the name of the app, and its files still play', () async {
    final film = write('Moonfin/Movies/Heat.mkv');
    final poster = write('Moonfin/images/heat.jpg');
    await save('heat', file: film.path, poster: poster.path);

    expect(await settle(), isTrue);

    expect(Directory('${base.path}/Moonfin').existsSync(), isFalse);
    final row = (await repository.getItem('heat'))!;
    expect(row.localFilePath, '${base.path}/BooPlayer/Movies/Heat.mkv');
    expect(File(row.localFilePath!).readAsStringSync(), contains('Heat'));
    expect(File(row.posterPath!).existsSync(), isTrue);
    expect((await DownloadFolder.within(base)).path, endsWith('/BooPlayer'));
    expect(await settle(), isFalse, reason: 'nothing is left to do');
  });

  test('waits for a transfer that still writes to the earlier folder', () async {
    final film = write('Moonfin/Movies/Heat.mkv');
    await save('heat', file: film.path);

    expect(await settle(idle: false), isFalse);
    expect(film.existsSync(), isTrue);
    expect((await DownloadFolder.within(base)).path, endsWith('/Moonfin'));
  });

  test('leaves the folder alone while the database is open in it', () async {
    write('Moonfin/DB/offline.db');
    final film = write('Moonfin/Movies/Heat.mkv');
    await settle();
    expect(film.existsSync(), isTrue);
  });

  test('takes in what came later, and never replaces a file', () async {
    write('BooPlayer/Movies/Heat.mkv').writeAsStringSync('the new one');
    final late_ = write('Moonfin/Movies/Up.mkv');
    write('Moonfin/Movies/Heat.mkv');
    await save('up', file: late_.path);

    await settle();

    expect(
      File('${base.path}/BooPlayer/Movies/Heat.mkv').readAsStringSync(),
      'the new one',
    );
    expect(File('${base.path}/Moonfin/Movies/Heat.mkv').existsSync(), isTrue);
    expect(
      (await repository.getItem('up'))!.localFilePath,
      '${base.path}/BooPlayer/Movies/Up.mkv',
    );
  });

  test('finds the files again after an update moved all of them', () async {
    write('BooPlayer/Movies/Heat.mkv');
    await save(
      'heat',
      file: '/var/mobile/Containers/OLD/Documents/Moonfin/Movies/Heat.mkv',
    );
    await save('gone', file: '/var/OLD/Documents/Moonfin/Movies/Gone.mkv');

    expect(await settle(), isTrue);
    expect(
      (await repository.getItem('heat'))!.localFilePath,
      '${base.path}/BooPlayer/Movies/Heat.mkv',
    );
    expect(
      (await repository.getItem('gone'))!.localFilePath,
      startsWith('/var/OLD'),
    );
  });
}
