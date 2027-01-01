import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/playback/hdr_stream_capability.dart';

/// The Apple TV is told how the screen has to be before the film's stream is
/// known. A wrong answer costs a second change of the screen, so anything the
/// server's fields leave open has to come back as no answer.
void main() {
  Map<String, Object>? picture(Map<String, dynamic> stream) =>
      HdrStreamCapability.expectedPicture({
        'Type': 'Video',
        'Codec': 'hevc',
        'RealFrameRate': 23.976024,
        ...stream,
      });

  test('names the plain formats, in either server\'s words', () {
    for (final (fields, format) in [
      ({'VideoRange': 'SDR'}, 'sdr'),
      ({'VideoRange': 'HDR 10', 'ExtendedVideoType': 'Hdr10'}, 'hdr10'),
      ({'VideoRange': 'HDR 10+', 'ExtendedVideoType': 'Hdr10Plus'}, 'hdr10'),
      ({'VideoRange': 'HLG', 'ExtendedVideoType': 'HyperLogGamma'}, 'hlg'),
      ({'VideoRangeType': 'HDR10Plus'}, 'hdr10'),
    ]) {
      expect(picture(fields), {'format': format, 'frameRate': 23.976024});
    }
  });

  test('names Dolby Vision with its profile and the picture under it', () {
    Map<String, Object>? emby(String subType) => picture({
      'VideoRange': 'DolbyVision',
      'ExtendedVideoType': 'DolbyVision',
      'ExtendedVideoSubType': subType,
    });
    expect(emby('DoviProfile81'), {
      'format': 'dolbyVision',
      'frameRate': 23.976024,
      'dvProfile': 8,
      'dvCompatibility': 1,
    });
    expect(emby('DoviProfile76')?['dvProfile'], 7);
    expect(emby('DoviProfile50')?['dvProfile'], 5);
    expect(
      picture({
        'VideoRangeType': 'DOVIWithHDR10',
        'DvProfile': 8,
        'DvBlSignalCompatibilityId': 1,
      })?['dvCompatibility'],
      1,
    );
  });

  test('stays silent where the server leaves it open', () {
    expect(picture({}), isNull, reason: 'no range at all');
    expect(picture({'VideoRange': 'HDR'}), isNull, reason: 'which HDR?');
    expect(
      picture({'VideoRange': 'DolbyVision'}),
      isNull,
      reason: 'which Dolby Vision?',
    );
    expect(
      picture({'VideoRangeType': 'DOVIWithHDR10', 'DvProfile': 8}),
      isNull,
      reason: 'which base layer?',
    );
    expect(
      picture({
        'Codec': 'av1',
        'VideoRangeType': 'DOVIWithHDR10',
        'DvProfile': 10,
        'DvBlSignalCompatibilityId': 1,
      }),
      isNull,
      reason: 'shown by its base layer on some devices',
    );
    expect(picture({'VideoRange': 'SDR', 'IsInterlaced': true}), isNull);
    expect(picture({'VideoRange': 'SDR', 'RealFrameRate': null}), isNull);
  });
}
