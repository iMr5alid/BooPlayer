import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/utils/quality_marks.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/amber/amber_cards.dart';
import 'package:moonfin/ui/widgets/amber/amber_quality.dart';
import 'package:server_core/server_core.dart';

class _MockImageApi extends Mock implements ImageApi {}

void main() {
  AggregatedItem film(List<String>? marks) => AggregatedItem(
    id: 'film',
    serverId: 'server-1',
    rawData: {
      'Id': 'film',
      'Name': 'Film',
      'Type': 'Movie',
      'RunTimeTicks': 72000000000,
      'UserData': {'PlaybackPositionTicks': 9000000000},
      cardQualityKey: ?marks,
    },
  );

  Future<void> show(WidgetTester tester, Widget card) => tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Center(child: SizedBox(width: 284, height: 210, child: card)),
      ),
    ),
  );

  for (final (place, card) in [
    (
      'a phone',
      (AggregatedItem item, ImageApi art) =>
          AmberResumeCard(item: item, imageApi: art) as Widget,
    ),
    (
      'a TV',
      (AggregatedItem item, ImageApi art) =>
          AmberTvResumeCard(item: item, imageApi: art) as Widget,
    ),
  ]) {
    testWidgets('on $place the card says what the title is in, in its corner', (
      tester,
    ) async {
      final art = _MockImageApi();
      await show(tester, card(film(['4K', 'Dolby Vision']), art));
      expect(find.text('4K'), findsOneWidget);
      expect(find.text('Vision'), findsOneWidget);
      final whole = tester.getRect(
        find.byWidgetPredicate(
          (w) => w is AmberResumeCard || w is AmberTvResumeCard,
        ),
      );
      final marks = tester.getRect(find.byType(AmberQuality));
      expect(whole.right - marks.right, lessThan(16));
      expect(marks.top - whole.top, lessThan(16));
    });

    testWidgets('on $place a card with nothing to say stays plain', (
      tester,
    ) async {
      await show(tester, card(film(null), _MockImageApi()));
      expect(find.byType(AmberQuality), findsNothing);
    });
  }
}
