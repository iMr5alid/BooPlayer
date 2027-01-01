import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/playback/playback_info_sections.dart';
import 'package:moonfin/ui/screens/playback/playback_ended_by_server.dart';
import 'package:moonfin/ui/widgets/playback/playback_trouble.dart';
import 'package:moonfin/ui/widgets/playback/stream_badge.dart';
import 'package:playback_core/playback_core.dart';

/// What the player says about the stream, about a long wait and about a video
/// that doesn't play.
void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Locale locale = const Locale('ar'),
    Size size = const Size(852, 393),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Material(child: child),
      ),
    );
    await tester.pump();
  }

  const video = {
    'Type': 'Video',
    'Index': 0,
    'Codec': 'hevc',
    'Width': 3840,
    'Height': 2160,
    'BitRate': 80000000,
    'VideoRange': 'HDR',
    'VideoRangeType': 'HDR10',
  };

  const audio = {
    'Type': 'Audio',
    'Index': 1,
    'Codec': 'eac3',
    'Profile': 'Dolby Digital Plus + Dolby Atmos',
    'Channels': 6,
  };

  StreamBadgeInfo? info(
    AppLocalizations l10n,
    StreamPlayMethod method, {
    String url = 'https://server/video',
    List<String> reasons = const [],
  }) => StreamBadgeInfo.fromSections(
    buildPlaybackInfoSections(
      l10n: l10n,
      resolution: StreamResolutionResult(
        streamUrl: url,
        mediaSourceId: '1',
        playMethod: method,
        mediaStreams: const [video, audio],
        sourceBitrate: 84000000,
        transcodingReasons: reasons,
      ),
      mediaStreams: const [video, audio],
      audioStreamIndex: 1,
    ),
    l10n,
  );

  for (final locale in const [Locale('en'), Locale('ar')]) {
    test('the badge follows the information panel in $locale', () async {
      final l10n = await AppLocalizations.delegate.load(locale);

      final direct = info(l10n, StreamPlayMethod.directPlay)!;
      expect(direct.method, StreamPlayMethod.directPlay);
      expect(direct.facts.first, '4K');
      expect(direct.facts, contains('84.0 Mbps'));
      expect(direct.why, isEmpty);
      expect(direct.marks, ['4K', 'HDR10', 'ATMOS']);

      final converted = info(
        l10n,
        StreamPlayMethod.transcode,
        url: 'https://server/video.m3u8?VideoCodec=h264&VideoBitrate=9000000',
        reasons: ['VideoCodecNotSupported', 'AudioCodecNotSupported'],
      )!;
      expect(converted.method, StreamPlayMethod.transcode);
      expect(converted.why, hasLength(2));
      // Short facts only. The brackets are for the panel.
      expect(converted.facts.join(), isNot(contains('(')));
    });
  }

  test('no badge before the way it plays is known', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('ar'));
    expect(
      StreamBadgeInfo.fromSections(
        buildPlaybackInfoSections(
          l10n: l10n,
          resolution: null,
          mediaStreams: const [video],
        ),
        l10n,
      ),
      isNull,
    );
  });

  testWidgets('the badge gives the reason and opens the details', (
    tester,
  ) async {
    var opened = 0;
    await pump(
      tester,
      Center(
        child: StreamBadge(
          info: const StreamBadgeInfo(
            method: StreamPlayMethod.transcode,
            marks: ['4K', 'HDR10', '5.1'],
            why: ['الصوت غير مدعوم'],
          ),
          onTap: () => opened++,
        ),
      ),
    );
    for (final mark in ['4K', 'HDR10', '5.1']) {
      expect(find.text(mark), findsOneWidget);
    }
    expect(find.text('الصوت غير مدعوم'), findsOneWidget);
    await tester.tap(find.byType(StreamBadge));
    expect(opened, 1);
  });

  testWidgets('on a television the badge is larger and out of reach', (
    tester,
  ) async {
    const info = StreamBadgeInfo(
      method: StreamPlayMethod.directPlay,
      marks: ['4K', 'DV', 'ATMOS'],
    );
    await pump(
      tester,
      const Center(child: StreamBadge(info: info, onTap: null, scale: 1.5)),
    );
    expect(tester.widget<Text>(find.text('ATMOS')).style?.fontSize, 16.5);
    expect(
      find.descendant(
        of: find.byType(StreamBadge),
        matching: find.byType(Focus),
      ),
      findsNothing,
      reason: 'a remote has to pass it by',
    );
  });

  testWidgets('the offer names both rates and does what it says', (
    tester,
  ) async {
    final taps = <String>[];
    await pump(
      tester,
      StallOfferStrip(
        mbps: 60,
        currentMbps: 84,
        onLower: () => taps.add('lower'),
        onKeep: () => taps.add('keep'),
      ),
      locale: const Locale('en'),
    );
    expect(find.textContaining('84 Mbps'), findsOneWidget);
    await tester.tap(find.text('Lower to 60 Mbps'));
    await tester.tap(find.text('Keep as is'));
    expect(taps, ['lower', 'keep']);
  });

  testWidgets('the offer fits a phone held upright', (tester) async {
    await pump(
      tester,
      Align(
        alignment: Alignment.bottomCenter,
        child: StallOfferStrip(
          mbps: 60,
          currentMbps: 84,
          onLower: () {},
          onKeep: () {},
        ),
      ),
      size: const Size(360, 780),
    );
    expect(tester.takeException(), isNull);
    // The words line up with the text above them.
    final l10n = await AppLocalizations.delegate.load(const Locale('ar'));
    expect(
      tester
          .getTopRight(find.textContaining(l10n.bitrateValueMbps(60)))
          .dx,
      tester.getTopRight(find.text(l10n.playerStallTitle)).dx,
    );
  });

  testWidgets('a video that fails leaves a reason and ways on', (
    tester,
  ) async {
    final taps = <String>[];
    await pump(
      tester,
      PlaybackTroubleView(
        reason: 'سبب واضح',
        detail: 'Decoder failed: OMX.video',
        onRetry: () => taps.add('retry'),
        onBack: () => taps.add('back'),
        other: (label: 'أقل', onTap: () => taps.add('other')),
      ),
    );
    final l10n = await AppLocalizations.delegate.load(const Locale('ar'));
    expect(find.text('سبب واضح'), findsOneWidget);
    expect(find.text('Decoder failed: OMX.video'), findsOneWidget);
    await tester.tap(find.text(l10n.tryAgain));
    await tester.tap(find.text('أقل'));
    await tester.tap(find.text(l10n.back));
    expect(taps, ['retry', 'other', 'back']);
  });

  testWidgets('every failure has words, and none shows an address', (
    tester,
  ) async {
    late BuildContext context;
    await pump(
      tester,
      Builder(
        builder: (inner) {
          context = inner;
          return const SizedBox();
        },
      ),
    );
    final l10n = AppLocalizations.of(context);
    ({String reason, String? detail}) read(String? error) => playbackTrouble(
      context,
      PlaybackBringupState(phase: PlaybackBringupPhase.failed, error: error),
    );

    expect(read('mediaNotReady').reason, l10n.playerTroubleNothingCame);
    expect(read(unsupportedVideoError).reason, l10n.playbackVideoUnsupported);
    expect(read('HTTP 403').reason, l10n.playerTroubleServerRefused);
    for (final empty in [null, '', 'Playback failed.']) {
      expect(read(empty).reason, l10n.playerTroubleGeneric);
      expect(read(empty).detail, isNull);
    }
    final odd = read(
      'Source error at https://home.example/videos/1?api_key=secret code 7',
    );
    expect(odd.reason, l10n.playerTroubleGeneric);
    expect(odd.detail, contains('code 7'));
    expect(odd.detail, isNot(contains('secret')));
  });

  testWidgets('a lowered picture is said, with the reason', (tester) async {
    await pump(
      tester,
      Stack(
        children: [
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: LoweredPictureStrip(
              reason: 'لا يدعم هذا الجهاز عرض Dolby Vision',
            ),
          ),
        ],
      ),
      size: const Size(360, 640),
    );
    expect(find.text('خُفّضت الجودة لتناسب هذا الجهاز'), findsOneWidget);
    expect(find.textContaining('Dolby Vision'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
