import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/amber/amber_cards.dart';

AggregatedItem _item({int? year, Duration? runtime}) => AggregatedItem(
  id: 'a',
  serverId: 's',
  rawData: {
    'Name': 'A title',
    'Type': 'Movie',
    'OfficialRating': 'PG-13',
    'CommunityRating': 7.1,
    if (year != null) 'ProductionYear': year,
    if (runtime != null) 'RunTimeTicks': runtime.inMicroseconds * 10,
  },
);

/// Without the marks that keep a length in one piece.
String? _plain(String? text) =>
    text?.replaceAll(RegExp('[\u2066-\u2069\u200e\u200f]'), '');

void main() {
  const long = Duration(hours: 1, minutes: 36);

  test('a library poster has its year and length in the language', () async {
    final ar = await AppLocalizations.delegate.load(const Locale('ar'));
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final item = _item(year: 2015, runtime: long);
    expect(_plain(amberLibraryCaption(ar, item)), '2015 · 1 س 36 د');
    expect(_plain(amberLibraryCaption(en, item)), '2015 · 1h 36m');
  });

  test('a length of nothing is left out', () async {
    final ar = await AppLocalizations.delegate.load(const Locale('ar'));
    expect(
      amberLibraryCaption(ar, _item(year: 2017, runtime: Duration.zero)),
      '2017',
    );
    expect(_plain(amberLibraryCaption(ar, _item(runtime: long))), '1 س 36 د');
    expect(amberLibraryCaption(ar, _item()), isNull);
  });
}
