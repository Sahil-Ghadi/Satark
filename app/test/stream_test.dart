import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:satark/satark/controller.dart';
import 'package:satark/satark/models.dart';
import 'package:satark/satark/review.dart';
import 'package:satark/satark/ui.dart';

class ChunkAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    final text =
        'data: ${jsonEncode({'step': 'trace_redirects', 'status': 'running', 'detail': 'जाँच'})}\n\n'
        'data: ${jsonEncode({
          'step': 'synthesis',
          'final_report': {
            'verdict': 'dangerous',
            'evidence_list': ['Observed risk'],
          },
        })}\n\n';
    return ResponseBody(
      Stream.fromIterable(
        utf8.encode(text).map((b) => Uint8List.fromList([b])),
      ),
      200,
      headers: {
        'content-type': ['text/event-stream'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class StreamApi extends SatarkApi {
  StreamApi() : super(() => 'https://test.invalid');
  @override
  Stream<Map<String, dynamic>> deepScan(
    Assessment a,
    String url,
    CancelToken token,
  ) async* {
    yield {'step': 'trace_redirects', 'status': 'running'};
    await Future<void>.delayed(const Duration(milliseconds: 20));
    yield {'step': 'trace_redirects', 'status': 'completed'};
    yield {
      'step': 'synthesis',
      'final_report': {
        'verdict': 'dangerous',
        'evidence_list': ['Observed risk'],
      },
    };
  }
}

void main() {
  test('SSE decoder survives arbitrary byte boundaries and preserves nested reports', () async {
    final dio = Dio()..httpClientAdapter = ChunkAdapter();
    final api = SatarkApi(() => 'https://test.invalid', client: dio);
    final events = await api
        .deepScan(
          Assessment({'scan_id': '1'}),
          'https://example.com',
          CancelToken(),
        )
        .toList();
    expect(events.first['detail'], 'जाँच');
    expect((events.last['final_report'] as Map)['verdict'], 'dangerous');
  });
  testWidgets(
    'Detailed checks render live progress and the actual nested final verdict',
    (tester) async {
      final c = SatarkController(vault: MemoryVault(), api: StreamApi())
        ..language = 'en';
      await tester.pumpWidget(
        AppScope(
          controller: c,
          child: MaterialApp(
            home: WebsiteChecksPage(
              assessment: Assessment({'scan_id': '1'}),
              url: 'https://example.com',
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Website destination'), findsOneWidget);
      expect(find.text('In progress'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pumpAndSettle();
      expect(find.text('High risk — pause and verify'), findsOneWidget);
      expect(find.text('UNKNOWN'), findsNothing);
    },
  );
}
