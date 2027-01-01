import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/arabic_art.dart';
import 'package:moonfin/booplayer/artwork_choices.dart';
import 'package:moonfin/booplayer/work_titles.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/ui/widgets/amber/amber_cards.dart';
import 'package:server_core/server_core.dart';
import 'package:server_emby/server_emby.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Sources extends Fake implements AdminItemsApi {
  final Map<String, List<(String, String)>> posters = {};
  final Map<String, List<(String, String)>> logos = {};

  /// The titles whose posters were asked for, and whose logos.
  final List<String> asked = [];
  final List<String> askedLogos = [];
  int together = 0;
  int most = 0;
  bool fails = false;

  @override
  Future<Map<String, dynamic>> getRemoteImages(
    String itemId, {
    required ImageType imageType,
    int? startIndex,
    int? limit,
    String? providerName,
    bool? includeAllLanguages,
  }) async {
    expect(includeAllLanguages, isTrue);
    final logo = imageType == ImageType.logo;
    if (!logo) expect(imageType, ImageType.primary);
    (logo ? askedLogos : asked).add(itemId);
    most = most < ++together ? together : most;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    together--;
    if (fails) throw Exception('offline');
    return {
      'Images': [
        for (final (language, name)
            in (logo ? logos : posters)[itemId] ?? const [])
          {
            'ProviderName': 'TheMovieDb',
            'Language': language,
            'Url':
                'https://image.tmdb.org/t/p/original/$name.${logo ? 'png' : 'jpg'}',
            'Width': logo ? 1500 : 1000,
            'Height': logo ? 500 : 1500,
          },
      ],
    };
  }
}

