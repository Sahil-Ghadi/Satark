import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:file_picker/file_picker.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'controller.dart';
import 'models.dart';
import 'review.dart';
import 'ui.dart';

Future<void> inspectAndOpen(
  BuildContext context,
  String text, {
  String source = 'message',
}) async {
  final c = AppScope.of(context);
  final result = await c.checkText(text, source: source);
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => ReviewPage(assessment: result)),
  );
}

class QrPage extends StatefulWidget {
  const QrPage({super.key});
  @override
  State<QrPage> createState() => _QrPageState();
}

class _QrPageState extends State<QrPage> with WidgetsBindingObserver {
  final _scanner = MobileScannerController(
    autoStart: false,
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final _input = TextEditingController();
  bool _allowed = false;
  bool _done = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _permission(false));
  }

  Future<void> _permission(bool request) async {
    try {
      var status = await Permission.camera.status;
      if (request) status = await Permission.camera.request();
      if (!mounted) return;
      setState(() => _allowed = status.isGranted);
      if (status.isGranted) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (mounted && !_done) {
            try {
              await _scanner.start();
            } catch (_) {
              if (mounted) setState(() => _allowed = false);
            }
          }
        });
      } else if (status.isPermanentlyDenied && request) {
        await openAppSettings();
      }
    } catch (_) {
      if (mounted) setState(() => _allowed = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_done) _permission(false);
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_scanner.stop());
    }
  }

  Future<void> _return(String value) async {
    if (_done || value.trim().isEmpty) return;
    _done = true;
    try {
      await _scanner.stop();
    } catch (_) {}
    if (mounted) Navigator.pop(context, value.trim());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _input.dispose();
    unawaited(_scanner.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(c.t('qr'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (_allowed)
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: SizedBox(
                height: 300,
                child: MobileScanner(
                  controller: _scanner,
                  onDetect: (capture) {
                    for (final barcode in capture.barcodes) {
                      final value = barcode.rawValue;
                      if (value != null && value.isNotEmpty) {
                        _return(value);
                        break;
                      }
                    }
                  },
                ),
              ),
            )
          else
            Panel(
              child: Column(
                children: [
                  const Icon(Icons.qr_code_scanner, size: 56, color: ink),
                  const SizedBox(height: 16),
                  Text(c.t('camera_permission')),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => _permission(true),
                    child: Text(c.t('enable_camera')),
                  ),
                ],
              ),
            ),
          if (_allowed)
            IconButton(
              onPressed: () => _scanner.toggleTorch(),
              tooltip: c.t('qr'),
              icon: const Icon(Icons.flashlight_on_outlined),
            ),
          Heading(c.t('manual_qr')),
          TextField(
            controller: _input,
            minLines: 2,
            maxLines: 5,
            autocorrect: false,
            decoration: InputDecoration(labelText: c.t('manual_qr')),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => _return(_input.text),
            child: Text(c.t('inspect')),
          ),
        ],
      ),
    );
  }
}

class ScreenshotPage extends StatefulWidget {
  final String? initialPath;
  const ScreenshotPage({super.key, this.initialPath});
  @override
  State<ScreenshotPage> createState() => _ScreenshotPageState();
}

class _ScreenshotPageState extends State<ScreenshotPage> {
  final _text = TextEditingController();
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    if (widget.initialPath != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _recognize(widget.initialPath!),
      );
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
      );
      if (file != null && mounted) await _recognize(file.path);
    } catch (_) {
      if (mounted) toast(context, AppScope.of(context).t('ocr_empty'));
    }
  }

  Future<void> _recognize(String path) async {
    final c = AppScope.of(context);
    setState(() => _busy = true);
    final latin = TextRecognizer(script: TextRecognitionScript.latin);
    final devanagari = TextRecognizer(script: TextRecognitionScript.devanagiri);
    try {
      if (await File(path).length() > 15 * 1024 * 1024) {
        throw const FormatException('ocr_empty');
      }
      final image = InputImage.fromFilePath(path);
      final english = (await latin.processImage(image)).text;
      final native = defaultTargetPlatform == TargetPlatform.android
          ? (await devanagari.processImage(image)).text
          : '';
      final primary = RegExp(r'[\u0900-\u097F]').hasMatch(native)
          ? native
          : english;
      final lines = primary.split('\n');
      if (primary == native) {
        for (final line in english.split('\n')) {
          if (line.trim().isNotEmpty &&
              !primary.toLowerCase().contains(line.trim().toLowerCase())) {
            lines.add(line);
          }
        }
      }
      if (!mounted) return;
      _text.text = lines.join('\n').trim();
      if (_text.text.isEmpty) toast(context, c.t('ocr_empty'));
    } catch (_) {
      if (mounted) toast(context, c.t('ocr_empty'));
    } finally {
      await latin.close();
      await devanagari.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(c.t('screenshot'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(c.t('ocr_intro')),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(c.t('choose_image')),
          ),
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            minLines: 8,
            maxLines: 16,
            maxLength: 4000,
            maxLengthEnforcement: MaxLengthEnforcement.none,
            decoration: InputDecoration(labelText: c.t('input')),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    await guarded(
                      context,
                      () => inspectAndOpen(
                        context,
                        _text.text,
                        source: 'screenshot',
                      ),
                    );
                    if (mounted) setState(() => _busy = false);
                  },
            child: Text(c.t('inspect')),
          ),
        ],
      ),
    );
  }
}

