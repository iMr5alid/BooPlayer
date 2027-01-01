import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/services/amber_catalog.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/amber/amber_tv_page.dart';
import 'package:moonfin/ui/widgets/amber/tv_banner.dart';
import 'package:moonfin/ui/widgets/amber/tv_rows.dart';
import 'package:moonfin/ui/widgets/focus/hub_focus_memory.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';
import 'package:moonfin/ui/widgets/overlay_sheet.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart' show AppScope;
import 'package:server_emby/server_emby.dart' show EmbyImageApi;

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
    HubFocusMemory.clearAll();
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

  Widget app(Widget child, {String language = 'ar'}) => MaterialApp(
    locale: Locale(language),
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

  testWidgets('past the last card is the whole list, and no menu there', (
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
    await press(tester, left);
    expect(menu, 0);
  });

  testWidgets('the menu is at the side the page reads from', (tester) async {
    await tester.pumpWidget(
      app(TvRowsPage(title: 'Page', rows: [_row('a', opened)])),
    );
    await tester.pumpAndSettle();
    await press(tester, right);
    expect(menu, 1);
    await tester.pumpWidget(const SizedBox());
    HubFocusMemory.clearAll();
    await tester.pumpWidget(
      app(
        TvRowsPage(title: 'Page', rows: [_row('b', opened)]),
        language: 'en',
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.text('b0')).dx,
      lessThan(tester.getCenter(find.text('b1')).dx),
    );
    await press(tester, left);
    expect(menu, 2);
  });

  TvRow growing(String id, {bool opens = false}) => TvRow(
    id: id,
    title: 'Row $id',
    cardWidth: 100,
    cardHeight: 180,
    artHeight: 150,
    most: 2,
    opens: opens
        ? (
            apiOf: (_) => EmbyImageApi(() => 'https://media.example'),
            whole: (item) async => WholeTitle(item, const ['4K']),
          )
        : null,
    entries: [
      for (var i = 0; i < 8; i++)
        opens
            ? AggregatedItem(
                id: '$id$i',
                serverId: 's',
                rawData: {
                  'Name': 'Title $i',
                  'Type': 'Movie',
                  'ProductionYear': 2020 + i,
                  'Overview': 'What $i is about',
                },
              )
            : '$id$i',
    ],
    card: (_, entry, index) => SizedBox.expand(
      key: ValueKey('card $id$index'),
      child: Text('$id$index'),
    ),
    onOpen: (entry) => opened.add(
      entry is AggregatedItem ? entry.id : '$entry',
    ),
  );

  testWidgets('the row the remote is on is the large one', (tester) async {
    await tester.pumpWidget(
      app(TvRowsPage(title: 'Page', rows: [growing('a'), growing('b')])),
    );
    await tester.pumpAndSettle();
    Size card(String id) => tester.getSize(find.byKey(ValueKey('card $id')));
    expect(card('a0').width, 200);
    expect(card('b0').width, 100);
    final first = tester.getTopRight(find.byKey(const ValueKey('card a0'))).dx;
    for (var i = 0; i < 3; i++) {
      await press(tester, left);
    }
    // The card the remote is on rests where the first one did.
    expect(
      tester.getTopRight(find.byKey(const ValueKey('card a3'))).dx,
      moreOrLessEquals(first, epsilon: 1),
    );
    await press(tester, down);
    expect(card('a3').width, 100);
    expect(card('b0').width, 200);
    await press(tester, enter);
    expect(opened, ['b0']);
    await press(tester, up);
    await press(tester, enter);
    expect(opened, ['b0', 'a3']);
    expect(
      tester.getTopRight(find.byKey(const ValueKey('card a3'))).dx,
      moreOrLessEquals(first, epsilon: 1),
    );
  });

  testWidgets('a press opens a card, and a second one goes to its page', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        TvRowsPage(
          title: 'Page',
          rows: [growing('a', opens: true), growing('b')],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('card a0'));
    final next = find.byKey(const ValueKey('card a1'));
    final before = tester.getRect(card);
    final beside = tester.getRect(next).right;
    await press(tester, enter);
    expect(opened, isEmpty);
    expect(find.byType(TvBanner), findsOneWidget);
    expect(find.text('What 0 is about'), findsOneWidget);
    // Its picture stays, and what opened lies to the left of it.
    expect(tester.getRect(card), before);
    final banner = tester.getRect(find.byType(TvBanner));
    expect(banner.left, lessThan(before.left - 300));
    expect(banner.height, moreOrLessEquals(300, epsilon: 1));
    expect(tester.getRect(next).right, lessThan(beside - 300));
    await press(tester, enter);
    expect(opened, ['a0']);

    // Moving on closes it.
    await press(tester, left);
    expect(find.byType(TvBanner), findsNothing);
    await press(tester, enter);
    expect(opened, ['a0']);
    expect(find.text('What 1 is about'), findsOneWidget);

    // So does Back, which goes nowhere then.
    expect(InlineBackInterceptor.handleBack(), isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(TvBanner), findsNothing);
    await press(tester, down);
    await press(tester, enter);
    expect(opened, ['a0', 'b0']);
  });

  testWidgets('cards around each other are gone through by where they are', (
    tester,
  ) async {
    TvSpot spot(String name, Rect at) => TvSpot(
      at: at,
      entry: name,
      child: Text(name),
      onOpen: () => opened.add(name),
    );
    await tester.pumpWidget(
      app(
        TvRowsPage(
          title: 'Page',
          rows: [
            TvRow.spots(
              id: 'block',
              title: 'Block',
              height: 200,
              spots: [
                spot('large', const Rect.fromLTWH(0, 0, 300, 200)),
                spot('top', const Rect.fromLTWH(310, 0, 140, 95)),
                spot('far', const Rect.fromLTWH(460, 0, 140, 95)),
                spot('low', const Rect.fromLTWH(310, 105, 140, 95)),
              ],
            ),
            _row('a', opened),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, enter);
    await press(tester, left);
    await press(tester, enter);
    await press(tester, down);
    await press(tester, enter);
    await press(tester, up);
    await press(tester, left);
    await press(tester, enter);
    await press(tester, down);
    await press(tester, enter);
    expect(opened, ['large', 'top', 'low', 'far', 'a0']);
    await press(tester, up);
    await press(tester, right);
    await press(tester, right);
    expect(menu, 0);
    await press(tester, right);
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
          alignment: Alignment.topRight,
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
    expect(tester.getTopRight(find.byType(TextButton)).dx, lessThan(750));
  });
}
