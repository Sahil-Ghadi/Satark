import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'controller.dart';
import 'capture.dart';
import 'family.dart';
import 'review.dart';
import 'settings.dart';
import 'ui.dart';

class SatarkShell extends StatefulWidget {
  const SatarkShell({super.key});
  @override
  State<SatarkShell> createState() => _SatarkShellState();
}

class _SatarkShellState extends State<SatarkShell> {
  final _input = TextEditingController();
  int _index = 0;
  bool _shared = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (!mounted) return;
    final c = AppScope.of(context);
    unawaited(c.refreshConnection());
    DeviceBridge.channel.setMethodCallHandler((call) async {
      if (!mounted) return;
      if (call.method == 'onSharedTextReceived') {
        _sharedText(call.arguments.toString());
      }
      if (call.method == 'onSharedImageReceived') {
        _sharedImage(call.arguments.toString());
      }
      if (call.method == 'onShareError') toast(context, c.t('ocr_empty'));
    });
    try {
      final text = await DeviceBridge.invoke<String>('getInitialSharedText');
      if (text != null && text.isNotEmpty && mounted) _sharedText(text);
      final image = await DeviceBridge.invoke<String>('getInitialSharedImage');
      if (image != null && image.isNotEmpty && mounted) _sharedImage(image);
    } catch (_) {
      /* Non-Android platforms do not provide the SMS/share bridge. */
    }
  }

  void _sharedText(String value) {
    final uri = Uri.tryParse(value);
    Navigator.of(context).popUntil((route) => route.isFirst);
    if (uri?.scheme == 'satark' && uri?.host == 'family') {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => FamilyPage(initialCode: value, standalone: true),
        ),
      );
    } else if (uri?.scheme == 'upi') {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => PaymentPage(initialPayload: value),
        ),
      );
    } else {
      setState(() {
        _index = 0;
        _shared = true;
        _input.text = value;
      });
    }
  }

  void _sharedImage(String path) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ScreenshotPage(initialPath: path),
      ),
    );
  }

  @override
  void dispose() {
    DeviceBridge.channel.setMethodCallHandler(null);
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shield_outlined, color: ink),
            SizedBox(width: 10),
            Flexible(
              child: Text(
                'Satark · सतर्क',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: c.t('language'),
            icon: const Icon(Icons.translate),
            onSelected: (v) {
              c.language = v;
              c.persist();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'hi', child: Text('हिन्दी')),
              PopupMenuItem(value: 'mr', child: Text('मराठी')),
              PopupMenuItem(value: 'en', child: Text('English')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (c.storageError)
            MaterialBanner(
              content: Text(c.t('storage_error')),
              actions: [
                TextButton(onPressed: c.persist, child: Text(c.t('refresh'))),
              ],
            ),
          Expanded(
            child: IndexedStack(
              index: _index,
              children: [
                CheckPage(input: _input, shared: _shared),
                const HistoryPage(),
                const FamilyPage(),
                const SettingsPage(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (v) => setState(() => _index = v),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.fact_check_outlined),
            selectedIcon: const Icon(Icons.fact_check),
            label: c.t('check'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.history),
            label: c.t('history'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.people_outline),
            selectedIcon: const Icon(Icons.people),
            label: c.t('family'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings),
            label: c.t('settings'),
          ),
        ],
      ),
    );
  }
}

class CheckPage extends StatefulWidget {
  final TextEditingController input;
  final bool shared;
  const CheckPage({super.key, required this.input, this.shared = false});
  @override
  State<CheckPage> createState() => _CheckPageState();
}

