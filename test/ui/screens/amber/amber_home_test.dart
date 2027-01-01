import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/ui/screens/amber/amber_genre_look.dart';
import 'package:moonfin/ui/widgets/amber/amber_cards.dart';

AggregatedItem _item(String id, {String type = 'Movie', Map<String, dynamic>? more}) =>
    AggregatedItem(
      id: id,
      serverId: 's',
      rawData: {
        'Type': type,
        'Name': id,
        'BackdropImageTags': ['b'],
        ...?more,
      },
    );

void main() {
  test('progress shows on films and episodes, never on a whole show', () {
    AggregatedItem watched(String type, double percent) => _item(
      'x',
      type: type,
      more: {
        'UserData': {'PlayedPercentage': percent},
      },
    );
    expect(amberProgress(watched('Movie', 40)), closeTo(0.4, 1e-9));
    expect(amberProgress(watched('Movie', 0)), isNull);
    expect(amberProgress(watched('Series', 40)), isNull);
  });

  test('genres find their icon in English and Arabic', () {
    expect(genreLook('Action'), genreLook('أكشن'));
    expect(genreLook('Science Fiction'), genreLook('خيال علمي'));
    // Not fantasy, whose Arabic name is part of it.
    expect(genreLook('خيال علمي'), isNot(genreLook('خيال')));
    expect(genreLook('Animation'), isNot(genreLook('Action')));
    expect(genreLook('Something else'), isNull);
  });
}
