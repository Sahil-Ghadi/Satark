import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'models.dart';
import 'ui.dart';

class ReviewPage extends StatefulWidget {
  final Assessment assessment;
  const ReviewPage({super.key, required this.assessment});
  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> with WidgetsBindingObserver {
  final FlutterTts _tts = FlutterTts();
  bool _speaking = false;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _tts.stop().catchError((Object _) => 0);
      if (mounted) setState(() => _speaking = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tts.stop().catchError((Object _) => 0);
    super.dispose();
  }

  Future<void> _speak() async {
    final c = AppScope.of(context);
    if (_speaking) {
      await _tts.stop();
      if (mounted) setState(() => _speaking = false);
      return;
    }
    try {
      final locale = {'hi': 'hi-IN', 'mr': 'mr-IN', 'en': 'en-IN'}[c.language]!;
      if (await _tts.isLanguageAvailable(locale) != true) {
        if (mounted) toast(context, c.t('tts_unavailable'));
        return;
      }
      await _tts.setLanguage(locale);
      await _tts.setSpeechRate(.43);
      await _tts.awaitSpeakCompletion(true);
      if (mounted) setState(() => _speaking = true);
      final result = await _tts.speak(widget.assessment.spoken(c.language));
      if (result != 1) throw StateError('Voice unavailable');
    } catch (_) {
      if (mounted) toast(context, c.t('tts_unavailable'));
    } finally {
      if (mounted) setState(() => _speaking = false);
    }
  }

  Future<String?> _chooseWebsite() async {
    final urls = widget.assessment.urls;
    if (urls.length == 1) return urls.first;
    final c = AppScope.of(context);
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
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
              c.t('details'),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            const SizedBox(height: 12),
            for (var index = 0; index < urls.length; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: surfaceSubtle,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    title: Text(
                      '${index + 1}. ${Uri.parse(urls[index]).host}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: ink,
                      ),
                    ),
                    subtitle: Text(
                      Uri.parse(urls[index]).path,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: muted, fontSize: 12.5),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: subtleText,
                    ),
                    onTap: () => Navigator.pop(ctx, urls[index]),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _family() async {
    final c = AppScope.of(context);
    final summary = widget.assessment.localized('family_summary', c.language);
    final accepted = await confirm(
      context,
      title: c.t('family_request'),
      message: '${c.t('request_preview')}\n\n$summary',
      action: c.t('create_request'),
    );
    if (!accepted || !mounted) return;
    setState(() => _busy = true);
    await guarded(context, () async {
      final request = await c.createFamilyRequest(widget.assessment);
      if (!mounted) return;
      // A share sheet is user-controlled; creating a request is not proof of delivery.
      await SharePlus.instance.share(
        ShareParams(
          text:
              '$summary\n\nSatark: ${request['share_path']}\n${c.t('family_intro')}',
          subject: 'Satark',
        ),
      );
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final a = widget.assessment;
    final vt = verdictTheme(a.verdict);
    final reportState = c.reports[a.id];
    final blocked = a.domains.any(c.blockedDomains.contains);
    final evidence = a.items('text_evidence');
    final quotes = a.data['quoted_evidence'] as List? ?? const [];
    final external = a.items('external_checks');

    return Scaffold(
      appBar: AppBar(title: Text(c.t('result'))),
      body: PageScroll(
        children: [
          if (c.storageError) ...[
            InfoBanner(
              icon: Icons.error_outline_rounded,
              text: c.t('storage_error'),
              fg: dangerFg,
              bg: dangerBg,
              border: dangerBorder,
            ),
            const SizedBox(height: 16),
          ],
          Panel(
            color: vt.bg,
            borderColor: vt.border,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: vt.border),
                      ),
                      child: Icon(vt.icon, color: vt.fg, size: 24),
                    ),
                    StatusPill(
                      label: sourceLabel(c, a.source),
                      fg: vt.fg,
                      bg: surface,
                      border: vt.border,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  a.localized('verdict', c.language),
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: vt.fg,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  a.localized('observed_reason', c.language),
                  style: const TextStyle(
                    color: ink,
                    fontSize: 14.5,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          Heading(c.t('next_step')),
          Panel(
            borderColor: brandBorder,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: brandSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.directions_outlined,
                    color: brand,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    a.localized('one_next_step', c.language),
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: ink,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          IntrinsicHeight(
            child: SymmetricRow(
              left: OutlinedButton.icon(
                onPressed: _speak,
                icon: Icon(
                  _speaking ? Icons.stop_rounded : Icons.volume_up_outlined,
                  size: 18,
                ),
                label: Text(
                  c.t(_speaking ? 'stop' : 'read_aloud'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              right: OutlinedButton.icon(
                onPressed: () => guarded(context, () async {
                  await SharePlus.instance.share(
                    ShareParams(text: a.export(c.language), subject: 'Satark'),
                  );
                }),
                icon: const Icon(Icons.ios_share_rounded, size: 18),
                label: Text(
                  c.t('share_summary'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          if (a.data['partial_link_coverage'] == true) ...[
            const SizedBox(height: 14),
            InfoBanner(
              icon: Icons.info_outline_rounded,
              text: c.t('partial'),
              fg: warnFg,
              bg: warnBg,
              border: warnBorder,
            ),
          ],
          Heading(c.t('evidence')),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (evidence.isEmpty)
                  Text(
                    c.t('no_evidence'),
                    style: const TextStyle(color: muted, height: 1.5),
                  ),
                for (var i = 0; i < evidence.length; i++) ...[
                  if (i > 0) const Divider(height: 22),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.radar_rounded,
                          size: 18,
                          color: brand,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          (evidence[i]['label_${c.language}'] ??
                                  evidence[i]['label_en'] ??
                                  '')
                              .toString(),
                          style: const TextStyle(
                            color: ink,
                            fontSize: 14,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (quotes.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: surfaceSubtle,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < quotes.length; i++) ...[
                          if (i > 0) const SizedBox(height: 6),
                          Text(
                            '“${quotes[i]}”',
                            style: const TextStyle(
                              fontStyle: FontStyle.italic,
                              color: muted,
                              fontSize: 13.5,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (external.isNotEmpty) ...[
            Heading(c.t('external')),
            Panel(
              child: Column(
                children: [
                  for (var i = 0; i < external.length; i++) ...[
                    if (i > 0) const Divider(height: 22),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            external[i]['status'] == 'could_not_verify'
                                ? Icons.help_outline_rounded
                                : Icons.task_alt_rounded,
                            size: 18,
                            color: external[i]['status'] == 'could_not_verify'
                                ? warnFg
                                : safeFg,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            (external[i]['label_${c.language}'] ??
                                    external[i]['label_en'] ??
                                    '')
                                .toString(),
                            style: const TextStyle(
                              color: ink,
                              fontSize: 14,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (a.urls.isNotEmpty) ...[
            const SizedBox(height: 20),
            IntrinsicHeight(
              child: SymmetricRow(
                left: OutlinedButton.icon(
                  onPressed: () async {
                    final url = await _chooseWebsite();
                    if (url != null && context.mounted) {
                      await Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              WebsiteChecksPage(assessment: a, url: url),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.travel_explore_rounded, size: 18),
                  label: Text(
                    c.t('details'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                right: OutlinedButton.icon(
                  onPressed: blocked
                      ? null
                      : () => guarded(context, () async {
                          final url = await _chooseWebsite();
                          if (url == null || !context.mounted) return;
                          final uri = websiteUri(url);
                          if (uri == null ||
                              uri.userInfo.isNotEmpty ||
                              c.isBlocked(uri.toString())) {
                            throw const FormatException('invalid_input');
                          }
                          if (!await confirm(
                            context,
                            title: c.t('open_website'),
                            message: c.t('open_warning'),
                          )) {
                            return;
                          }
                          if (!await openOutsideSatark(uri)) {
                            throw const FormatException('request_failed');
                          }
                        }),
                  icon: Icon(
                    blocked ? Icons.block_rounded : Icons.open_in_new_rounded,
                    size: 18,
                  ),
                  label: Text(
                    c.t(blocked ? 'blocked' : 'open_website'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ],
          if (a.domains.isNotEmpty && !blocked) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => guarded(context, () async {
                if (!await confirm(
                  context,
                  title: c.t('block'),
                  message: '${c.t('block_scope')}\n\n${a.domains.join('\n')}',
                  destructive: true,
                )) {
                  return;
                }
                for (final domain in a.domains) {
                  await c.block(domain);
                }
              }),
              icon: const Icon(Icons.block_rounded, size: 18, color: dangerFg),
              label: Text(
                c.t('block'),
                style: const TextStyle(color: dangerFg),
              ),
            ),
          ] else if (blocked) ...[
            const SizedBox(height: 12),
            InfoBanner(
              icon: Icons.block_rounded,
              text: '${c.t('blocked')} · ${a.domains.join(', ')}',
              fg: dangerFg,
              bg: dangerBg,
              border: dangerBorder,
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _family,
            icon: const Icon(Icons.people_outline_rounded, size: 20),
            label: Text(c.t('family_request')),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: reportState == 'submitted' || _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    await guarded(context, () => c.report(a));
                    if (mounted) setState(() => _busy = false);
                  },
            icon: Icon(
              reportState == 'submitted'
                  ? Icons.check_circle_outline_rounded
                  : Icons.flag_outlined,
              size: 19,
            ),
            label: Text(
              c.t(reportState == null ? 'report' : 'report_$reportState'),
            ),
          ),
          Heading(c.t('redacted')),
          Panel(
            color: surfaceSubtle,
            borderColor: borderSubtle,
            child: SelectableText(
              a.preview,
              style: const TextStyle(color: muted, fontSize: 13.5, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

class WebsiteChecksPage extends StatefulWidget {
  final Assessment assessment;
  final String url;
  const WebsiteChecksPage({
    super.key,
    required this.assessment,
    required this.url,
  });
  @override
  State<WebsiteChecksPage> createState() => _WebsiteChecksPageState();
}

class _WebsiteChecksPageState extends State<WebsiteChecksPage> {
  final _cancel = CancelToken();
  final Map<String, Map<String, dynamic>> _steps = {};
  Map<String, dynamic>? _report;
  bool _finished = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    final c = AppScope.of(context);
    try {
      await for (final event in c.api.deepScan(
        widget.assessment,
        widget.url,
        _cancel,
      )) {
        if (!mounted) return;
        setState(() {
          if (event['final_report'] is Map) {
            _report = Map<String, dynamic>.from(event['final_report'] as Map);
          } else {
            _steps[(event['step'] ?? '').toString()] = event;
          }
        });
      }
    } catch (_) {
      /* Unavailable is shown explicitly below. */
    } finally {
      if (mounted) setState(() => _finished = true);
    }
  }

  @override
  void dispose() {
    _cancel.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final verdict = (_report?['verdict'] ?? 'could_not_verify').toString();
    final vt = verdictTheme(verdict);
    final host = Uri.tryParse(widget.url)?.host ?? '';
    final entries = _steps.entries.toList();

    return Scaffold(
      appBar: AppBar(title: Text(c.t('details'))),
      body: PageScroll(
        children: [
          PageHeader(
            title: host.isEmpty ? c.t('details') : host,
          ),
          if (!_finished) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: const LinearProgressIndicator(minHeight: 5),
            ),
          ],
          if (entries.isNotEmpty) ...[
            const SizedBox(height: 20),
            Panel(
              child: Column(
                children: [
                  for (var i = 0; i < entries.length; i++) ...[
                    if (i > 0) const Divider(height: 22),
                    _stepRow(c, entries[i].key, entries[i].value),
                  ],
                ],
              ),
            ),
          ],
          if (_finished) ...[
            const SizedBox(height: 20),
            Panel(
              color: vt.bg,
              borderColor: vt.border,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(vt.icon, color: vt.fg, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          c.t(
                            verdict == 'safe'
                                ? 'no_red_flags'
                                : verdict == 'could_not_verify'
                                ? 'unavailable'
                                : verdict,
                          ),
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: vt.fg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    c.t('open_warning'),
                    style: const TextStyle(
                      color: ink,
                      fontSize: 13.5,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            if (_report != null) ...[
              const SizedBox(height: 16),
              Panel(
                padding: EdgeInsets.zero,
                child: Theme(
                  data: Theme.of(context).copyWith(
                    dividerColor: Colors.transparent,
                  ),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 4,
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                    title: Text(
                      c.t('technical'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                        color: ink,
                      ),
                    ),
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: surfaceSubtle,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: SelectableText(
                          prettyJson(_report!),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: muted,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _stepRow(
    dynamic c,
    String key,
    Map<String, dynamic> step,
  ) {
    final status = (step['status'] ?? 'unavailable').toString();
    final isDone = status == 'completed';
    final isRunning = status == 'running';
    final statusLabel = c.t(
      status == 'could_not_verify' ? 'unavailable' : status,
    ) as String;
    return Row(
      children: [
        Icon(
          isDone
              ? Icons.check_circle_rounded
              : isRunning
              ? Icons.timelapse_rounded
              : Icons.help_outline_rounded,
          color: isDone
              ? safeFg
              : isRunning
              ? brand
              : muted,
          size: 20,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            c.t('step_$key') as String,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: ink,
              fontSize: 14,
            ),
          ),
        ),
        const SizedBox(width: 8),
        StatusPill(
          label: statusLabel,
          fg: isDone
              ? safeFg
              : isRunning
              ? brand
              : muted,
          bg: isDone
              ? safeBg
              : isRunning
              ? brandSoft
              : surfaceSubtle,
          border: isDone
              ? safeBorder
              : isRunning
              ? brandBorder
              : borderSubtle,
        ),
      ],
    );
  }
}
