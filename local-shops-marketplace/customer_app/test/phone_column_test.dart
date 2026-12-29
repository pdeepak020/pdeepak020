import 'package:flutter_test/flutter_test.dart';
import 'package:local_shops_marketplace/widgets/phone_column.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final (window, expected) in [
    (const Size(1920, 950), const Size(480, 950)),
    (const Size(1366, 650), const Size(480, 650)),
    (const Size(390, 844), const Size(390, 844)),
  ]) {
    testWidgets('a $window window shows the app at $expected', (tester) async {
      tester.view.physicalSize = window;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late Size seen;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => PhoneColumn(child: child!),
          home: Builder(
            builder: (context) {
              seen = MediaQuery.sizeOf(context);
              return const Scaffold(key: Key('page'));
            },
          ),
        ),
      );
      expect(seen, expected);
      final page = tester.getRect(find.byKey(const Key('page')));
      expect(page.size, expected);
      expect(page.top, 0);
      expect(page.center.dx, window.width / 2);
    });
  }
}
