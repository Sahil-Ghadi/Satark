import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:satark/main.dart';
import 'package:satark/satark/controller.dart';
import 'package:satark/satark/models.dart';

class ReportApi extends SatarkApi {
  bool offline = true;
  ReportApi() : super(() => 'https://test.invalid');
  @override
  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    dynamic data,
    Map<String, dynamic>? headers,
  }) async {
    if (path == '/v1/capabilities') return {'models_ready': true};
    if (offline) throw const ApiFailure(null);
    return {'status': 'submitted', 'report_id': 'rep_test'};
  }
}

class FailingVault implements Vault {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String value) async => throw StateError('unavailable');
}

void main() {
  test(
    'Offline report survives restart and changes status only after submission',
    () async {
      final vault = MemoryVault();
      final api = ReportApi();
      final c = SatarkController(vault: vault, api: api);
      final result = Assessment({'scan_id': 'chk_1', 'verdict': 'suspicious'});
      await c.addResult(result);
      await c.report(result);
      expect(c.reports[result.id], 'queued');
      final restored = SatarkController(vault: vault, api: api);
      await restored.load();
      expect(restored.reports[result.id], 'queued');
      api.offline = false;
      await restored.retryReports();
      expect(restored.reports[result.id], 'submitted');
    },
  );

  test('Unpersisted offline report never claims a durable queue', () async {
    final c = SatarkController(vault: FailingVault(), api: ReportApi());
    final result = Assessment({'scan_id': 'chk_1'});
    await c.addResult(result);
    await c.report(result);
    expect(c.storageError, isTrue);
    expect(c.reports[result.id], 'not_saved');
  });

  testWidgets('Marathi large text fits a small phone across main tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = SatarkController(vault: MemoryVault(), api: ReportApi())
      ..language = 'mr'
      ..largeText = true;
    await tester.pumpWidget(SatarkApp(controller: c));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final icon in [
      Icons.history,
      Icons.people_outline,
      Icons.settings_outlined,
    ]) {
      final target = find.byIcon(icon);
      expect(target, findsOneWidget);
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
