import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/arabic_art.dart';
import 'package:moonfin/booplayer/arabic_art_check.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/screens/settings/arabic_art_check_screen.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

DioException _refusal(int? status) {
  final options = RequestOptions(path: 'https://media.example/Items');
  return DioException(
    requestOptions: options,
    type: status == null
        ? DioExceptionType.connectionTimeout
        : DioExceptionType.badResponse,
    response: status == null
        ? null
        : Response(requestOptions: options, statusCode: status),
  );
}

class _Items extends Fake implements ItemsApi {
  List<String> names = ['Heat', 'Alien'];
  Object? error;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #getItems) {
      return super.noSuchMethod(invocation);
    }
    return Future<Map<String, dynamic>>(() {
      if (error case final error?) throw error;
      return {
        'Items': [
          for (final name in names) {'Id': name.toLowerCase(), 'Name': name},
        ],
      };
    });
  }
}

class _Sources extends Fake implements AdminItemsApi {
  final Map<String, List<String>> languages = {};
  Object? error;

  @override
  Future<Map<String, dynamic>> getRemoteImages(
    String itemId, {
    required ImageType imageType,
    int? startIndex,
    int? limit,
    String? providerName,
    bool? includeAllLanguages,
  }) async {
    expect(imageType, ImageType.primary);
    expect(includeAllLanguages, isTrue);
    if (error case final error?) throw error;
    final found = languages[itemId] ?? const [];
    return {
      'Providers': ['TheMovieDb'],
      'Images': [
        for (var i = 0; i < found.length; i++)
          {
            'ProviderName': 'TheMovieDb',
            'Language': found[i],
            'Url': 'https://image.tmdb.org/t/p/original/$itemId-$i.jpg',
            'Width': 1000,
            'Height': 1500,
          },
      ],
    };
  }
}

void main() {
  late _Items items;
  late _Sources sources;
  late List<String> fetched;
  int? picture;

  ArabicArtCheck check() => ArabicArtCheck(
    items: items,
    pictures: sources,
    fetch: (url) async {
      fetched.add(url);
      return picture;
    },
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ArabicArt.instance.reset();
    items = _Items();
    sources = _Sources();
    fetched = [];
    picture = 200;
  });
  tearDown(ArabicArt.instance.reset);

  test('says it works when a poster can be fetched', () async {
    sources.languages['heat'] = ['en', 'ar', 'ar'];
    sources.languages['alien'] = ['en'];
    final report = await check().run();
    expect(report.verdict, ArabicArtVerdict.working);
    expect(report.withArabic, 1);
    expect(report.answers.first.arabic, 2);
    expect(report.answers.first.pictures, 3);
    expect(fetched, hasLength(1));
  });

  test('tells a blocked picture from a missing one', () async {
    sources.languages['heat'] = ['ar'];
    picture = 403;
    expect((await check().run()).verdict, ArabicArtVerdict.pictureBlocked);

    sources.languages['heat'] = ['en', ''];
    expect((await check().run()).verdict, ArabicArtVerdict.noneInArabic);

    sources.languages.clear();
    expect((await check().run()).verdict, ArabicArtVerdict.noPictures);
  });

  test('tells a refusal from a server that is away', () async {
    sources.error = _refusal(403);
    expect((await check().run()).verdict, ArabicArtVerdict.refused);
    sources.error = _refusal(null);
    expect((await check().run()).verdict, ArabicArtVerdict.unreachable);
    items.error = _refusal(null);
    expect((await check().run()).verdict, ArabicArtVerdict.unreachable);
    items
      ..error = null
      ..names = [];
    expect((await check().run()).verdict, ArabicArtVerdict.noTitles);
  });

  test('the copied result holds no address', () async {
    sources.languages['heat'] = ['ar'];
    final working = (await check().run()).toText(server: 'Emby 4.9');
    sources.error = _refusal(401);
    final refused = (await check().run()).toText(server: 'Emby 4.9');
    for (final text in [working, refused]) {
      expect(text, contains('Heat'));
      expect(text, isNot(contains('http')));
      expect(text, isNot(contains('media.example')));
    }
    expect(refused, contains('401'));
  });

  testWidgets('the page runs it and shows each title', (tester) async {
    sources.languages['heat'] = ['en', 'ar'];
    final l10n = lookupAppLocalizations(const Locale('ar'));
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ArabicArtCheckScreen(check: check()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.arabicArtCheckStart));
    await tester.pumpAndSettle();
    expect(find.text(l10n.arabicArtCheckWorking(1, 2)), findsOneWidget);
    expect(find.text(l10n.arabicArtCheckOff), findsOneWidget);
    expect(find.text('Heat'), findsOneWidget);
    expect(find.text(l10n.arabicArtCheckLine(1, 2)), findsOneWidget);
    expect(find.text(l10n.arabicArtCheckCopy), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });
}