class VoicePage extends StatefulWidget {
  const VoicePage({super.key});
  @override
  State<VoicePage> createState() => _VoicePageState();
}

class _VoicePageState extends State<VoicePage> {
  final _speech = SpeechToText();
  final _text = TextEditingController();
  bool _listening = false, _busy = false;
  String _finalWords = '';
  @override
  void dispose() {
    _speech.stop();
    _text.dispose();
    super.dispose();
  }

  Future<void> _listen() async {
    final c = AppScope.of(context);
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    try {
      final ready = await _speech.initialize(
        onError: (_) {
          if (mounted) {
            setState(() => _listening = false);
            toast(context, c.t('speech_unavailable'));
          }
        },
        onStatus: (status) {
          if (mounted && (status == 'done' || status == 'notListening')) {
            setState(() => _listening = false);
          }
        },
      );
      if (!ready) {
        if (mounted) toast(context, c.t('speech_unavailable'));
        return;
      }
      final locales = await _speech.locales();
      final prefix = c.language == 'en' ? 'en' : c.language;
      final matches = locales
          .where((l) => l.localeId.toLowerCase().startsWith(prefix))
          .toList();
      if (matches.isEmpty) {
        if (mounted) toast(context, c.t('speech_unavailable'));
        return;
      }
      _finalWords = _text.text.trim();
      await _speech.listen(
        onResult: (result) {
          if (!mounted) return;
          final words = [
            _finalWords,
            result.recognizedWords,
          ].where((s) => s.isNotEmpty).join(' ');
          _text.text = words;
          if (result.finalResult) _finalWords = words;
        },
        listenOptions: SpeechListenOptions(
          localeId: matches.first.localeId,
          listenFor: const Duration(seconds: 60),
          pauseFor: const Duration(seconds: 8),
          partialResults: true,
          cancelOnError: true,
        ),
      );
      if (mounted) setState(() => _listening = _speech.isListening);
    } catch (_) {
      if (mounted) {
        setState(() => _listening = false);
        toast(context, c.t('speech_unavailable'));
      }
    }
  }

  Future<void> _upload() async {
    final c = AppScope.of(context);
    try {
      final files = await FilePicker.pickFiles(type: FileType.audio);
      if (files.isEmpty || files.first.path == null || !mounted) return;
      final file = files.first;
      final extension = file.name.split('.').last.toLowerCase();
      final mime = {
        'mp3': 'mpeg',
        'wav': 'wav',
        'm4a': 'mp4',
        'aac': 'aac',
        'ogg': 'ogg',
        'flac': 'flac',
        'opus': 'ogg',
        'mp4': 'mp4',
      }[extension];
      if (mime == null || await File(file.path!).length() > 15 * 1024 * 1024) {
        throw const FormatException('upload_audio');
      }
      if (!mounted) return;
      if (!await confirm(
        context,
        title: c.t('upload_audio'),
        message: '${file.name}\n\n${c.t('audio_privacy')}',
      )) {
        return;
      }
      if (!mounted) return;
      setState(() => _busy = true);
      final data = FormData.fromMap({
        'lang': c.language,
        'file': await MultipartFile.fromFile(
          file.path!,
          filename: file.name,
          contentType: DioMediaType('audio', mime),
        ),
      });
      final response = await c.api.request(
        '/v1/analyze/voice',
        method: 'POST',
        data: data,
      );
      final assessment = await c.addVoiceResult(response);
      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => ReviewPage(assessment: assessment),
          ),
        );
      }
    } catch (_) {
      if (mounted) toast(context, c.t('request_failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check() async {
    final c = AppScope.of(context);
    final text = _text.text.trim();
    if (text.isEmpty || text.length > 4000) {
      toast(context, c.t('invalid_input'));
      return;
    }
    await _speech.stop();
    if (!mounted) return;
    setState(() {
      _busy = true;
      _listening = false;
    });
    await guarded(context, () async {
      final response = await c.api.request(
        '/v1/analyze/voice',
        method: 'POST',
        data: FormData.fromMap({'transcript': text, 'lang': c.language}),
      );
      final assessment = await c.addVoiceResult(response);
      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => ReviewPage(assessment: assessment),
          ),
        );
      }
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(c.t('voice'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(c.t('voice_intro')),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _busy ? null : _listen,
            icon: Icon(_listening ? Icons.stop : Icons.mic_none),
            label: Text(c.t(_listening ? 'stop' : 'listen')),
          ),
          if (_listening)
            Text(c.t('listening'), style: const TextStyle(color: ink)),
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            minLines: 6,
            maxLines: 14,
            maxLength: 4000,
            maxLengthEnforcement: MaxLengthEnforcement.none,
            decoration: InputDecoration(labelText: c.t('transcript')),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _check,
            child: Text(c.t(_busy ? 'checking' : 'inspect')),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _upload,
            icon: const Icon(Icons.audio_file_outlined),
            label: Text(c.t('upload_audio')),
          ),
        ],
      ),
    );
  }
}

