import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/artwork_choices.dart';
import 'package:server_core/server_core.dart';
import 'package:server_emby/server_emby.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pictures picked over the server's own.
void main() {
  final choices = ArtworkChoices.instance;
  final api = EmbyImageApi(() => 'https://media.example');
  const tmdb = 'https://image.tmdb.org/t/p/original/a.jpg';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    choices.reset();
    await choices.load();
  });

  test('a pick stands in for the server\'s picture, and only that one', () async {
    await choices.pick('one', ImageType.primary, tmdb);
    expect(
      api.getPrimaryImageUrl('one', maxWidth: 400),
      'https://image.tmdb.org/t/p/w500/a.jpg',
    );
    expect(api.getPrimaryImageUrl('one', maxWidth: 3000), tmdb);
    expect(api.getPrimaryImageUrl('two'), startsWith('https://media.example'));
    expect(api.getLogoImageUrl('one'), startsWith('https://media.example'));
    expect(
      PictureChoice.withoutPicks(() => api.getPrimaryImageUrl('one')),
      startsWith('https://media.example'),
    );
  });

  test('only the first background is replaced', () async {
    await choices.pick('one', ImageType.backdrop, tmdb);
    expect(api.getBackdropImageUrl('one'), tmdb);
    expect(
      api.getBackdropImageUrl('one', index: 1),
      startsWith('https://media.example'),
    );
  });

  test('picks last until they are undone', () async {
    await choices.pick('one', ImageType.primary, tmdb);
    choices.reset();
    await choices.load();
    expect(choices.of('one', ImageType.primary), tmdb);
    await choices.pick('one', ImageType.primary, null);
    choices.reset();
    await choices.load();
    expect(choices.of('one', ImageType.primary), isNull);
  });

  test('an address that is not a secure one is never kept', () async {
    for (final url in ['http://a.example/a.jpg', 'file:///a.jpg', 'junk', '']) {
      await choices.pick('one', ImageType.primary, url);
      expect(choices.of('one', ImageType.primary), isNull, reason: url);
    }
  });

  test('offers lead with the viewer\'s language and drop what can\'t be drawn', () {
    final offers = ArtworkOffer.parse(
      {
        'Images': [
          {'Url': 'https://a/fr.jpg', 'Language': 'fr'},
          {'Url': 'https://a/none.jpg'},
          {'Url': 'https://a/en1.jpg', 'Language': 'en', 'ProviderName': 'X'},
          {'Url': 'https://a/ar.jpg', 'Language': 'ar-SA'},
          {'Url': 'http://a/en2.jpg', 'Language': 'en'},
          {'Url': 'https://a/en1.jpg', 'Language': 'en'},
          {'Url': 'https://a/logo.svg', 'Language': 'ar'},
          {'Url': ''},
          {'Name': 'no address'},
        ],
      },
      ImageType.primary,
      language: 'ar',
    );
    expect(offers.map((offer) => offer.url), [
      'https://a/ar.jpg',
      'https://a/en1.jpg',
      'https://a/en2.jpg',
      'https://a/none.jpg',
      'https://a/fr.jpg',
    ]);
    expect(offers[1].source, 'X');
    expect(ArtworkOffer.parse(const {}, ImageType.logo, language: 'ar'), isEmpty);
  });
}
