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

  String _langCode(String lang) =>
      {'hi': 'HI', 'mr': 'MR', 'en': 'EN'}[lang] ?? 'HI';

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: brand,
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(
                Icons.shield_outlined,
                color: Colors.white,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'Satark · सतर्क',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: ink,
                  fontSize: 17,
                  letterSpacing: -0.3,
                ),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: PopupMenuButton<String>(
              tooltip: c.t('language'),
              onSelected: (v) {
                c.language = v;
                c.persist();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'hi', child: Text('हिन्दी (HI)')),
                PopupMenuItem(value: 'mr', child: Text('मराठी (MR)')),
                PopupMenuItem(value: 'en', child: Text('English (EN)')),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: surfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderSubtle),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.translate, size: 16, color: muted),
                    const SizedBox(width: 6),
                    Text(
                      _langCode(c.language),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (c.storageError)
            MaterialBanner(
              backgroundColor: dangerBg,
              content: Text(
                c.t('storage_error'),
                style: const TextStyle(color: dangerFg, fontSize: 13),
              ),
              actions: [
                TextButton(onPressed: c.persist, child: Text(c.t('refresh'))),
              ],
            ),
          Expanded(
            child: IndexedStack(
              index: _index,
              children: [
                CheckPage(
                  input: _input,
                  shared: _shared,
                  onOpenHistory: () => setState(() => _index = 1),
                ),
                const HistoryPage(),
                const FamilyPage(),
                const SettingsPage(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: borderSubtle)),
        ),
        child: NavigationBar(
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
      ),
    );
  }
}

