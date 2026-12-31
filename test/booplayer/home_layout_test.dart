import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/home_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final layout = HomeLayout.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await layout.reset();
  });

  test('starts with everything but the two that repeat the rest', () {
    expect(layout.order, HomeSection.values);
    expect(layout.shows(HomeSection.libraries), isFalse);
    expect(layout.shows(HomeSection.libraryRows), isFalse);
    expect(layout.visible, hasLength(HomeSection.values.length - 2));
  });

  test('keeps what was moved and hidden', () async {
    await layout.setShown(HomeSection.collections, false);
    await layout.move(0, 2);
    final order = layout.order;
    final stored = (await SharedPreferences.getInstance()).getString(
      'boo_home_layout_v1',
    )!;

    await layout.reset();
    expect(layout.order.first, HomeSection.resume);
    SharedPreferences.setMockInitialValues({'boo_home_layout_v1': stored});
    await layout.load();

    expect(layout.order, order);
    expect(layout.order.indexOf(HomeSection.resume), 2);
    expect(layout.shows(HomeSection.collections), isFalse);
  });

  test('a part added later turns up after the one it follows', () async {
    SharedPreferences.setMockInitialValues({
      'boo_home_layout_v1': jsonEncode({
        'order': ['topMovies', 'resume', 'aPartThatIsGone'],
        'shown': ['topMovies'],
      }),
    });
    await layout.load();

    expect(layout.order.toSet(), HomeSection.values.toSet());
    expect(layout.order.first, HomeSection.topMovies);
    expect(
      layout.order.indexOf(HomeSection.forYou),
      layout.order.indexOf(HomeSection.resume) + 1,
    );
    expect(layout.shows(HomeSection.resume), isFalse, reason: 'hidden before');
    expect(layout.shows(HomeSection.forYou), isTrue, reason: 'new');
    expect(layout.shows(HomeSection.libraries), isFalse);
  });

  test('something unreadable leaves the usual order', () async {
    SharedPreferences.setMockInitialValues({'boo_home_layout_v1': '{'});
    await layout.load();
    expect(layout.order, HomeSection.values);
  });
}
