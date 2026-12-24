import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'ui.dart';

class FamilyPage extends StatefulWidget {
  final String? initialCode;
  final bool standalone;
  const FamilyPage({super.key, this.initialCode, this.standalone = false});
  @override
  State<FamilyPage> createState() => _FamilyPageState();
}

class _FamilyPageState extends State<FamilyPage> with WidgetsBindingObserver {
  final _input = TextEditingController();
  Map<String, dynamic>? _incoming;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.initialCode != null) {
      _input.text = widget.initialCode!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _open());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _input.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final c = AppScope.of(context);
    for (final request in c.familyRequests.take(10)) {
      if (request['server'] != null && request['server'] != c.server) continue;
      try {
        await c.refreshFamily(request);
      } catch (_) {
        /* Existing status is not invented or advanced. */
      }
    }
  }

  String? _code() {
    final raw = _input.text.trim();
    final uri = Uri.tryParse(raw);
    final code =
        uri?.scheme == 'satark' &&
            uri?.host == 'family' &&
            uri!.pathSegments.length == 1
        ? uri.pathSegments.first
        : raw;
    return RegExp(r'^[A-Za-z0-9_-]{8,100}$').hasMatch(code) ? code : null;
  }

  Future<void> _open() async {
    final c = AppScope.of(context);
    final code = _code();
    if (code == null) {
      toast(context, c.t('invalid_input'));
      return;
    }
    setState(() => _busy = true);
    await guarded(context, () async {
      final data = await c.api.request(
        '/v1/guardian/share/${Uri.encodeComponent(code)}',
      );
      if (mounted) setState(() => _incoming = data);
    });
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _ack(String action) async {
    final c = AppScope.of(context);
    final id = _incoming?['share_id'];
    if (id == null) return;
    setState(() => _busy = true);
    await guarded(context, () async {
      final ack = await c.api.request(
        '/v1/guardian/share/${Uri.encodeComponent(id.toString())}/ack',
        method: 'POST',
        data: {'action': action},
      );
      if (mounted) setState(() => _incoming!.addAll(ack));
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final body = ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
      children: [
        Text(c.t('family'), style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 10),
        Text(c.t('family_intro')),
        const SizedBox(height: 20),
        TextField(
          controller: _input,
          autocorrect: false,
          decoration: InputDecoration(labelText: c.t('family_code')),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _open,
          icon: const Icon(Icons.mark_email_read_outlined),
          label: Text(c.t('open_request')),
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_incoming != null) ...[
          const SizedBox(height: 20),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (_incoming!['verdict_${c.language}'] ??
                          _incoming!['verdict_en'])
                      .toString(),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Text(
                  (_incoming!['requested_action_${c.language}'] ??
                          _incoming!['requested_action_en'])
                      .toString(),
                ),
                const SizedBox(height: 12),
                Text(
                  (_incoming!['one_next_step_${c.language}'] ??
                          _incoming!['one_next_step_en'])
                      .toString(),
                ),
                const SizedBox(height: 12),
                Text(c.t((_incoming!['status'] ?? 'viewed').toString())),
                if (_incoming!['status'] != 'acknowledged') ...[
                  const SizedBox(height: 12),
                  for (final action in [
                    'will_call',
                    'do_not_open',
                    'will_check',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => _ack(action),
                        child: Text(c.t(action)),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
        Row(
          children: [
            Expanded(child: Heading(c.t('created_requests'))),
            IconButton(
              onPressed: _refresh,
              tooltip: c.t('refresh'),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (c.familyRequests.isEmpty) Text(c.t('no_requests')),
        for (final request in c.familyRequests)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.t((request['status'] ?? 'shared').toString()),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (request['ack_action'] != null)
                    Text(c.t(request['ack_action'].toString())),
                  const SizedBox(height: 8),
                  SelectableText(request['share_id'].toString()),
                  if (request['server'] != null &&
                      request['server'] != c.server)
                    Text('${c.t('server')}: ${request['server']}'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: () => guarded(context, () async {
                          await SharePlus.instance.share(
                            ShareParams(
                              text:
                                  '${request['summary']}\n${request['share_path']}\n${c.t('family_intro')}',
                            ),
                          );
                        }),
                        icon: const Icon(Icons.ios_share),
                        label: Text(c.t('share')),
                      ),
                      if (!{'revoked', 'expired'}.contains(request['status']))
                        TextButton(
                          onPressed: () => guarded(context, () async {
                            if (request['server'] != null &&
                                request['server'] != c.server) {
                              throw const FormatException('server_invalid');
                            }
                            await c.revokeFamily(request);
                          }),
                          child: Text(c.t('revoke')),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
    return widget.standalone
        ? Scaffold(
            appBar: AppBar(title: Text(c.t('family'))),
            body: body,
          )
        : body;
  }
}
