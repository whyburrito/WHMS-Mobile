import 'package:flutter_test/flutter_test.dart';
import 'package:whms_mobile/main.dart';

void main() {
  testWidgets('WhmsApp smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const WhmsApp());

    // Verify placeholder text renders
    expect(find.text('WHMS-Mobile – Data Layer Initialized'), findsOneWidget);
  });
}
