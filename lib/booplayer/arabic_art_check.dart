import 'dart:async';

import 'package:dio/dio.dart';
import 'package:server_core/server_core.dart';

import 'arabic_art.dart';
import 'artwork_choices.dart';

/// What stands between a library and its Arabic posters.
enum ArabicArtVerdict {
  /// The server has some to offer, and this device can fetch them.
  working,

  /// There are some, but this device can't fetch the picture itself.
  pictureBlocked,

  /// The sources answer, without one in Arabic.
  noneInArabic,

  /// The server answers, without a picture from any source.
  noPictures,

  /// The server doesn't let this account ask.
  refused,

  /// The server didn't answer.
  unreachable,

  /// Nothing in the library to ask about.
  noTitles,
}

/// What the server answered about one film or show.
class ArabicArtAnswer {
  final String name;

  /// How many posters there are in each language, `-` for no words on it.
  final Map<String, int> languages;
  final List<String> sources;

  /// Why there's no answer: a status, or the kind of failure. Never the
  /// address that was asked.
  final String? failure;
  final Duration took;

  const ArabicArtAnswer({
    required this.name,
    this.languages = const {},
    this.sources = const [],
    this.failure,
    required this.took,
  });

  int get arabic => languages['ar'] ?? 0;
  int get pictures => languages.values.fold(0, (sum, count) => sum + count);
}

class ArabicArtReport {
  final ArabicArtVerdict verdict;
  final List<ArabicArtAnswer> answers;

  /// Whether the switch for Arabic names is on.
  final bool on;

  /// What this device kept from before the check.
  final ({int found, int without}) kept;

  /// What came of fetching an Arabic poster, null if there was none.
  final String? picture;

  const ArabicArtReport({
    required this.verdict,
    required this.answers,
    required this.on,
    required this.kept,
    this.picture,
  });

  int get withArabic => answers.where((answer) => answer.arabic > 0).length;

  /// The report as it's copied. It holds no address, account or device name,
  /// so it can be sent to someone.
  String toText({required String server}) {
    final sources = {for (final answer in answers) ...answer.sources};
    return [
      'Arabic posters: ${verdict.name}',
      'switch ${on ? 'on' : 'off'} · $server',
      'kept: ${kept.found} found, ${kept.without} without',
      if (sources.isNotEmpty) 'sources: ${sources.join(', ')}',
      if (picture != null) 'picture: $picture',
      for (final answer in answers)
        '${answer.name}: ${_line(answer)} (${answer.took.inMilliseconds} ms)',
    ].join('\n');
  }

  static String _line(ArabicArtAnswer answer) {
    if (answer.failure case final failure?) return 'failed, $failure';
    if (answer.pictures == 0) return 'no pictures';
    final languages = answer.languages.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [for (final MapEntry(:key, :value) in languages) '$key $value']
        .join(', ');
  }
}

/// Asks the server about a few titles the way [ArabicArt] does, and says what
/// came back. It only reads.
class ArabicArtCheck {
  final ItemsApi items;
  final AdminItemsApi pictures;

  /// Fetches a picture and gives its status.
  final Future<int?> Function(String url) fetch;

  ArabicArtCheck({
    required this.items,
    required this.pictures,
    Future<int?> Function(String url)? fetch,
  }) : fetch = fetch ?? _fetch;

  static const titles = 8;

  static Future<int?> _fetch(String url) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        responseType: ResponseType.bytes,
      ),
    );
    try {
      return (await dio.get<List<int>>(url)).statusCode;
    } finally {
      dio.close();
    }
  }

  /// [onProgress] is told how many titles have been answered for.
  Future<ArabicArtReport> run({
    void Function(int done, int of)? onProgress,
  }) async {
    final art = ArabicArt.instance;
    final kept = art.kept;
    ArabicArtReport report(
      ArabicArtVerdict verdict, [
      List<ArabicArtAnswer> answers = const [],
      String? picture,
    ]) => ArabicArtReport(
      verdict: verdict,
      answers: answers,
      on: art.on,
      kept: kept,
      picture: picture,
    );

    final List<(String, String)> asked;
    final started = Stopwatch()..start();
    try {
      final response = await items.getItems(
        includeItemTypes: const ['Movie', 'Series'],
        recursive: true,
        sortBy: 'CommunityRating',
        sortOrder: 'Descending',
        limit: titles,
      );
      asked = [
        for (final item in response['Items'] as List? ?? const [])
          if (item is Map && item['Id'] != null)
            ('${item['Id']}', '${item['Name'] ?? item['Id']}'),
      ];
    } catch (error) {
      return report(_failed([_statusOf(error)]), [
        ArabicArtAnswer(
          name: 'library',
          failure: _why(error),
          took: started.elapsed,
        ),
      ]);
    }
    if (asked.isEmpty) return report(ArabicArtVerdict.noTitles);

    final answers = <ArabicArtAnswer>[];
    final statuses = <int?>[];
    String? poster;
    for (final (id, name) in asked) {
      onProgress?.call(answers.length, asked.length);
      final watch = Stopwatch()..start();
      try {
        final response = await pictures.getRemoteImages(
          id,
          imageType: ImageType.primary,
          includeAllLanguages: true,
        );
        final offers = ArtworkOffer.parse(
          response,
          ImageType.primary,
          language: 'ar',
        );
        final languages = <String, int>{};
        for (final offer in offers) {
          languages.update(
            offer.language ?? '-',
            (count) => count + 1,
            ifAbsent: () => 1,
          );
        }
        poster ??= ArabicArt.pick(offers, ImageType.primary);
        answers.add(
          ArabicArtAnswer(
            name: name,
            languages: languages,
            sources: [
              for (final source in response['Providers'] as List? ?? const [])
                '$source',
            ],
            took: watch.elapsed,
          ),
        );
      } catch (error) {
        statuses.add(_statusOf(error));
        answers.add(
          ArabicArtAnswer(
            name: name,
            failure: _why(error),
            took: watch.elapsed,
          ),
        );
      }
    }
    // What it was told before the check may be old.
    art.askAgain();

    if (poster != null) {
      String picture;
      var fetched = false;
      try {
        final status = await fetch(ArtworkChoices.sized(poster, 300));
        fetched = status == 200;
        picture = '$status';
      } catch (error) {
        picture = _why(error);
      }
      return report(
        fetched ? ArabicArtVerdict.working : ArabicArtVerdict.pictureBlocked,
        answers,
        picture,
      );
    }
    if (statuses.length == answers.length) {
      return report(_failed(statuses), answers);
    }
    return report(
      answers.any((answer) => answer.pictures > 0)
          ? ArabicArtVerdict.noneInArabic
          : ArabicArtVerdict.noPictures,
      answers,
    );
  }

  static ArabicArtVerdict _failed(List<int?> statuses) =>
      statuses.any((status) => status == 401 || status == 403)
      ? ArabicArtVerdict.refused
      : ArabicArtVerdict.unreachable;

  static int? _statusOf(Object error) =>
      error is DioException ? error.response?.statusCode : null;

  static String _why(Object error) => switch (error) {
    DioException(:final response?) => '${response.statusCode}',
    DioException(:final type) => type.name,
    _ => '${error.runtimeType}',
  };
}
