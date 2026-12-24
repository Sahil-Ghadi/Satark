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
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                c.t('details'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            for (var index = 0; index < urls.length; index++)
              ListTile(
                title: Text('${index + 1}. ${Uri.parse(urls[index]).host}'),
                subtitle: Text(
                  Uri.parse(urls[index]).path,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.pop(ctx, urls[index]),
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
    final reportState = c.reports[a.id];
    final blocked = a.domains.any(c.blockedDomains.contains);
    return Scaffold(
      appBar: AppBar(title: Text(c.t('result'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
        children: [
          if (c.storageError)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                c.t('storage_error'),
                style: const TextStyle(color: Colors.red),
              ),
            ),
          Panel(
            color: verdictColor(a.verdict).withValues(alpha: .09),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  a.risky ? Icons.warning_amber_rounded : Icons.shield_outlined,
                  color: verdictColor(a.verdict),
                  size: 36,
                ),
                const SizedBox(height: 16),
                Text(
                  a.localized('verdict', c.language),
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: verdictColor(a.verdict),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Text(a.localized('observed_reason', c.language)),
              ],
            ),
          ),
          Heading(c.t('next_step')),
          Panel(
            child: Text(
              a.localized('one_next_step', c.language),
              style: const TextStyle(fontSize: 18, height: 1.5),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _speak,
                icon: Icon(_speaking ? Icons.stop : Icons.volume_up_outlined),
                label: Text(c.t(_speaking ? 'stop' : 'read_aloud')),
              ),
              OutlinedButton.icon(
                onPressed: () => guarded(context, () async {
                  await SharePlus.instance.share(
                    ShareParams(text: a.export(c.language), subject: 'Satark'),
                  );
                }),
                icon: const Icon(Icons.ios_share),
                label: Text(c.t('share_summary')),
              ),
            ],
          ),
          if (a.data['partial_link_coverage'] == true) ...[
            const SizedBox(height: 12),
            Panel(color: const Color(0xFFFFEFCD), child: Text(c.t('partial'))),
          ],
          Heading(c.t('evidence')),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (a.items('text_evidence').isEmpty) Text(c.t('no_evidence')),
                for (final e in a.items('text_evidence'))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.search, size: 20, color: muted),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            (e['label_${c.language}'] ?? e['label_en'] ?? '')
                                .toString(),
                          ),
                        ),
                      ],
                    ),
                  ),
                for (final quote in a.data['quoted_evidence'] as List? ?? [])
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '“$quote”',
                      style: const TextStyle(fontStyle: FontStyle.italic),
                    ),
                  ),
              ],
            ),
          ),
          Heading(c.t('external')),
          Panel(
            child: Column(
              children: [
                for (final e in a.items('external_checks'))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          e['status'] == 'could_not_verify'
                              ? Icons.help_outline
                              : Icons.task_alt,
                          size: 20,
                          color: muted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            (e['label_${c.language}'] ?? e['label_en'] ?? '')
                                .toString(),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (a.urls.isNotEmpty) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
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
              icon: const Icon(Icons.travel_explore),
              label: Text(c.t('details')),
            ),
            OutlinedButton.icon(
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
              icon: const Icon(Icons.open_in_new),
              label: Text(c.t(blocked ? 'blocked' : 'open_website')),
            ),
          ],
          if (a.domains.isNotEmpty) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: blocked
                  ? null
                  : () => guarded(context, () async {
                      if (!await confirm(
                        context,
                        title: c.t('block'),
                        message:
                            '${c.t('block_scope')}\n\n${a.domains.join('\n')}',
                      )) {
                        return;
                      }
                      for (final domain in a.domains) {
                        await c.block(domain);
                      }
                    }),
              icon: const Icon(Icons.block),
              label: Text(c.t(blocked ? 'blocked' : 'block')),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _family,
            icon: const Icon(Icons.people_outline),
            label: Text(c.t('family_request')),
          ),
          OutlinedButton.icon(
            onPressed: reportState == 'submitted' || _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    await guarded(context, () => c.report(a));
                    if (mounted) setState(() => _busy = false);
                  },
            icon: const Icon(Icons.flag_outlined),
            label: Text(
              c.t(reportState == null ? 'report' : 'report_$reportState'),
            ),
          ),
          Heading(c.t('redacted')),
          SelectableText(a.preview),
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
    return Scaffold(
      appBar: AppBar(title: Text(c.t('details'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            Uri.tryParse(widget.url)?.host ?? '',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          if (!_finished) const LinearProgressIndicator(),
          for (final step in _steps.entries)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Panel(
                child: Row(
                  children: [
                    Icon(
                      step.value['status'] == 'completed'
                          ? Icons.task_alt
                          : step.value['status'] == 'running'
                          ? Icons.hourglass_empty
                          : Icons.help_outline,
                      color: ink,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.t('step_${step.key}'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            c.t(
                              step.value['status'] == 'could_not_verify'
                                  ? 'unavailable'
                                  : (step.value['status'] ?? 'unavailable')
                                        .toString(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_finished) ...[
            Heading(
              c.t(
                verdict == 'safe'
                    ? 'no_red_flags'
                    : verdict == 'could_not_verify'
                    ? 'unavailable'
                    : verdict,
              ),
            ),
            Text(c.t('open_warning')),
            if (_report != null)
              ExpansionTile(
                title: Text(c.t('technical')),
                children: [SelectableText(prettyJson(_report!))],
              ),
          ],
        ],
      ),
    );
  }
}