/// Posters and logos in Arabic, along with the names.
void main() {
  final art = ArabicArt.instance;
  final choices = ArtworkChoices.instance;
  final titles = WorkTitles.instance;
  final api = EmbyImageApi(() => 'https://media.example');
  late _Sources sources;
  var redraws = 0;

  AggregatedItem item(
    String id, {
    String type = 'Movie',
    Map<String, dynamic> more = const {},
  }) => AggregatedItem(
    id: id,
    serverId: 's',
    rawData: {
      'Id': id,
      'Name': 'Name $id',
      'Type': type,
      'ImageTags': const {'Primary': 'tag'},
      ...more,
    },
  );

  /// What a card does: reads the name, then works out its picture.
  String? draw(AggregatedItem item) {
    item.name;
    item.seriesName;
    return amberPosterUrl(item, api);
  }

  Future<void> settle() async {
    while (art.busy) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    choices.reset();
    art.reset();
    titles.reset();
    sources = _Sources()
      ..posters['film'] = [('en', 'plain'), ('ar', 'arabic'), ('ar', 'second')]
      ..posters['show'] = [('ar', 'show-arabic')]
      ..posters['other'] = [('en', 'plain')];
    redraws = 0;
    await choices.load();
    titles.active = true;
    art
      ..serverOf = ((_) => sources)
      ..onFound = () {
        redraws++;
      };
    await titles.setArabic(true);
    redraws = 0;
  });

  tearDown(() {
    art.reset();
    titles.reset();
    choices.reset();
  });

  test('the first Arabic poster stands in once it is found', () async {
    expect(draw(item('film')), startsWith('https://media.example'));
    await settle();
    expect(redraws, 1);
    expect(draw(item('film')), 'https://image.tmdb.org/t/p/w500/arabic.jpg');
    expect(sources.asked, ['film']);
  });

  test('a title without one keeps its own, and is asked about once', () async {
    draw(item('other'));
    await settle();
    expect(draw(item('other')), startsWith('https://media.example'));
    await settle();
    expect(sources.asked, ['other']);
    expect(redraws, 0);
  });

  test('an episode gets its show\'s', () async {
    final episode = item(
      'episode',
      type: 'Episode',
      more: const {
        'SeriesId': 'show',
        'SeriesName': 'Show',
        'SeriesPrimaryImageTag': 'tag',
      },
    );
    draw(episode);
    await settle();
    expect(draw(episode), 'https://image.tmdb.org/t/p/w500/show-arabic.jpg');
    expect(sources.asked, ['show']);
  });

  test('only films and shows are looked for', () async {
    for (final type in ['Person', 'BoxSet', 'CollectionFolder', 'Audio']) {
      draw(item('a-$type', type: type));
    }
    await settle();
    expect(sources.asked, isEmpty);
  });

  test('a picture drawn before its name is read is found as well', () async {
    amberPosterUrl(item('film'), api);
    item('film').name;
    await settle();
    expect(draw(item('film')), contains('arabic.jpg'));
  });

  test('a few at a time, the last drawn first', () async {
    for (var i = 0; i < 12; i++) {
      draw(item('film-$i'));
    }
    await settle();
    expect(sources.asked, hasLength(12));
    expect(sources.asked.first, 'film-11');
    expect(sources.most, lessThanOrEqualTo(3));
  });

  test('what was found is kept, and nothing is asked twice', () async {
    draw(item('film'));
    draw(item('other'));
    await settle();
    art.reset();
    await art.load();
    art
      ..serverOf = ((_) => sources)
      ..on = true;
    draw(item('film'));
    await settle();
    expect(draw(item('film')), contains('arabic.jpg'));
    draw(item('other'));
    await settle();
    expect(sources.asked, hasLength(2));
  });

  // Emby says "no pictures" when it couldn't reach its sources, too.
  test('an answer without any picture is not kept', () async {
    draw(item('film-1'));
    await settle();
    draw(item('film-1'));
    await settle();
    expect(sources.asked, ['film-1']);

    sources.posters['film-1'] = [('ar', 'late')];
    art.reset();
    await art.load();
    art
      ..serverOf = ((_) => sources)
      ..on = true;
    draw(item('film-1'));
    await settle();
    expect(draw(item('film-1')), contains('late.jpg'));
  });

  test('a server that does not answer is left alone for a while', () async {
    sources.fails = true;
    for (var i = 0; i < 12; i++) {
      draw(item('film-$i'));
    }
    await settle();
    expect(sources.asked.length, lessThan(7));
    final asked = sources.asked.length;
    draw(item('film'));
    await settle();
    expect(sources.asked, hasLength(asked));
  });

  test('off with the switch', () async {
    draw(item('film'));
    await settle();
    await titles.setArabic(false);
    expect(redraws, 2);
    expect(draw(item('film')), startsWith('https://media.example'));
    expect(draw(item('other')), startsWith('https://media.example'));
    await settle();
    expect(sources.asked, ['film']);
  });

  test('a poster picked by hand wins, and so does the server\'s own', () async {
    draw(item('film'));
    await settle();
    const mine = 'https://image.tmdb.org/t/p/original/mine.jpg';
    await choices.pick('film', ImageType.primary, mine);
    expect(draw(item('film')), contains('mine.jpg'));
    expect(choices.isPicked('film', ImageType.primary), isTrue);

    await choices.pick('film', ImageType.primary, null);
    expect(draw(item('film')), startsWith('https://media.example'));
    expect(choices.of('film', ImageType.primary), isNull);
    expect(choices.isPicked('film', ImageType.primary), isFalse);

    choices.reset();
    await choices.load();
    expect(draw(item('film')), startsWith('https://media.example'));
  });

  group('a logo', () {
    /// What the top of Home and a title's page do.
    String? logo(AggregatedItem item) {
      item.name;
      item.seriesName;
      return amberLogoUrl(item, api);
    }

    const withLogo = {
      'ImageTags': {'Primary': 'tag', 'Logo': 'logo'},
    };
    setUp(() {
      sources
        ..logos['film'] = [('en', 'plain'), ('ar', 'arabic')]
        ..logos['show'] = [('ar', 'show-arabic')]
        ..logos['other'] = [('en', 'plain')];
    });

    test('in Arabic stands in once it is found', () async {
      final film = item('film', more: withLogo);
      expect(logo(film), startsWith('https://media.example'));
      await settle();
      expect(redraws, 1);
      // Larger than the widths kept for a logo.
      expect(logo(film), 'https://image.tmdb.org/t/p/original/arabic.png');
      expect(
        api.getLogoImageUrl('film', maxWidth: 400),
        'https://image.tmdb.org/t/p/w500/arabic.png',
      );
      expect(sources.askedLogos, ['film']);
      // The poster is looked for by itself, when it's drawn.
      expect(sources.asked, isEmpty);
    });

    test('is shown even where the server has none', () async {
      expect(logo(item('film')), isNull);
      await settle();
      expect(logo(item('film')), contains('arabic.png'));
    });

    test('that is not in Arabic leaves the server\'s', () async {
      final other = item('other', more: withLogo);
      logo(other);
      await settle();
      expect(logo(other), startsWith('https://media.example'));
      await settle();
      expect(sources.askedLogos, ['other']);
      expect(redraws, 0);
    });

    test('of a show is its episodes\' as well', () async {
      final episode = item(
        'episode',
        type: 'Episode',
        more: const {
          'SeriesId': 'show',
          'SeriesName': 'Show',
          'ParentLogoItemId': 'show',
          'ParentLogoImageTag': 'logo',
        },
      );
      logo(episode);
      await settle();
      expect(logo(episode), contains('show-arabic.png'));
      expect(sources.askedLogos, ['show']);
    });

    test('is kept beside the poster, not in its place', () async {
      final film = item('film', more: withLogo);
      draw(film);
      logo(film);
      await settle();
      art.reset();
      await art.load();
      art
        ..serverOf = ((_) => sources)
        ..on = true;
      film.name;
      expect(draw(film), contains('arabic.jpg'));
      expect(logo(film), contains('arabic.png'));
      expect(sources.asked, ['film']);
      expect(sources.askedLogos, ['film']);
    });

    test('can go back to the server\'s own', () async {
      final film = item('film', more: withLogo);
      draw(film);
      logo(film);
      await settle();
      await choices.pick('film', ImageType.logo, null);
      expect(logo(film), startsWith('https://media.example'));
      expect(draw(film), contains('arabic.jpg'));
    });
  });

  test('the page shows what was picked last', () async {
    const url = 'https://image.tmdb.org/t/p/original/mine.jpg';
    expect(choices.pickedLast('film'), isNull);
    await choices.pick('film', ImageType.backdrop, url);
    expect(choices.pickedLast('film'), ImageType.backdrop);
    await choices.pick('film', ImageType.primary, url);
    expect(choices.pickedLast('film'), ImageType.primary);
    await choices.pick('film', ImageType.backdrop, '$url?2');
    expect(choices.pickedLast('film'), ImageType.backdrop);
    await choices.pick('film', ImageType.backdrop, null);
    expect(choices.pickedLast('film'), ImageType.primary);
  });
}
