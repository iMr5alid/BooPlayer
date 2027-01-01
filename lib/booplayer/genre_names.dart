import 'trending_titles.dart' show outsideGenre, TrendingList;

const _arabic = {
  'Sci-Fi': 'خيال علمي',
  'Reality-TV': 'تلفزيون الواقع',
  'Talk-Show': 'برامج حوارية',
  'Game-Show': 'مسابقات',
  'Animation': 'رسوم متحركة',
  'Documentary': 'وثائقي',
  'Action': 'أكشن',
  'Adventure': 'مغامرات',
  'Biography': 'سيرة ذاتية',
  'Comedy': 'كوميديا',
  'Crime': 'جريمة',
  'Family': 'عائلي',
  'Fantasy': 'فانتازيا',
  'History': 'تاريخي',
  'Horror': 'رعب',
  'Mystery': 'غموض',
  'Romance': 'رومانسي',
  'Sport': 'رياضة',
  'Thriller': 'إثارة',
  'War': 'حرب',
  'Western': 'غرب أمريكي',
  'Drama': 'دراما',
  'Music': 'موسيقى',
  'Politics': 'سياسة',
  'News': 'أخبار',
  'Soap': 'مسلسلات طويلة',
  'Short': 'أفلام قصيرة',
  'TV Movie': 'أفلام تلفزيونية',
};

/// The ones the outside lists don't have.
final _more = {
  RegExp(r'^music(al)?$|موسيق', caseSensitive: false): 'Music',
  RegExp('politic|سياس', caseSensitive: false): 'Politics',
  RegExp(r'^news$|أخبار', caseSensitive: false): 'News',
  RegExp(r'^soap$', caseSensitive: false): 'Soap',
  RegExp(r'^short$', caseSensitive: false): 'Short',
  RegExp(r'^tv.?movie$', caseSensitive: false): 'TV Movie',
};

final _arabicLetter = RegExp('[\u0621-\u064A]');
final _both = RegExp(r'\s*[&/]\s*');

/// A genre in the app's language, however the server files it: Arabic when
/// [locale] is, and English otherwise. One that isn't known keeps its name.
/// It's for reading only. The server is asked by its own name.
String genreWords(String name, String locale) {
  final arabic = locale.startsWith('ar');
  if (name.trim().isEmpty || arabic == _arabicLetter.hasMatch(name)) {
    return name;
  }
  // "Action & Adventure" and "Sci-Fi & Fantasy" are two at once.
  final words = [
    for (final part in name.split(_both))
      _more.entries.where((one) => one.key.hasMatch(part)).firstOrNull?.value ??
          outsideGenre(part, TrendingList.series),
  ];
  if (words.contains(null)) return name;
  return arabic
      ? words.map((word) => _arabic[word]).join(' و')
      : words.join(' & ');
}
