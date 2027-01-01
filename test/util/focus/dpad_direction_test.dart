import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/util/focus/dpad_keys.dart';

void main() {
  const left = LogicalKeyboardKey.arrowLeft;
  const right = LogicalKeyboardKey.arrowRight;

  Future<BuildContext> pageIn(WidgetTester tester, TextDirection way) async {
    await tester.pumpWidget(
      Directionality(textDirection: way, child: const SizedBox()),
    );
    return tester.element(find.byType(SizedBox));
  }

  testWidgets('right goes on along a line in English', (tester) async {
    final page = await pageIn(tester, TextDirection.ltr);
    expect(right.isOnwardKey(page), isTrue);
    expect(left.isBackwardKey(page), isTrue);
    expect(left.isOnwardKey(page) || right.isBackwardKey(page), isFalse);
  });

  testWidgets('left goes on along a line in Arabic', (tester) async {
    final page = await pageIn(tester, TextDirection.rtl);
    expect(left.isOnwardKey(page), isTrue);
    expect(right.isBackwardKey(page), isTrue);
    expect(right.isOnwardKey(page) || left.isBackwardKey(page), isFalse);
  });
}
