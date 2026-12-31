import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin/auth/models/user.dart';
import 'package:moonfin/auth/repositories/user_repository.dart';
import 'package:moonfin/booplayer/artwork_choices.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/services/media_server_client_factory.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/amber/artwork_sheet.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Admin extends Fake implements AdminItemsApi {
  final List<ImageType> asked = [];
  bool fails = false;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #getRemoteImages) {
      return super.noSuchMethod(invocation);
    }
    final type = invocation.namedArguments[#imageType] as ImageType;
    asked.add(type);
    if (fails) return Future<Map<String, dynamic>>.error(Exception('offline'));
    return Future.value(<String, dynamic>{
      'Images': [
        for (final (index, source) in ['TheMovieDb', 'FanArt', 'FanArt'].indexed)
          <String, dynamic>{
            'ProviderName': source,
            'Url': 'https://pictures.example/${type.name}-$index.jpg',
            'Language': 'en',
          },
      ],
    });
  }
}

class _Images extends Fake implements ImageApi {
  @override
  dynamic noSuchMethod(Invocation invocation) => 'https://media.example/own';
}

class _Client extends Fake implements MediaServerClient {
  @override
  final AdminItemsApi adminItemsApi = _Admin();

  @override
  final ImageApi imageApi = _Images();
}

class _Factory extends Fake implements MediaServerClientFactory {
  _Factory(this.client);

  final MediaServerClient client;

  @override
  MediaServerClient clientForServerOrActive(String? serverId) => client;
}

class _Users extends Fake implements UserRepository {
  bool admin = false;

  @override
  User? get currentUser => PrivateUser(
    id: 'viewer',
    name: 'Viewer',
    serverId: 's',
    accessToken: '',
    lastUsed: DateTime(2026),
    isAdministrator: admin,
  );
}

void main() {
  late _Client client;
  late _Users users;
  final film = AggregatedItem(
    id: 'film',
    serverId: 's',
    rawData: const {
      'Id': 'film',
      'Name': 'Film',
      'Type': 'Movie',
      'ImageTags': {'Primary': 'p'},
    },
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ArtworkChoices.instance.load();
    client = _Client();
    users = _Users();
    GetIt.instance
      ..registerSingleton<MediaServerClientFactory>(_Factory(client))
      ..registerSingleton<UserRepository>(users);
  });

  tearDown(() async {
    await ArtworkChoices.instance.pick('film', ImageType.primary, null);
    await GetIt.instance.reset();
  });

  Future<void> open(WidgetTester tester, {String language = 'en'}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: ArtworkSheet(item: film)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('a tapped picture becomes the poster, and the first undoes it', (
    tester,
  ) async {
    await open(tester);
    expect((client.adminItemsApi as _Admin).asked, [ImageType.primary]);
    final cells = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.excludeSemantics &&
          widget.properties.selected != null,
    );
    expect(cells, findsNWidgets(4), reason: 'the original and three offers');

    await tester.tap(cells.at(2));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      ArtworkChoices.instance.of('film', ImageType.primary),
      'https://pictures.example/primary-1.jpg',
    );

    await tester.tap(cells.first);
    await tester.pump(const Duration(milliseconds: 400));
    expect(ArtworkChoices.instance.of('film', ImageType.primary), isNull);
  });

  testWidgets('sharing with everyone is only offered to an admin', (
    tester,
  ) async {
    final l10n = lookupAppLocalizations(const Locale('ar'));
    await ArtworkChoices.instance.pick(
      'film',
      ImageType.primary,
      'https://pictures.example/primary-1.jpg',
    );
    await open(tester, language: 'ar');
    expect(find.text(l10n.artworkForEveryone), findsNothing);
    users.admin = true;
    await tester.pumpWidget(const SizedBox());
    await open(tester, language: 'ar');
    expect(find.text(l10n.artworkForEveryone), findsOneWidget);
  });

  testWidgets('says so when the sources do not answer', (tester) async {
    (client.adminItemsApi as _Admin).fails = true;
    await open(tester);
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.artworkLoadFailed), findsOneWidget);
    expect(find.text(l10n.retry), findsOneWidget);
  });
}
