import 'work_titles.dart';

/// Films that belong together, by IMDb id in the order they came out.
class FilmSeries {
  final String english;
  final String arabic;
  final String _films;

  const FilmSeries(this.english, this.arabic, this._films);

  List<String> get films => _films.split(' ');

  /// Goes by the same switch as the names of films.
  String get name => WorkTitles.instance.arabic ? arabic : english;

  /// Fewer films than this on a server aren't worth a card.
  static const fewest = 4;

  /// The ones people know, the best known first. The ids were matched against
  /// Wikidata and Cinemeta by name and year; a film that comes out later has to
  /// be added here.
  static const known = [
    FilmSeries(
      'Spider-Man',
      'سبايدر مان',
      'tt0145487 tt0316654 tt0413300 tt0948470 tt1872181 tt2250912 '
      'tt4633694 tt6320628 tt10872600 tt9362722 tt22084616',
    ),
    FilmSeries(
      'X-Men',
      'إكس من',
      'tt0120903 tt0290334 tt0376994 tt0458525 tt1270798 tt1430132 '
      'tt1877832 tt1431045 tt3385516 tt3315342 tt5463162 tt6565702 '
      'tt4682266 tt6263850',
    ),
    FilmSeries(
      'Marvel Cinematic Universe',
      'عالم مارفل السينمائي',
      'tt0371746 tt0800080 tt1228705 tt0800369 tt0458339 tt0848228 '
      'tt1300854 tt1981115 tt1843866 tt2015381 tt2395427 tt0478970 '
      'tt3498820 tt1211837 tt3896198 tt2250912 tt3501632 tt1825683 '
      'tt4154756 tt5095030 tt4154664 tt4154796 tt6320628 tt3480822 '
      'tt9376612 tt9032400 tt10872600 tt9419884 tt10648342 tt9114286 '
      'tt10954600 tt6791350 tt10676048 tt6263850 tt14513804 tt20969586 '
      'tt10676052 tt22084616 tt21357150',
    ),
    FilmSeries(
      'Avengers',
      'المنتقمون',
      'tt0848228 tt2395427 tt4154756 tt4154796 tt21357150',
    ),
    FilmSeries(
      'Batman',
      'باتمان',
      'tt0096895 tt0103776 tt0112462 tt0118688 tt0372784 tt0468569 '
      'tt1345836 tt2975590 tt4116284 tt1877830',
    ),
    FilmSeries(
      'Superman',
      'سوبرمان',
      'tt0078346 tt0081573 tt0086393 tt0094074 tt0348150 tt0770828 '
      'tt2975590 tt5950044',
    ),
    FilmSeries(
      'DC Extended Universe',
      'عالم دي سي السينمائي',
      'tt0770828 tt2975590 tt1386697 tt0451279 tt0974015 tt1477834 '
      'tt0448115 tt7713068 tt7126948 tt12361974 tt6334354 tt6443346 '
      'tt10151854 tt0439572 tt9362930 tt9663764',
    ),
    FilmSeries(
      'Harry Potter',
      'هاري بوتر',
      'tt0241527 tt0295297 tt0304141 tt0330373 tt0373889 tt0417741 '
      'tt0926084 tt1201607',
    ),
    FilmSeries(
      'Middle-earth',
      'سيد الخواتم والهوبيت',
      'tt0120737 tt0167261 tt0167260 tt0903624 tt1170358 tt2310332 '
      'tt14824600',
    ),
    FilmSeries(
      'Star Wars',
      'حرب النجوم',
      'tt0076759 tt0080684 tt0086190 tt0120915 tt0121765 tt0121766 '
      'tt2488496 tt3748528 tt2527336 tt3778644 tt2527338 tt30825738',
    ),
    FilmSeries(
      'Fast & Furious',
      'السريع والغاضب',
      'tt0232500 tt0322259 tt0463985 tt1013752 tt1596343 tt1905041 '
      'tt2820852 tt4630562 tt6806448 tt5433138 tt5433140',
    ),
    FilmSeries(
      'Mission: Impossible',
      'المهمة المستحيلة',
      'tt0117060 tt0120755 tt0317919 tt1229238 tt2381249 tt4912910 '
      'tt9603212 tt9603208',
    ),
    FilmSeries(
      'James Bond',
      'جيمس بوند',
      'tt0055928 tt0057076 tt0058150 tt0059800 tt0062512 tt0064757 '
      'tt0066995 tt0070328 tt0071807 tt0076752 tt0079574 tt0082398 '
      'tt0086034 tt0090264 tt0093428 tt0097742 tt0113189 tt0120347 '
      'tt0143145 tt0246460 tt0381061 tt0830515 tt1074638 tt2379713 '
      'tt2382320',
    ),
    FilmSeries(
      'John Wick',
      'جون ويك',
      'tt2911666 tt4425200 tt6146586 tt10366206 tt7181546',
    ),
    FilmSeries(
      'Jason Bourne',
      'جيسون بورن',
      'tt0258463 tt0372183 tt0440963 tt1194173 tt4196776',
    ),
    FilmSeries(
      'Pirates of the Caribbean',
      'قراصنة الكاريبي',
      'tt0325980 tt0383574 tt0449088 tt1298650 tt1790809',
    ),
    FilmSeries(
      'Jurassic Park',
      'الحديقة الجوراسية',
      'tt0107290 tt0119567 tt0163025 tt0369610 tt4881806 tt8041270 '
      'tt31036941',
    ),
    FilmSeries(
      'Transformers',
      'المتحولون',
      'tt0418279 tt1055369 tt1399103 tt2109248 tt3371366 tt4701182 '
      'tt5090568 tt8864596',
    ),
    FilmSeries(
      'Planet of the Apes',
      'كوكب القردة',
      'tt0063442 tt0065462 tt0067065 tt0068408 tt0069768 tt0133152 '
      'tt1318514 tt2103281 tt3450958 tt11389872',
    ),
    FilmSeries(
      'Terminator',
      'المدمر',
      'tt0088247 tt0103064 tt0181852 tt0438488 tt1340138 tt6450804',
    ),
    FilmSeries(
      'The Matrix',
      'ماتريكس',
      'tt0133093 tt0234215 tt0242653 tt10838180',
    ),
    FilmSeries(
      'Alien',
      'إيليان',
      'tt0078748 tt0090605 tt0103644 tt0118583 tt0370263 tt0758730 '
      'tt1446714 tt2316204 tt18412256',
    ),
    FilmSeries(
      'Predator',
      'بريديتور',
      'tt0093773 tt0100403 tt0370263 tt0758730 tt1424381 tt3829266 '
      'tt11866324 tt36463894 tt31227572',
    ),
    FilmSeries(
      'Star Trek',
      'ستار تريك',
      'tt0079945 tt0084726 tt0088170 tt0092007 tt0098382 tt0102975 '
      'tt0111280 tt0117731 tt0120844 tt0253754 tt0796366 tt1408101 '
      'tt2660888',
    ),
    FilmSeries(
      'Rocky and Creed',
      'روكي وكريد',
      'tt0075148 tt0079817 tt0084602 tt0089927 tt0100507 tt0479143 '
      'tt3076658 tt6343314 tt11145118',
    ),
    FilmSeries(
      'Rambo',
      'رامبو',
      'tt0083944 tt0089880 tt0095956 tt0462499 tt1206885',
    ),
    FilmSeries(
      'Die Hard',
      'داي هارد',
      'tt0095016 tt0099423 tt0112864 tt0337978 tt1606378',
    ),
    FilmSeries(
      'Indiana Jones',
      'إنديانا جونز',
      'tt0082971 tt0087469 tt0097576 tt0367882 tt1462764',
    ),
    FilmSeries(
      'Mad Max',
      'ماد ماكس',
      'tt0079501 tt0082694 tt0089530 tt1392190 tt12037194',
    ),
    FilmSeries(
      'The Hunger Games',
      'مباريات الجوع',
      'tt1392170 tt1951264 tt1951265 tt1951266 tt10545296 tt32558705',
    ),
    FilmSeries(
      'Twilight',
      'توايلايت',
      'tt1099212 tt1259571 tt1325004 tt1324999 tt1673434',
    ),
    FilmSeries(
      'MonsterVerse',
      'غودزيلا وكونغ',
      'tt0831387 tt3731562 tt3741700 tt5034838 tt14539740',
    ),
    FilmSeries(
      'Resident Evil',
      'ريزدنت إيفل',
      'tt0120804 tt0318627 tt0432021 tt1220634 tt1855325 tt2592614 '
      'tt6920084 tt35538033',
    ),
    FilmSeries(
      'Underworld',
      'أندروورلد',
      'tt0320691 tt0401855 tt0834001 tt1496025 tt3717252',
    ),
    FilmSeries(
      'The Mummy',
      'المومياء',
      'tt0120616 tt0209163 tt0277296 tt0859163 tt2345759',
    ),
    FilmSeries(
      'Men in Black',
      'رجال بملابس سوداء',
      'tt0119654 tt0120912 tt1409024 tt2283336',
    ),
    FilmSeries(
      'Bad Boys',
      'باد بويز',
      'tt0112442 tt0172156 tt1502397 tt4919268',
    ),
    FilmSeries(
      'Lethal Weapon',
      'السلاح القاتل',
      'tt0093409 tt0097733 tt0104714 tt0122151',
    ),
    FilmSeries(
      'The Expendables',
      'المرتزقة',
      'tt1320253 tt1764651 tt2333784 tt3291150',
    ),
    FilmSeries(
      'The Transporter',
      'ذا ترانسبورتر',
      'tt0293662 tt0388482 tt1129442 tt2938956',
    ),
    FilmSeries(
      "Ocean's",
      'عصابة أوشن',
      'tt0240772 tt0349903 tt0496806 tt5164214',
    ),
    FilmSeries(
      'Taxi',
      'تاكسي',
      'tt0152930 tt0183869 tt0295721 tt0804540 tt7238392',
    ),
    FilmSeries(
      'Ip Man',
      'إيب مان',
      'tt1220719 tt1386932 tt2888046 tt2076298',
    ),
    FilmSeries(
      'Jumanji',
      'جومانجي',
      'tt0113497 tt0406375 tt2283362 tt7975244 tt26735127',
    ),
    FilmSeries(
      'Ghostbusters',
      'صائدو الأشباح',
      'tt0087332 tt0097428 tt1289401 tt4513678 tt21235248',
    ),
    FilmSeries(
      'The Karate Kid',
      'فتى الكاراتيه',
      'tt0087538 tt0091326 tt0097647 tt0110657 tt1155076 tt1674782',
    ),
    FilmSeries(
      'Home Alone',
      'وحدي في المنزل',
      'tt0099785 tt0104431 tt0119303 tt0329200 tt2308733 tt11012066',
    ),
    FilmSeries(
      'American Pie',
      'أمريكان باي',
      'tt0163651 tt0252866 tt0328828 tt1605630',
    ),
    FilmSeries(
      'Scary Movie',
      'فيلم مرعب',
      'tt0175142 tt0257106 tt0306047 tt0362120 tt0795461 tt32093575',
    ),
    FilmSeries(
      'The Conjuring',
      'الشعوذة',
      'tt1457767 tt3322940 tt3065204 tt5140878 tt5814060 tt8350360 '
      'tt7069210 tt10160976 tt22898462',
    ),
    FilmSeries(
      'Saw',
      'سو',
      'tt0387564 tt0432348 tt0489270 tt0890870 tt1132626 tt1233227 '
      'tt1477076 tt3348730 tt10342730 tt21807222',
    ),
    FilmSeries(
      'Insidious',
      'إنسيديوس',
      'tt1591095 tt2226417 tt3195644 tt5726086 tt13405778',
    ),
    FilmSeries(
      'Final Destination',
      'الوجهة النهائية',
      'tt0195714 tt0309593 tt0414982 tt1144884 tt1622979 tt9619824',
    ),
    FilmSeries(
      'Scream',
      'سكريم',
      'tt0117571 tt0120082 tt0134084 tt1262416 tt11245972 tt17663992 '
      'tt27047903',
    ),
    FilmSeries(
      'Halloween',
      'هالوين',
      'tt0077651 tt0082495 tt0085636 tt0095271 tt0097474 tt0113253 '
      'tt0120694 tt0220506 tt0373883 tt1311067 tt1502407 tt10665338 '
      'tt10665342',
    ),
    FilmSeries(
      'The Purge',
      'ليلة التطهير',
      'tt2184339 tt2975578 tt4094724 tt6133466 tt10327252',
    ),
    FilmSeries(
      'Paranormal Activity',
      'نشاط خارق',
      'tt1179904 tt1536044 tt1778304 tt2109184 tt2473682 tt2473510 '
      'tt10515988',
    ),
    FilmSeries(
      'Evil Dead',
      'الموتى الأشرار',
      'tt0083907 tt0092991 tt0106308 tt1288558 tt13345606 tt31170389',
    ),
    FilmSeries(
      'Friday the 13th',
      'الجمعة الثالث عشر',
      'tt0080761 tt0082418 tt0083972 tt0087298 tt0089173 tt0091080 '
      'tt0095179 tt0097388 tt0107254 tt0211443 tt0329101 tt0758746',
    ),
    FilmSeries(
      'Chucky',
      'تشاكي',
      'tt0094862 tt0099253 tt0103956 tt0144120 tt0387575 tt2230358 '
      'tt3280262 tt8663516',
    ),
    FilmSeries(
      'Wrong Turn',
      'منعطف خاطئ',
      'tt0295700 tt0804555 tt1261978 tt1865567 tt2375779 tt3612032 '
      'tt9110170',
    ),
    FilmSeries(
      'Toy Story',
      'حكاية لعبة',
      'tt0114709 tt0120363 tt0435761 tt1979376 tt10298810 tt29355505',
    ),
    FilmSeries(
      'Shrek',
      'شريك',
      'tt0126029 tt0298148 tt0413267 tt0892791 tt0448694 tt3915174',
    ),
    FilmSeries(
      'Ice Age',
      'العصر الجليدي',
      'tt0268380 tt0438097 tt1080016 tt1667889 tt3416828 tt13634480',
    ),
    FilmSeries(
      'Despicable Me',
      'أنا الحقير والمينيونز',
      'tt1323594 tt1690953 tt2293640 tt3469046 tt5113044 tt7510222',
    ),
    FilmSeries(
      'Kung Fu Panda',
      'كونغ فو باندا',
      'tt0441773 tt1302011 tt2267968 tt21692408',
    ),
    FilmSeries(
      'Madagascar',
      'مدغشقر',
      'tt0351283 tt0479952 tt1277953 tt1911658',
    ),
    FilmSeries(
      'Hotel Transylvania',
      'فندق ترانسيلفانيا',
      'tt0837562 tt2510894 tt5220122 tt9848626',
    ),
    FilmSeries(
      'How to Train Your Dragon',
      'كيف تروض تنينك',
      'tt0892769 tt1646971 tt2386490 tt26743210',
    ),
    FilmSeries(
      'Alvin and the Chipmunks',
      'ألفين والسناجب',
      'tt0952640 tt1231580 tt1615918 tt2974918',
    ),
    FilmSeries(
      'Sonic the Hedgehog',
      'سونيك',
      'tt3794354 tt12412888 tt18259086 tt16744566',
    ),
    FilmSeries(
      'Teenage Mutant Ninja Turtles',
      'سلاحف النينجا',
      'tt0100758 tt0103060 tt0108308 tt0453556 tt1291150 tt3949660 '
      'tt8589698',
    ),
    FilmSeries(
      'YRF Spy Universe',
      'عالم الجواسيس',
      'tt2016894 tt5956100 tt7430722 tt12844910 tt18411490 tt27425164',
    ),
  ];
}
