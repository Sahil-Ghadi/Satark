import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phishguard/main.dart';

void main() {
  testWidgets('PhishGuardApp smoke test and Home Screen rendering', (WidgetTester tester) async {
    // Build the app with Riverpod scope
    await tester.pumpWidget(
      const ProviderScope(
        child: PhishGuardApp(),
      ),
    );
    await tester.pump();

    // Verify app title and language selector in top bar
    expect(find.text('PhishGuard'), findsOneWidget);
    expect(find.text('EN'), findsOneWidget);
  });
}
