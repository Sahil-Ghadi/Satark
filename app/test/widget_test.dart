import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:satark/main.dart';
import 'package:satark/satark/controller.dart';
import 'package:satark/satark/models.dart';

class FakeApi extends SatarkApi {
  FakeApi() : super(() => 'https://test.invalid');
  @override
  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    dynamic data,
    Map<String, dynamic>? headers,
  }) async {
    if (path == '/v1/capabilities') {
      return {'models_ready': true, 'cloud_configured': false};
    }
    return {
      'scan_id': 'chk_test',
      'verdict': 'safe',
      'verdict_code': 'no_red_flags',
      'redacted_text': 'ordinary reminder',
      'verdict_hi': 'कोई स्पष्ट खतरा नहीं मिला',
      'verdict_en': 'No clear red flags found',
      'observed_reason_hi': 'कोई ठोस संकेत नहीं मिला',
      'one_next_step_hi': 'स्वतंत्र रूप से जाँच लें',
      'defanged_domains': <String>[],
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_tts'),
          (call) async => 1,
        );
  });
  testWidgets('Hindi-first Satark renders and opens a grounded result', (
    tester,
  ) async {
    final c = SatarkController(vault: MemoryVault(), api: FakeApi());
    await tester.pumpWidget(SatarkApp(controller: c));
    await tester.pumpAndSettle();
    expect(find.text('Satark · सतर्क'), findsOneWidget);
    expect(find.byKey(const Key('message_input')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('message_input')),
      'ordinary reminder',
    );
    await tester.ensureVisible(find.byKey(const Key('check_button')));
    await tester.tap(find.byKey(const Key('check_button')));
    await tester.pumpAndSettle();
    expect(find.text('जाँच का नतीजा'), findsOneWidget);
    expect(find.text('कोई स्पष्ट खतरा नहीं मिला'), findsOneWidget);
    expect(c.history.length, 1);
  });
  test(
    'Encrypted-store boundary restores language, history and actual blocks',
    () async {
      final vault = MemoryVault();
      final c = SatarkController(vault: vault, api: FakeApi());
      c.language = 'mr';
      await c.addResult(
        Assessment({
          'scan_id': 'chk_1',
          'verdict': 'safe',
          'redacted_text': 'masked',
        }),
      );
      await c.block('example.com');
      final restored = SatarkController(vault: vault, api: FakeApi());
      await restored.load();
      expect(restored.language, 'mr');
      expect(restored.history.single.preview, 'masked');
      expect(restored.isBlocked('https://sub.example.com/path'), isTrue);
      await restored.clearHistory();
      expect(restored.history, isEmpty);
    },
  );
  test('Server changes reject credentials, paths and remote cleartext', () {
    expect(SatarkController.validServer('http://127.0.0.1:8000'), isTrue);
    expect(SatarkController.validServer('https://api.example.com'), isTrue);
    for (final url in [
      'http://remote.example',
      'https://user:pass@example.com',
      'https://example.com/path',
      'file:///tmp/x',
    ]) {
      expect(SatarkController.validServer(url), isFalse, reason: url);
    }
  });
  test('History does not serialize volatile complete website URLs', () {
    final a = Assessment(
      {'scan_id': '1', 'redacted_text': 'example[.]com'},
      urls: ['https://example.com/?token=secret'],
    );
    expect(a.toJson().toString(), isNot(contains('token=secret')));
  });
}
