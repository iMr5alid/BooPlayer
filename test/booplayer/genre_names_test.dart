import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/genre_names.dart';

void main() {
  test('a genre reads in the language of the app', () {
    expect(genreWords('Action', 'ar'), 'أكشن');
    expect(genreWords('Science Fiction', 'ar'), 'خيال علمي');
    expect(genreWords('Music', 'ar'), 'موسيقى');
    expect(genreWords('خيال علمي', 'en'), 'Sci-Fi');
  });

  test('two in one are both read', () {
    expect(genreWords('Action & Adventure', 'ar'), 'أكشن ومغامرات');
    expect(genreWords('War & Politics', 'ar'), 'حرب وسياسة');
  });

  test('one in that language already, or not known, keeps its name', () {
    expect(genreWords('دراما', 'ar'), 'دراما');
    expect(genreWords('Drama', 'en'), 'Drama');
    expect(genreWords('Comédie', 'fr'), 'Comédie');
    expect(genreWords('Giallo', 'ar'), 'Giallo');
    expect(genreWords('Giallo & Horror', 'ar'), 'Giallo & Horror');
  });
}
