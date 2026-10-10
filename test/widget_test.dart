import 'package:flutter_test/flutter_test.dart';
import 'package:aura/main.dart';

void main() {
  testWidgets('Onboarding screen smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const AuraApp());

    // Verify that our onboarding screen starts with "Welcome to Aura".
    expect(find.text('Welcome to Aura'), findsOneWidget);
  });
}
