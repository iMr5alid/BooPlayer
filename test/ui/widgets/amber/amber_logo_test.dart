import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/ui/widgets/amber/amber_logo.dart';

void main() {
  testWidgets('a title whose logo fails goes by its name', (tester) async {
    late VoidCallback fail;
    Future<void> show(String? logo) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.rtl,
        child: AmberLogoOr(
          logo: logo,
          mark: (logo, failed) {
            fail = failed;
            return Text('logo $logo');
          },
          name: const Text('name'),
        ),
      ),
    );

    await show('a');
    expect(find.text('logo a'), findsOneWidget);
    expect(find.text('name'), findsNothing);

    fail();
    tester.binding.scheduleFrame();
    await tester.pump();
    await tester.pump();
    expect(find.text('name'), findsOneWidget);

    // Another logo gets its own chance.
    await show('b');
    expect(find.text('logo b'), findsOneWidget);
    await show(null);
    expect(find.text('name'), findsOneWidget);
  });
}
