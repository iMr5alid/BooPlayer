import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/home_layout.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final layout = HomeLayout.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await layout.reset();
  });

  test('starts with everything but what is somewhere else too', () {
    expect(layout.order, HomeSection.values);
    expect(layout.shows(HomeSection.myList), isFalse, reason: 'a button');
    expect(layout.shows(HomeSection.libraries), isFalse);
    expect(layout.shows(HomeSection.libraryRows), isFalse);
    expect(layout.visible, hasLength(HomeSection.values.length - 3));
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

  test('a TV has the list of the viewer among the rows', () async {
    PlatformDetection.setTvMode(true);
    addTearDown(() => PlatformDetection.setTvMode(false));
    await layout.reset();
    expect(layout.shows(HomeSection.myList), isTrue);
  });

  test('the newest films and shows stand third and sixth', () {
    expect(layout.visible.indexOf(HomeSection.newMovies), 2);
    expect(layout.visible.indexOf(HomeSection.newSeries), 5);
  });

  test('what was added is two rows where there was one', () async {
    Future<void> load(List<String> order, List<String> shown) async {
      SharedPreferences.setMockInitialValues({
        'boo_home_layout_v1': jsonEncode({'order': order, 'shown': shown}),
      });
      await layout.load();
    }

    await load(['added', 'resume', 'genre'], ['added', 'resume', 'genre']);
    expect(layout.order.first, HomeSection.newMovies);
    expect(
      layout.order.indexOf(HomeSection.newSeries),
      layout.order.indexOf(HomeSection.genre) + 1,
    );
    expect(layout.shows(HomeSection.newMovies), isTrue);
    expect(layout.shows(HomeSection.newSeries), isTrue);
    expect(layout.order.toSet(), hasLength(HomeSection.values.length));

    await load(['added', 'resume'], ['resume']);
    expect(layout.shows(HomeSection.newMovies), isFalse);
    expect(layout.shows(HomeSection.newSeries), isFalse, reason: 'hidden');
  });

  test('something unreadable leaves the usual order', () async {
    SharedPreferences.setMockInitialValues({'boo_home_layout_v1': '{'});
    await layout.load();
    expect(layout.order, HomeSection.values);
  });
}