class _CheckPageState extends State<CheckPage> {
  bool _busy = false, _failed = false;
  Future<void> _inspect([String? payload]) async {
    final c = AppScope.of(context);
    final text = (payload ?? widget.input.text).trim();
    if (Uri.tryParse(text)?.scheme.toLowerCase() == 'upi') {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => PaymentPage(initialPayload: text),
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await inspectAndOpen(
        context,
        text,
        source: payload == null ? 'message' : 'qr',
      );
    } catch (e) {
      if (mounted) {
        setState(() => _failed = true);
        toast(
          context,
          c.t(e is FormatException ? e.message : 'request_failed'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _qr() async {
    final value = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const QrPage()),
    );
    if (value == null || !mounted) return;
    if (RegExp(
      r'^(WIFI|BEGIN:VCARD|mailto|tel|sms|geo|javascript|file|data):',
      caseSensitive: false,
    ).hasMatch(value)) {
      toast(context, AppScope.of(context).t('unsupported_qr'));
      return;
    }
    await _inspect(value);
  }

  Future<void> _examples() async {
    final c = AppScope.of(context);
    await guarded(context, () async {
      final response = await c.api.request('/v1/check/samples');
      if (!mounted) return;
      final samples = (response['samples'] as List).whereType<Map>().toList();
      final selected = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    c.t('demo'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  for (final sample in samples)
                    ListTile(
                      title: Text(sample['label_${c.language}'].toString()),
                      onTap: () =>
                          Navigator.pop(ctx, sample['text'].toString()),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      if (selected != null) widget.input.text = selected;
    });
  }

  void _page(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
      children: [
        Text(
          c.t('tagline'),
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.w700, height: 1.25),
        ),
        const SizedBox(height: 12),
        Text(c.t('intro'), style: const TextStyle(color: muted, height: 1.5)),
        const SizedBox(height: 20),
        Semantics(
          liveRegion: true,
          child: Row(
            children: [
              Icon(
                c.connected == true
                    ? Icons.cloud_done_outlined
                    : Icons.cloud_off_outlined,
                color: muted,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  c.t(
                    c.connected == null
                        ? 'checking_connection'
                        : c.connected!
                        ? 'connected'
                        : 'disconnected',
                  ),
                  style: const TextStyle(color: muted),
                ),
              ),
              IconButton(
                onPressed: c.refreshConnection,
                tooltip: c.t('refresh'),
                icon: const Icon(Icons.refresh, size: 22),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.shared)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    c.t('review_shared'),
                    style: const TextStyle(color: ink),
                  ),
                ),
              TextField(
                key: const Key('message_input'),
                controller: widget.input,
                minLines: 4,
                maxLines: 9,
                maxLength: 4000,
                maxLengthEnforcement: MaxLengthEnforcement.none,
                decoration: InputDecoration(
                  labelText: c.t('input'),
                  alignLabelWithHint: true,
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      final data = await Clipboard.getData(
                        Clipboard.kTextPlain,
                      );
                      if (data?.text != null) widget.input.text = data!.text!;
                    },
                    icon: const Icon(Icons.content_paste, size: 18),
                    label: Text(c.t('paste')),
                  ),
                  TextButton(
                    onPressed: widget.input.clear,
                    child: Text(c.t('clear')),
                  ),
                ],
              ),
              FilledButton.icon(
                key: const Key('check_button'),
                onPressed: _busy ? null : () => _inspect(),
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.search),
                label: Text(c.t(_busy ? 'checking' : 'inspect')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          c.t('privacy'),
          style: const TextStyle(fontSize: 13, color: muted, height: 1.5),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _tool(c.t('qr'), Icons.qr_code_scanner, _qr),
            _tool(
              c.t('screenshot'),
              Icons.image_search,
              () => _page(const ScreenshotPage()),
            ),
            _tool(c.t('voice'), Icons.mic_none, () => _page(const VoicePage())),
            _tool(c.t('sms'), Icons.sms_outlined, () => _page(const SmsPage())),
            _tool(
              c.t('payment'),
              Icons.payments_outlined,
              () => _page(const PaymentPage()),
            ),
            _tool(
              c.t('copilot'),
              Icons.chat_bubble_outline,
              () => _page(const CopilotPage()),
            ),
          ],
        ),
        if (_failed || c.connected == false) ...[
          const SizedBox(height: 20),
          const SafetyGuide(),
        ],
        Row(
          children: [
            Expanded(child: Heading(c.t('recent'))),
            TextButton(
              onPressed: _busy ? null : _examples,
              child: Text(c.t('demo')),
            ),
          ],
        ),
        if (c.history.isEmpty) Panel(child: Text(c.t('empty'))),
        for (final a in c.history.take(3))
          AssessmentTile(
            assessment: a,
            onTap: () => _page(ReviewPage(assessment: a)),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _page(const HelpPage()),
          icon: const Icon(Icons.support_agent),
          label: Text(c.t('help')),
        ),
      ],
    );
  }

  Widget _tool(String text, IconData icon, VoidCallback onTap) =>
      OutlinedButton.icon(
        onPressed: _busy ? null : onTap,
        icon: Icon(icon, size: 21),
        label: Text(text),
      );
}

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  String _query = '';
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final filtered = c.history
        .where(
          (a) => '${a.preview} ${a.domains.join(' ')}'.toLowerCase().contains(
            _query.toLowerCase(),
          ),
        )
        .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
      children: [
        Text(c.t('history'), style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 16),
        Panel(
          child: Wrap(
            spacing: 24,
            runSpacing: 16,
            children: [
              Text(
                '${c.history.length}\n${c.t('saved_checks')}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${c.history.where((a) => a.risky).length}\n${c.t('warnings')}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${c.blockedDomains.length}\n${c.t('blocked')}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            labelText: c.t('search'),
            prefixIcon: const Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 16),
        if (filtered.isEmpty) Panel(child: Text(c.t('empty'))),
        for (final a in filtered) ...[
          Text(
            '${a.created.toLocal().toString().substring(0, 16)} · ${c.t(a.source == 'voice'
                ? 'voice'
                : a.source == 'screenshot'
                ? 'screenshot'
                : 'check')}',
            style: const TextStyle(fontSize: 12, color: muted),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AssessmentTile(
                  assessment: a,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ReviewPage(assessment: a),
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: () async {
                  if (await confirm(
                    context,
                    title: c.t('delete'),
                    message: a.preview,
                    action: c.t('delete'),
                  )) {
                    await c.remove(a.id);
                  }
                },
                tooltip: c.t('delete'),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