class SmsPage extends StatefulWidget {
  const SmsPage({super.key});
  @override
  State<SmsPage> createState() => _SmsPageState();
}

class _SmsPageState extends State<SmsPage> {
  List<Map<String, dynamic>> _messages = [];
  bool _busy = false;
  Future<void> _load() async {
    setState(() => _busy = true);
    await guarded(context, () async {
      final granted =
          await DeviceBridge.invoke<bool>('requestSmsPermissions') ?? false;
      if (!granted) return;
      final messages =
          await DeviceBridge.invoke<List<dynamic>>('getInboxMessages', {
            'limit': 35,
          }) ??
          [];
      if (mounted) {
        setState(
          () => _messages = messages
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList(),
        );
      }
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(c.t('sms'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(c.t('sms_intro')),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: _busy ? null : _load,
            child: Text(c.t('sms_permission')),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_messages.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Text(c.t('sms_empty')),
            ),
          for (final message in _messages)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (message['sender'] ?? '').toString(),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      (message['body'] ?? '').toString(),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () async {
                              if (!await confirm(
                                context,
                                title: c.t('inspect'),
                                message:
                                    '${c.t('sms_intro')}\n\n${redactLocal(message['body'].toString())}',
                              )) {
                                return;
                              }
                              if (!context.mounted) return;
                              setState(() => _busy = true);
                              await guarded(
                                context,
                                () => inspectAndOpen(
                                  context,
                                  message['body'].toString(),
                                  source: 'sms',
                                ),
                              );
                              if (mounted) setState(() => _busy = false);
                            },
                      child: Text(c.t('inspect')),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class CopilotPage extends StatefulWidget {
  const CopilotPage({super.key});
  @override
  State<CopilotPage> createState() => _CopilotPageState();
}

class _CopilotPageState extends State<CopilotPage> {
  final _input = TextEditingController();
  final List<(String, String)> _answers = [];
  bool _busy = false;
  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final c = AppScope.of(context);
    final query = _input.text.trim();
    if (query.isEmpty || query.length > 4000) {
      toast(context, c.t('invalid_input'));
      return;
    }
    setState(() => _busy = true);
    await guarded(context, () async {
      final response = await c.api.request(
        '/v1/copilot/chat',
        method: 'POST',
        data: {'query': query, 'lang': c.language},
      );
      if (mounted) {
        setState(
          () => _answers.insert(0, (
            redactLocal(query),
            (response['response'] ?? '').toString(),
          )),
        );
        _input.clear();
      }
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(c.t('copilot'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(c.t('ask_intro')),
          const SizedBox(height: 16),
          TextField(
            controller: _input,
            minLines: 2,
            maxLines: 6,
            maxLength: 4000,
            maxLengthEnforcement: MaxLengthEnforcement.none,
            decoration: InputDecoration(labelText: c.t('question')),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _ask,
            child: Text(c.t(_busy ? 'checking' : 'ask')),
          ),
          const SizedBox(height: 12),
          Text(c.t('ai_note'), style: const TextStyle(color: muted)),
          for (final answer in _answers) ...[
            const SizedBox(height: 20),
            Text(
              answer.$1,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Panel(child: SelectableText(answer.$2)),
          ],
        ],
      ),
    );
  }
}

class PaymentPage extends StatefulWidget {
  final String? initialPayload;
  const PaymentPage({super.key, this.initialPayload});
  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  final _input = TextEditingController();
  PaymentDetails? _details;
  String? _parsedPayload;
  bool _busy = false;
  String? _risk;
  int _seconds = 0;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    if (widget.initialPayload != null) {
      _input.text = widget.initialPayload!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _parse());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _pause(int seconds) {
    _timer?.cancel();
    _seconds = seconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _seconds--);
      if (_seconds <= 0) t.cancel();
    });
  }

  void _parse() {
    final c = AppScope.of(context);
    try {
      final data = PaymentDetails.parse(_input.text);
      setState(() {
        _details = data;
        _parsedPayload = _input.text.trim();
        _risk = null;
      });
      if (data.receiveLure) {
        _pause(30);
      } else {
        _timer?.cancel();
        setState(() => _seconds = 0);
      }
    } on FormatException catch (e) {
      setState(() => _details = null);
      toast(context, c.t(e.message));
    }
  }

  Future<void> _recentRisk() async {
    final c = AppScope.of(context);
    final details = _details;
    if (details?.amount == null) return;
    setState(() => _busy = true);
    await guarded(context, () async {
      final ids = c.history
          .where(
            (a) =>
                a.data['_backend'] == c.server &&
                DateTime.now().difference(a.created).inHours < 24,
          )
          .take(20)
          .map((a) => a.id)
          .toList();
      final response = await c.api.request(
        '/v1/guard/check',
        method: 'POST',
        data: {
          'payee': details!.vpa,
          'amount': details.amount,
          'recent_scan_ids': ids,
        },
      );
      if (!mounted) return;
      setState(
        () => _risk = (response['risk_level'] ?? 'could_not_verify').toString(),
      );
      final seconds = (response['cooling_off_seconds'] as num?)?.toInt() ?? 0;
      if (seconds > 0) _pause(seconds);
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final data = _details;
    return Scaffold(
      appBar: AppBar(title: Text(c.t('payment'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(c.t('payment_identity')),
          const SizedBox(height: 16),
          TextField(
            controller: _input,
            minLines: 2,
            maxLines: 4,
            autocorrect: false,
            decoration: InputDecoration(labelText: c.t('payment_input')),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _parse,
            child: Text(c.t('inspect')),
          ),
          if (data != null) ...[
            const SizedBox(height: 20),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.t('recipient'), style: const TextStyle(color: muted)),
                  SelectableText(
                    data.vpa,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    c.t('display_name'),
                    style: const TextStyle(color: muted),
                  ),
                  Text(data.name),
                  const SizedBox(height: 16),
                  Text(c.t('amount'), style: const TextStyle(color: muted)),
                  Text(
                    data.amount == null
                        ? c.t('open_amount')
                        : '₹${data.amount!.toStringAsFixed(2)}',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  if (data.receiveLure) ...[
                    const SizedBox(height: 16),
                    Text(
                      c.t('payment_lure'),
                      style: const TextStyle(
                        color: Color(0xFF992F2B),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  if (data.highValue) ...[
                    const SizedBox(height: 16),
                    Text(c.t('high_value')),
                  ],
                  const SizedBox(height: 16),
                  Text(c.t('payment_identity')),
                ],
              ),
            ),
            if (data.amount != null)
              OutlinedButton(
                onPressed: _busy ? null : _recentRisk,
                child: Text(c.t('payment_check')),
              ),
            if (_risk != null)
              Text(c.t(_risk == 'safe' ? 'no_red_flags' : _risk!)),
            if (_seconds > 0)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text('${c.t('payment_wait')} · $_seconds s'),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy || _seconds > 0
                  ? null
                  : () => guarded(context, () async {
                      // Reparse the exact current text immediately before leaving Satark.
                      final current = PaymentDetails.parse(_input.text);
                      if (_input.text.trim() != _parsedPayload ||
                          current.vpa != data.vpa ||
                          current.amount != data.amount) {
                        throw const FormatException('payment_invalid');
                      }
                      if (!await confirm(
                        context,
                        title: c.t('payment_open'),
                        message:
                            '${c.t('payment_identity')}\n\n${data.vpa}\n${data.amount?.toStringAsFixed(2) ?? c.t('open_amount')}',
                      )) {
                        return;
                      }
                      if (!await openOutsideSatark(
                        Uri.parse(_input.text.trim()),
                      )) {
                        throw const FormatException('request_failed');
                      }
                    }),
              icon: const Icon(Icons.open_in_new),
              label: Text(c.t('payment_open')),
            ),
          ],
        ],
      ),
    );
  }
}
