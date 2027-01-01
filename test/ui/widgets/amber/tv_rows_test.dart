import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/amber/amber_tv_page.dart';
import 'package:moonfin/ui/widgets/amber/tv_rows.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart' show AppScope;

/// Rows of numbered cards, `a0`, `a1` and so on.
TvRow _row(String id, List<String> opened, {VoidCallback? onAll}) => TvRow(
  id: id,
  title: 'Row $id',
  cardWidth: 100,
  cardHeight: 180,
  artHeight: 150,
  entries: [for (var i = 0; i < 4; i++) '$id$i'],
  card: (_, entry, _) => Text('$entry'),
  onOpen: (entry) => opened.add('$entry'),
  onAll: onAll,
);

void main() {
  late List<String> opened;
  late FocusNode head;
  var menu = 0;

  setUp(() {
    AppScope.current = const AppScope.embyPlayer();
    PlatformDetection.setTvMode(true);
    opened = [];
    menu = 0;
    head = FocusNode(debugLabel: 'head');
    NavigationLayout.focusNavbarNotifier.value = () => menu++;
  });
  tearDown(() {
    head.dispose();
    NavigationLayout.focusNavbarNotifier.value = null;
    PlatformDetection.setTvMode(false);
    AppScope.current = const AppScope.everything();
  });

  Widget app(Widget child) => MaterialApp(
    locale: const Locale('ar'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  const left = LogicalKeyboardKey.arrowLeft;
  const right = LogicalKeyboardKey.arrowRight;
  const up = LogicalKeyboardKey.arrowUp;
  const down = LogicalKeyboardKey.arrowDown;
  const enter = LogicalKeyboardKey.enter;

  testWidgets('rows coming in on top take the remote until it is used', (
    tester,
  ) async {
    Widget page(List<String> ids) => app(
      TvRowsPage(title: 'Page', rows: [for (final id in ids) _row(id, opened)]),
    );
    await tester.pumpWidget(page(['c']));
    await tester.pumpAndSettle();
    await tester.pumpWidget(page(['b', 'c']));
    await tester.pumpAndSettle();
    await press(tester, enter);
    await tester.pumpWidget(page(['a', 'b', 'c']));
    await tester.pumpAndSettle();
    await press(tester, enter);
    expect(opened, ['b0', 'b0']);
  });

  testWidgets('the remote starts on the first card, on the right', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(TvRowsPage(title: 'Page', rows: [_row('a', opened)])),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.text('a0')).dx,
      greaterThan(tester.getCenter(find.text('a1')).dx),
    );
    await press(tester, enter);
    await press(tester, left);
    await press(tester, enter);
    await press(tester, right);
    await press(tester, enter);
    expect(opened, ['a0', 'a1', 'a0']);
    expect(menu, 0);
  });

  testWidgets('past the last card is the whole list, then the icons', (
    tester,
  ) async {
    var all = 0;
    await tester.pumpWidget(
      app(
        TvRowsPage(
          title: 'Page',
          rows: [_row('a', opened, onAll: () => all++)],
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await press(tester, left);
    }
    await press(tester, enter);
    expect(all, 1);
    expect(opened, isEmpty);
    expect(menu, 0);
    await press(tester, left);
    expect(menu, 1);
  });

  testWidgets('up and down go between the rows and what is over them', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        TvRowsPage(
          head: Focus(focusNode: head, child: const Text('head')),
          headHeight: 400,
          headFocus: head,
          rows: [for (final id in 'abcdef'.split('')) _row(id, opened)],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(head.hasFocus, isTrue);
    tester.state<TvRowsPageState>(find.byType(TvRowsPage)).goToRows();
    await tester.pumpAndSettle();
    await press(tester, enter);
    await press(tester, down);
    await press(tester, down);
    await press(tester, enter);
    expect(opened, ['a0', 'c0']);
    // The row it's on is near the top of the screen.
    expect(tester.getTopLeft(find.text('Row c')).dy, lessThan(120));
    await press(tester, up);
    await press(tester, up);
    await press(tester, up);
    expect(head.hasFocus, isTrue);
  });

  testWidgets('a title coming in over the rows keeps the remote on its row', (
    tester,
  ) async {
    Widget page(List<String> rows) => app(
      TvRowsPage(
        title: 'Page',
        rows: [for (final id in rows) _row(id, opened)],
      ),
    );
    await tester.pumpWidget(page(['b', 'c']));
    await tester.pumpAndSettle();
    await press(tester, down);
    await tester.pumpWidget(page(['a', 'b', 'c']));
    await tester.pumpAndSettle();
    await press(tester, enter);
    expect(opened, ['c0']);
  });

  testWidgets('a page made for touch gets the remote once it has something', (
    tester,
  ) async {
    Widget page(bool ready) => app(
      AmberTvPage(
        ready: ready,
        child: Align(
          alignment: Alignment.topLeft,
          child: ready
              ? TextButton(onPressed: () {}, child: const Text('first'))
              : const Text('…'),
        ),
      ),
    );
    await tester.pumpWidget(page(false));
    await tester.pumpAndSettle();
    await tester.pumpWidget(page(true));
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('first'))).hasPrimaryFocus,
      isTrue,
    );
    // Clear of the icons.
    expect(tester.getTopLeft(find.byType(TextButton)).dx, greaterThan(50));
  });
}
