import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/di/modules/playback_module.dart';
import 'package:moonfin/l10n/app_localizations_ar.dart';
import 'package:moonfin/playback/playback_info_sections.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:playback_core/playback_core.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The file itself plays wherever the device can show it. What can't be shown
/// is converted, and the viewer hears why.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = AppLocalizationsAr();

  StreamResolutionResult film(
    String subType, {
    StreamPlayMethod method = StreamPlayMethod.directPlay,
    List<String> reasons = const [],
    int? bitrate,
  }) => StreamResolutionResult(
    streamUrl: 'http://server/stream.mkv',
    mediaSourceId: 'source-1',
    playMethod: method,
    container: 'mkv',
    sourceBitrate: bitrate,
    transcodingReasons: reasons,
    mediaStreams: [
      {
        'Type': 'Video',
        'Codec': 'hevc',
        'Width': 3840,
        'Height': 2160,
        'ExtendedVideoType': subType.isEmpty ? 'Hdr10' : 'DolbyVision',
        'ExtendedVideoSubType': subType.isEmpty ? 'Hdr10' : subType,
        'VideoRange': subType.isEmpty ? 'HDR 10' : 'DolbyVision',
      },
    ],
  );

  late UserPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues(const {
      'playback_engine_preference': 'mpv',
    });
    final store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);
    GetIt.instance.registerSingleton<UserPreferences>(prefs);
    AppScope.current = const AppScope.embyPlayer();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    PlatformDetection.setTvMode(true);
  });

  tearDown(() async {
    await GetIt.instance.reset();
    AppScope.current = const AppScope.everything();
    debugDefaultTargetPlatformOverride = null;
    PlatformDetection.setTvMode(false);
    PlatformDetection.setDisplayHdrTypes(null);
    PlatformDetection.setMediaCodecCapabilities(null);
  });

  test('Android plays on Media3, whatever was picked before', () {
    expect(
      prefs.get(UserPreferences.playbackEnginePreference),
      PlaybackEnginePreference.media3,
    );
  });

  test('a picture under the Dolby Vision plays on any screen', () {
    for (final screen in [
      <String>[],
      ['HDR10'],
      ['DOLBY_VISION'],
    ]) {
      PlatformDetection.setDisplayHdrTypes(screen);
      for (final subType in ['', 'DoviProfile76', 'DoviProfile81']) {
        expect(
          dolbyVisionTranscodeReason(film(subType), prefs),
          isNull,
          reason: '$subType on $screen',
        );
      }
    }
  });

  test('Dolby Vision alone needs a Dolby Vision screen', () {
    PlatformDetection.setDisplayHdrTypes(['HDR10']);
    expect(
      dolbyVisionTranscodeReason(film('DoviProfile50'), prefs),
      'displayLacksDolbyVision',
    );
    PlatformDetection.setDisplayHdrTypes(['HDR10', 'DOLBY_VISION']);
    expect(dolbyVisionTranscodeReason(film('DoviProfile50'), prefs), isNull);
  });

  group('what the viewer is told', () {
    String? told(
      StreamResolutionResult film, {
      String? clientReason,
      int? limit,
    }) => loweredPictureReason(
      l10n,
      resolution: film,
      clientReason: clientReason,
      qualityLimitMbps: limit,
    );

    test('nothing while the picture is the one in the file', () {
      expect(told(film('')), isNull);
      for (final reason in [
        'AudioCodecNotSupported',
        'ContainerNotSupported',
      ]) {
        expect(
          told(film('', method: StreamPlayMethod.transcode, reasons: [reason])),
          isNull,
        );
      }
    });

    test('what the screen lacks', () {
      final converted = film(
        'DoviProfile50',
        method: StreamPlayMethod.transcode,
      );
      expect(
        told(converted, clientReason: 'displayLacksDolbyVision'),
        contains('Dolby Vision'),
      );
      expect(
        told(
          film(
            '',
            method: StreamPlayMethod.transcode,
            reasons: ['AudioCodecNotSupported', 'VideoRangeTypeNotSupported'],
          ),
        ),
        contains('HDR10'),
      );
    });

    test('what the device lacks', () {
      expect(
        told(
          film(
            '',
            method: StreamPlayMethod.transcode,
            reasons: ['VideoResolutionNotSupported'],
          ),
        ),
        contains('4K'),
      );
    });

    test('what it lacks is named, for the page on a TV', () {
      List<String>? names(StreamResolutionResult film, {String? client}) =>
          unsupportedFeatures(l10n, resolution: film, clientReason: client)
              ?.names;
      StreamResolutionResult converted(List<String> reasons, [String sub = '']) =>
          film(sub, method: StreamPlayMethod.transcode, reasons: reasons);

      expect(
        names(
          converted(const [], 'DoviProfile50'),
          client: 'displayLacksDolbyVision',
        ),
        [contains('Dolby Vision')],
      );
      expect(
        names(
          converted(['VideoCodecNotSupported', 'VideoResolutionNotSupported']),
        ),
        ['HEVC', '4K'],
      );
      // The picture comes as it is, so there's nothing to stop for.
      expect(names(converted(['AudioCodecNotSupported'])), isNull);
      expect(names(converted(['ContainerBitrateExceedsLimit'])), isNull);
      expect(names(film('')), isNull);
    });

    test('nothing about a limit they set themselves', () {
      expect(
        told(
          film(
            '',
            method: StreamPlayMethod.transcode,
            reasons: ['VideoBitrateNotSupported'],
          ),
          limit: 20,
        ),
        isNull,
      );
    });
  });
}