class CheckPage extends StatefulWidget {
  final TextEditingController input;
  final bool shared;
  final VoidCallback? onOpenHistory;
  const CheckPage({
    super.key,
    required this.input,
    this.shared = false,
    this.onOpenHistory,
  });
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
        backgroundColor: surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: borderStrong,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    c.t('demo'),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final sample in samples)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: surfaceSubtle,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          title: Text(
                            sample['label_${c.language}'].toString(),
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: ink,
                              fontSize: 14,
                            ),
                          ),
                          trailing: const Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 14,
                            color: subtleText,
                          ),
                          onTap: () =>
                              Navigator.pop(ctx, sample['text'].toString()),
                        ),
                      ),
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
    final isOnline = c.connected == true;
    final isOffline = c.connected == false;

    final tools = <(String, IconData, VoidCallback)>[
      (c.t('qr'), Icons.qr_code_scanner_rounded, _qr),
      (
        c.t('screenshot'),
        Icons.image_search_rounded,
        () => _page(const ScreenshotPage()),
      ),
      (c.t('voice'), Icons.mic_none_rounded, () => _page(const VoicePage())),
      (c.t('sms'), Icons.sms_outlined, () => _page(const SmsPage())),
      (
        c.t('payment'),
        Icons.payments_outlined,
        () => _page(const PaymentPage()),
      ),
      (
        c.t('copilot'),
        Icons.chat_bubble_outline_rounded,
        () => _page(const CopilotPage()),
      ),
    ];

    return PageScroll(
      children: [
        PageHeader(
          title: c.t('tagline'),
          subtitle: c.t('intro'),
          trailing: Semantics(
            liveRegion: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: c.refreshConnection,
              child: StatusPill(
                label: c.t(
                  c.connected == null
                      ? 'checking_connection'
                      : isOnline
                      ? 'connected'
                      : 'disconnected',
                ),
                fg: isOnline
                    ? safeFg
                    : isOffline
                    ? warnFg
                    : muted,
                bg: isOnline
                    ? safeBg
                    : isOffline
                    ? warnBg
                    : surfaceSubtle,
                border: isOnline
                    ? safeBorder
                    : isOffline
                    ? warnBorder
                    : borderSubtle,
                showDot: true,
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.shared) ...[
                InfoBanner(
                  icon: Icons.inbox_outlined,
                  text: c.t('review_shared'),
                ),
                const SizedBox(height: 14),
              ],
              TextField(
                key: const Key('message_input'),
                controller: widget.input,
                minLines: 4,
                maxLines: 8,
                maxLength: 4000,
                maxLengthEnforcement: MaxLengthEnforcement.none,
                decoration: InputDecoration(
                  labelText: c.t('input'),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton.icon(
                        onPressed: () async {
                          final data = await Clipboard.getData(
                            Clipboard.kTextPlain,
                          );
                          if (data?.text != null) {
                            widget.input.text = data!.text!;
                          }
                        },
                        icon: const Icon(Icons.content_paste_rounded, size: 17),
                        label: Text(c.t('paste')),
                      ),
                      TextButton(
                        onPressed: widget.input.clear,
                        child: Text(
                          c.t('clear'),
                          style: const TextStyle(color: muted),
                        ),
                      ),
                    ],
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : _examples,
                    icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                    label: Text(c.t('demo')),
                  ),
                ],
              ),
              const SizedBox(height: 10),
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
                    : const Icon(Icons.search_rounded, size: 20),
                label: Text(c.t(_busy ? 'checking' : 'inspect')),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.lock_outline_rounded,
                      size: 14,
                      color: subtleText,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      c.t('privacy'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: subtleText,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_failed || isOffline) ...[
          const SizedBox(height: 16),
          const SafetyGuide(),
        ],
        Heading(c.t('tools')),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 520 ? 3 : 2;
            final rows = <Widget>[];
            for (var i = 0; i < tools.length; i += cols) {
              final slice = tools.sublist(
                i,
                (i + cols) > tools.length ? tools.length : i + cols,
              );
              rows.add(
                Padding(
                  padding: EdgeInsets.only(bottom: i + cols < tools.length ? 12 : 0),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var j = 0; j < cols; j++) ...[
                          if (j > 0) const SizedBox(width: 12),
                          Expanded(
                            child: j < slice.length
                                ? _ToolCard(
                                    label: slice[j].$1,
                                    icon: slice[j].$2,
                                    onTap: _busy ? null : slice[j].$3,
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            }
            return Column(children: rows);
          },
        ),
        Heading(
          c.t('recent'),
          trailing: c.history.length > 3 && widget.onOpenHistory != null
              ? TextButton(
                  onPressed: widget.onOpenHistory,
                  child: Text(c.t('history')),
                )
              : null,
        ),
        if (c.history.isEmpty)
          Panel(
            color: surfaceSubtle,
            borderColor: borderSubtle,
            child: Row(
              children: [
                const Icon(
                  Icons.history_toggle_off_rounded,
                  color: subtleText,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    c.t('empty'),
                    style: const TextStyle(color: muted, fontSize: 14),
                  ),
                ),
              ],
            ),
          )
        else
          for (final a in c.history.take(3))
            AssessmentTile(
              assessment: a,
              onTap: () => _page(ReviewPage(assessment: a)),
            ),
        const SizedBox(height: 16),
        Material(
          color: surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: borderSubtle),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _page(const HelpPage()),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: dangerBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: dangerBorder),
                    ),
                    child: const Icon(
                      Icons.support_agent_rounded,
                      color: dangerFg,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      c.t('help'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: ink,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: subtleText,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ToolCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  const _ToolCard({
    required this.label,
    required this.icon,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Material(
    color: surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: borderSubtle),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: brandSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: brand, size: 19),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: ink,
                  fontSize: 13.5,
                  height: 1.25,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final warnings = c.history.where((a) => a.risky).length;
    final filtered = c.history
        .where(
          (a) => '${a.preview} ${a.domains.join(' ')}'.toLowerCase().contains(
            _query.toLowerCase(),
          ),
        )
        .toList();
    return PageScroll(
      children: [
        PageHeader(title: c.t('history')),
        const SizedBox(height: 18),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MetricCard(
                  value: '${c.history.length}',
                  label: c.t('saved_checks'),
                  accent: brand,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  value: '$warnings',
                  label: c.t('warnings'),
                  accent: warnings > 0 ? warnFg : muted,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  value: '${c.blockedDomains.length}',
                  label: c.t('blocked'),
                  accent: c.blockedDomains.isNotEmpty ? dangerFg : muted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _search,
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            labelText: c.t('search'),
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _query.isNotEmpty
                ? IconButton(
                    onPressed: () {
                      _search.clear();
                      setState(() => _query = '');
                    },
                    tooltip: c.t('clear'),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  )
                : null,
          ),
        ),
        const SizedBox(height: 18),
        if (filtered.isEmpty)
          Panel(
            color: surfaceSubtle,
            borderColor: borderSubtle,
            child: Column(
              children: [
                const Icon(
                  Icons.inbox_outlined,
                  size: 32,
                  color: subtleText,
                ),
                const SizedBox(height: 10),
                Text(
                  c.t('empty'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: muted, fontSize: 14),
                ),
              ],
            ),
          )
        else
          for (final a in filtered)
            AssessmentTile(
              assessment: a,
              showMeta: true,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => ReviewPage(assessment: a),
                ),
              ),
              onDelete: () async {
                if (await confirm(
                  context,
                  title: c.t('delete'),
                  message: a.preview,
                  action: c.t('delete'),
                  destructive: true,
                )) {
                  await c.remove(a.id);
                }
              },
            ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String value;
  final String label;
  final Color accent;
  const _MetricCard({
    required this.value,
    required this.label,
    required this.accent,
  });
  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: accent,
            fontFeatures: const [FontFeature.tabularFigures()],
            height: 1.1,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: muted,
            height: 1.25,
          ),
        ),
      ],
    ),
  );
}
