import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/orbit_sky.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/screens/amber/amber_orbit.dart';
import 'package:server_core/server_core.dart';

class _Images extends Fake implements ImageApi {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      'https://media.example/${invocation.positionalArguments.first}';
}

AggregatedItem _film(int n, {bool seen = false}) => AggregatedItem(
  id: 'm$n',
  serverId: 's',
  rawData: {
    'Id': 'm$n',
    'Name': 'Film $n',
    'Type': 'Movie',
    'ProductionYear': 2000 + n,
    'ImageTags': {'Primary': 'p'},
    'UserData': {'Played': seen},
  },
);

void main() {
  Future<AppLocalizations> pump(
    WidgetTester tester,
    Future<List<AggregatedItem>> Function(int count) load, {
    Size size = const Size(390, 844),
    double textScale = 1,
    bool still = false,
    Future<ui.Image?> Function(String url)? picture,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: still,
          ),
          child: child!,
        ),
        home: AmberOrbit(
          load: load,
          imageApi: _Images(),
          picture: picture ?? (_) async => null,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    return lookupAppLocalizations(const Locale('ar'));
  }

  testWidgets('the arrows walk through the titles and come round', (
    tester,
  ) async {
    final l10n = await pump(
      tester,
      (_) async => [for (var n = 0; n < 3; n++) _film(n)],
    );
    expect(find.text('Film 0'), findsOneWidget);
    await tester.tap(find.byTooltip(l10n.orbitNext));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Film 1'), findsOneWidget);
    await tester.tap(find.byTooltip(l10n.orbitPrevious));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip(l10n.orbitPrevious));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Film 2'), findsOneWidget);
  });

  for (final still in [false, true]) {
    testWidgets('shuffle brings another title at once, still: $still', (
      tester,
    ) async {
      final l10n = await pump(
        tester,
        (_) async => [_film(0), _film(1)],
        still: still,
      );
      await tester.tap(find.byTooltip(l10n.orbitShuffle));
      await tester.pump();
      expect(find.text('Film 1'), findsOneWidget);
      await tester.tap(find.byTooltip(l10n.orbitShuffle));
      await tester.pump();
      expect(find.text('Film 0'), findsOneWidget);
      // Leaving in the middle of it leaves nothing running.
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a drag moves on by how far it went, to where one reads', (
    tester,
  ) async {
    await pump(tester, (_) async => [for (var n = 0; n < 45; n++) _film(n)]);
    // In Arabic the next one comes from the left.
    await tester.dragFrom(const Offset(80, 700), const Offset(120, 10));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Film 1'), findsOneWidget);
    await tester.dragFrom(const Offset(60, 700), const Offset(290, 10));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Film 4'), findsOneWidget);
    await tester.dragFrom(const Offset(300, 700), const Offset(-120, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Film 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap brings that poster to the middle', (tester) async {
    await pump(
      tester,
      (_) async => [for (var n = 0; n < 45; n++) _film(n)],
      still: true,
    );
    // The same sky the page lays out on this screen.
    const sky = OrbitSky(Rect.fromLTWH(0, 844 - 799.5, 390, 799.5));
    const point = Offset(60, 520);
    final n = sky.at(point, OrbitSky.start)!;
    await tester.tapAt(point);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Film $n'), findsOneWidget);
  });

  testWidgets('only what was not seen, when asked for', (tester) async {
    final l10n = await pump(
      tester,
      (_) async => [for (var n = 0; n < 6; n++) _film(n, seen: n != 4)],
    );
    await tester.tap(find.text(l10n.orbitNotSeen));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Film 4'), findsOneWidget);
    await tester.tap(find.byTooltip(l10n.orbitNext));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Film 4'), findsOneWidget);
    await tester.tap(find.text(l10n.orbitNotSeen));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byTooltip(l10n.orbitNext));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Film 5'), findsOneWidget);
  });

  testWidgets('a color brings its posters, and looks further for more', (
    tester,
  ) async {
    Future<ui.Image> plain(Color color) async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawPaint(Paint()..color = color);
      return recorder.endRecording().toImage(20, 30);
    }

    // Every fourth poster is red and the rest are blue.
    var asked = 0;
    var next = 0;
    late AppLocalizations l10n;
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 60));
      }
    }

    l10n = await pump(
      tester,
      (count) async {
        asked++;
        return [for (var i = 0; i < 12; i++) _film(next++)];
      },
      picture: (url) {
        final n = int.parse(url.split('/m').last);
        return plain(
          n % 4 == 3 ? const Color(0xFFD8201C) : const Color(0xFF2050D8),
        );
      },
    );
    await settle();
    expect(asked, 1);
    expect(find.text('Film 0'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(l10n.orbitColorRed));
    await settle();
    expect(find.text('Film 3'), findsOneWidget);
    expect(asked, greaterThan(1));
    await tester.tap(find.byTooltip(l10n.orbitNext));
    await settle();
    expect(find.text('Film 7'), findsOneWidget);

    // The blue ones it met on the way weren't forgotten.
    await tester.tap(find.bySemanticsLabel(l10n.orbitColorBlue));
    await settle();
    expect(find.text('Film 7'), findsNothing);

    // A color nothing has brings everything back.
    await tester.tap(find.bySemanticsLabel(l10n.orbitColorGreen));
    for (
      var i = 0;
      i < 40 && find.text(l10n.orbitNoColor).evaluate().isEmpty;
      i++
    ) {
      await settle();
    }
    expect(find.text(l10n.orbitNoColor), findsOneWidget);

    // Back to all of them ends the search.
    await tester.tap(find.bySemanticsLabel(l10n.orbitEveryColor));
    await settle();
    final before = asked;
    await settle();
    expect(asked, before);
  });

  testWidgets('a color picked before the posters are read is waited for', (
    tester,
  ) async {
    final ready = Completer<void>();
    final l10n = await pump(
      tester,
      // A small library: asked again, it has nothing more.
      (_) async => [for (var n = 0; n < 5; n++) _film(n)],
      picture: (url) async {
        await ready.future;
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawPaint(
          Paint()
            ..color = url.endsWith('m3')
                ? const Color(0xFFD8201C)
                : const Color(0xFF2050D8),
        );
        return recorder.endRecording().toImage(20, 30);
      },
    );
    await tester.tap(find.bySemanticsLabel(l10n.orbitColorRed));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(l10n.orbitNoColor), findsNothing);
    ready.complete();
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(find.text('Film 3'), findsOneWidget);
    expect(find.text(l10n.orbitNoColor), findsNothing);
  });

  testWidgets('an empty library and a dead line each say so', (tester) async {
    var l10n = await pump(tester, (_) async => []);
    expect(find.text(l10n.orbitEmpty), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    var fails = true;
    l10n = await pump(tester, (_) async {
      if (fails) throw Exception('offline');
      return [_film(0)];
    });
    expect(find.text(l10n.failedToLoad), findsOneWidget);
    fails = false;
    await tester.tap(find.text(l10n.retry));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Film 0'), findsOneWidget);
  });

  for (final size in const [Size(320, 568), Size(844, 390), Size(1024, 768)]) {
    testWidgets('fits $size with large text', (tester) async {
      await pump(
        tester,
        (_) async => [for (var n = 0; n < 9; n++) _film(n)],
        size: size,
        textScale: 1.5,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
