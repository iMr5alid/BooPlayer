import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/navigation/destinations.dart';
import 'package:moonfin/ui/widgets/bottom_nav/own_bar.dart';
import 'package:moonfin/ui/widgets/bottom_nav/split_bar.dart';
import 'package:moonfin/ui/widgets/navigation_layout.dart';
import 'package:server_core/server_core.dart' show AppScope;

import '../ui/widgets/bottom_nav/bottom_nav_fakes.dart';

Widget _page() => ListView(
  children: [
    for (var i = 0; i < 80; i++) SizedBox(height: 60, child: Text('row $i')),
  ],
);

void main() {
  late UserPreferences prefs;

  setUp(() async {
    AppScope.current = const AppScope.embyPlayer();
    prefs = (await setUpBottomNav(style: BottomNavbarStyle.dock)).prefs;
  });
  tearDown(() async {
    await tearDownBottomNav();
    AppScope.current = const AppScope.everything();
  });

  OwnBarView bar(WidgetTester tester) =>
      tester.widget<OwnBarView>(find.byType(OwnBarView));
  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets('holds Home, Libraries and Explore, and Search by itself', (
    tester,
  ) async {
    usePhoneView(tester);
    await tester.pumpWidget(bottomNavApp(child: _page()));
    await tester.pumpAndSettle();
    expect(bar(tester).tabs, OwnBarTab.values);
    for (final label in [l10n.home, l10n.libraries, l10n.exploreTitle]) {
      expect(find.text(label), findsOneWidget);
    }
    // The viewer and the settings are at the top of Home.
    expect(find.text(l10n.navYou), findsNothing);
    expect(find.text(l10n.settings), findsNothing);
    expect(
      tester.getCenter(find.bySemanticsLabel(l10n.search)).dx,
      greaterThan(tester.getCenter(find.text(l10n.exploreTitle)).dx),
    );
  });

  testWidgets('is the bar there is, whatever was picked before', (
    tester,
  ) async {
    usePhoneView(tester);
    await prefs.set(UserPreferences.navbarPosition, NavbarPosition.left);
    await prefs.set(UserPreferences.bottomNavbarStyle, BottomNavbarStyle.split);
    await prefs.set(UserPreferences.bottomNavbarTabs, 'favorites');
    expect(NavigationLayout.usesBottomNavbar, isTrue);
    await tester.pumpWidget(bottomNavApp(child: _page()));
    await tester.pumpAndSettle();
    expect(find.byType(OwnBarView), findsOneWidget);
    expect(find.byType(SplitBarView), findsNothing);
    expect(bar(tester).tabs, OwnBarTab.values);
  });

  testWidgets('leaves while the page goes down and is back on the way up', (
    tester,
  ) async {
    usePhoneView(tester);
    await tester.pumpWidget(bottomNavApp(child: _page()));
    await tester.pumpAndSettle();
    final screen =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    double top() => tester.getTopLeft(find.text(l10n.home)).dy;
    expect(bar(tester).hidden, isFalse);
    expect(top(), lessThan(screen));

    await tester.drag(find.text('row 5'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(bar(tester).hidden, isTrue);
    expect(top(), greaterThan(screen));

    await tester.drag(find.text('row 8'), const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(bar(tester).hidden, isFalse);
    expect(top(), lessThan(screen));
  });

  testWidgets('stays for someone who finds their way by voice', (tester) async {
    usePhoneView(tester);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(tester.view)
            .copyWith(accessibleNavigation: true),
        child: bottomNavApp(child: _page()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.text('row 5'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(bar(tester).hidden, isFalse);
  });

  test('each place knows its own screens', () {
    expect(OwnBarTab.home.isAt(Destinations.home), isTrue);
    expect(OwnBarTab.libraries.isAt('/library/5'), isTrue);
    expect(OwnBarTab.explore.isAt(Destinations.search), isTrue);
    for (final tab in OwnBarTab.values) {
      expect(tab.isAt(Destinations.find), isFalse);
      expect(tab.isAt(Destinations.me), isFalse);
    }
  });
}
