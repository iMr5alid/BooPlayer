import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/services/other_copy.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/screens/detail/amber/amber_subtitle_line.dart';
import 'package:moonfin/ui/screens/detail/amber/amber_version.dart';
import 'package:moonfin/ui/widgets/amber/amber_quality.dart';

Map<String, dynamic> _video({String? range, String? extended}) => {
  'Type': 'Video',
  'Width': 3840,
  'Height': 1600,
  'VideoRange': ?range,
  'ExtendedVideoType': ?extended,
};

void main() {
  Future<AppLocalizations> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Center(child: child)),
      ),
    );
    return AppLocalizations.of(tester.element(find.byWidget(child)));
  }

  group('The quality', () {
    test('names the picture, its range and its sound', () {
      expect(
        amberQualityOf(
          resolution: '4K',
          video: _video(extended: 'DolbyVision'),
          audio: {'DisplayTitle': 'English TrueHD Atmos 7.1', 'Channels': 8},
        ),
        ['4K', 'Dolby Vision', 'Dolby Atmos'],
      );
      expect(
        amberQualityOf(
          resolution: '4K',
          video: _video(range: 'HDR 10'),
          audio: {'Codec': 'eac3', 'Channels': 6},
        ),
        ['4K', 'HDR10', '5.1'],
      );
    });

    test('says nothing of what is plain', () {
      expect(
        amberQualityOf(
          resolution: '1080p',
          video: _video(range: 'SDR'),
          audio: {'Channels': 2},
        ),
        ['FHD'],
      );
      expect(amberQualityOf(resolution: '720p'), ['HD']);
      expect(amberQualityOf(resolution: '480p'), ['480p']);
      expect(amberQualityOf(resolution: null), isEmpty);
    });

    testWidgets('fits a phone in one line and is read out whole', (
      tester,
    ) async {
      await pump(
        tester,
        const AmberQuality(marks: ['4K', 'Dolby Vision', 'Dolby Atmos']),
      );
      expect(tester.getSize(find.byType(Wrap)).height, lessThan(24));
      expect(
        tester.getSemantics(find.byType(AmberQuality)).label,
        '4K, Dolby Vision, Dolby Atmos',
      );
      // Laid out left to right on an Arabic page too.
      expect(
        tester.getCenter(find.text('4K')).dx,
        lessThan(tester.getCenter(find.text('VISION')).dx),
      );
    });
  });

  group('The line under Play', () {
    var opened = 0;
    setUp(() => opened = 0);

    Widget line({
      Map<String, dynamic>? current,
      int count = 0,
      bool canDownload = false,
    }) => AmberSubtitleLine(
      current: current,
      count: count,
      canDownload: canDownload,
      onOpen: () => opened++,
    );

    testWidgets('names the subtitle that will be on', (tester) async {
      await pump(
        tester,
        line(current: {'Language': 'ara', 'DisplayTitle': 'x'}, count: 3),
      );
      expect(find.text('الترجمة: العربية'), findsOneWidget);
      await tester.tap(find.byType(AmberSubtitleLine));
      expect(opened, 1);
    });

    testWidgets('says how many there are when none will be', (tester) async {
      final l10n = await pump(tester, line(count: 3));
      expect(find.text(l10n.subtitlesHere(3)), findsOneWidget);
    });

    testWidgets('offers to fetch one where there is none', (tester) async {
      final l10n = await pump(tester, line(canDownload: true));
      expect(find.text(l10n.subtitleGet), findsOneWidget);
      await tester.tap(find.byType(AmberSubtitleLine));
      expect(opened, 1);
    });

    testWidgets('opens nothing where there is nothing', (tester) async {
      final l10n = await pump(tester, line());
      expect(find.text(l10n.subtitleNone), findsOneWidget);
      await tester.tap(find.byType(AmberSubtitleLine), warnIfMissed: false);
      expect(opened, 0);
    });
  });

  group('The qualities a title is there in', () {
    final picked = <String>[];
    final left = <String>[];
    late FocusNode way;
    setUp(() {
      picked.clear();
      left.clear();
      way = FocusNode();
    });
    tearDown(() => way.dispose());

    Widget line({int? current = 1}) => AmberVersions(
      versions: [
        for (final name in ['4K', 'FHD'])
          TitleVersion(
            item: AggregatedItem(id: name, serverId: 's', rawData: const {}),
            sourceId: name,
            name: name,
          ),
      ],
      current: current,
      centered: true,
      onPicked: (version) => picked.add(version.name),
      node: way,
      onUp: () => left.add('up'),
      onDown: () => left.add('down'),
    );

    testWidgets('mark the open one, which goes nowhere', (tester) async {
      final l10n = await pump(tester, line());
      expect(find.text(l10n.versionsHere), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tester.tap(find.text('FHD'));
      expect(picked, isEmpty);
      await tester.tap(find.text('4K'));
      expect(picked, ['4K']);
      await tester.pumpAndSettle();
    });

    testWidgets('are gone through with a remote', (tester) async {
      await pump(tester, line(current: 0));
      way.requestFocus();
      await tester.pump();
      // It comes in on the one that isn't open.
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      expect(picked, ['FHD']);
      // The open one is to the right of it in Arabic.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      expect(picked, ['FHD']);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(left, ['up', 'down']);
    });
  });
}
