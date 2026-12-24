import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phishguard/features/qr/presentation/qr_scanner_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (MethodCall methodCall) async {
        if (methodCall.method == 'checkPermissionStatus') {
          return 0; // denied
        }
        return null;
      },
    );
  });

  testWidgets('QrScannerScreen renders header, permission prompt, and manual input',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: QrScannerScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('QR Quishing Shield'), findsOneWidget);
    expect(find.text('Quishing Link Inspection'), findsOneWidget);
    expect(find.text('MANUAL QR PAYLOAD / UPI STRING'), findsOneWidget);
    expect(find.text('Pre-Scan QR Payload'), findsOneWidget);
  });
}
