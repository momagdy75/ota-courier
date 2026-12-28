import 'package:flutter_test/flutter_test.dart';
import 'package:ota_courier/main.dart';

void main() {
  testWidgets('starts, shows progress and can be paused', (tester) async {
    await tester.pumpWidget(const OtaCourierApp());
    await tester.tap(find.text('Start update'));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('0%'), findsNothing);
    await tester.tap(find.text('Pause update'));
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Continue update'), findsOneWidget);
  });
}
