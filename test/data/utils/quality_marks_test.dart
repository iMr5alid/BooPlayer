import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/utils/quality_marks.dart';

void main() {
  Map<String, dynamic> video(int width, int height, [String range = 'None']) =>
      {
        'Type': 'Video',
        'Width': width,
        'Height': height,
        'ExtendedVideoType': range,
      };

  test('keeps what a card shows of each title and drops the streams', () {
    final response = withCardQuality({
      'Items': [
        {
          'Id': 'uhd',
          'MediaStreams': [
            video(3840, 1608, 'DolbyVision'),
            {'Type': 'Audio', 'Channels': 8},
            for (var i = 0; i < 30; i++) {'Type': 'Subtitle', 'Index': i},
          ],
        },
        {
          'Id': 'hd',
          'MediaStreams': [video(1920, 1080)],
        },
        {
          'Id': 'sound',
          'MediaStreams': [
            {'Type': 'Audio', 'Channels': 2},
          ],
        },
        {'Id': 'unsaid'},
      ],
    });
    expect(response['Items'], [
      {
        'Id': 'uhd',
        cardQualityKey: ['4K', 'Dolby Vision'],
      },
      {
        'Id': 'hd',
        cardQualityKey: ['FHD'],
      },
      {'Id': 'sound'},
      {'Id': 'unsaid'},
    ]);
  });

  test('leaves the maps that came in as they were', () {
    final kept = {
      'MediaStreams': [video(1920, 1080)],
    };
    withCardQuality({
      'Items': [kept],
    });
    expect(kept['MediaStreams'], hasLength(1));
  });

  test('takes an answer with nothing in it', () {
    expect(withCardQuality({'Items': const []}), {'Items': const []});
    expect(withCardQuality({}), isEmpty);
  });
}
