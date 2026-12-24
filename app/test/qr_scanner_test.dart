import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:satark/satark/capture.dart';
import 'package:satark/satark/controller.dart';
import 'package:satark/satark/ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter.baseflow.com/permissions/methods'),
          (call) async => 0,
        );
  });
  testWidgets('QR scanner retains manual entry with camera permission denied', (
    tester,
  ) async {
    final c = SatarkController(vault: MemoryVault())..language = 'en';
    await tester.pumpWidget(
      AppScope(
        controller: c,
        child: const MaterialApp(home: QrPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Enable camera'), findsOneWidget);
    expect(find.text('Or paste QR content'), findsWidgets);
    expect(find.text('Check this'), findsOneWidget);
  });
}
