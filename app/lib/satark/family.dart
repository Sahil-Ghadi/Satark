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

  StatusPill _statusPill(String status, String label) {
    switch (status) {
      case 'acknowledged':
        return StatusPill(
          label: label,
          fg: safeFg,
          bg: safeBg,
          border: safeBorder,
          showDot: true,
        );
      case 'viewed':
        return StatusPill(
          label: label,
          fg: warnFg,
          bg: warnBg,
          border: warnBorder,
          showDot: true,
        );
      case 'revoked':
      case 'expired':
        return StatusPill(
          label: label,
          fg: muted,
          bg: surfaceSubtle,
          border: borderSubtle,
        );
      default:
        return StatusPill(
          label: label,
          fg: brand,
          bg: brandSoft,
          border: brandBorder,
          showDot: true,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final body = PageScroll(
      children: [
        PageHeader(title: c.t('family'), subtitle: c.t('family_intro')),
        const SizedBox(height: 18),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _input,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: c.t('family_code'),
                  prefixIcon: const Icon(Icons.key_outlined, size: 19),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _busy ? null : _open,
                icon: const Icon(Icons.mark_email_read_outlined, size: 19),
                label: Text(c.t('open_request')),
              ),
              if (_busy) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: const LinearProgressIndicator(minHeight: 4),
                ),
              ],
            ],
          ),
        ),
        if (_incoming != null) ...[
          const SizedBox(height: 18),
          Panel(
            borderColor: brandBorder,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        (_incoming!['verdict_${c.language}'] ??
                                _incoming!['verdict_en'])
                            .toString(),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700, color: ink),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _statusPill(
                      (_incoming!['status'] ?? 'viewed').toString(),
                      c.t((_incoming!['status'] ?? 'viewed').toString()),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  (_incoming!['requested_action_${c.language}'] ??
                          _incoming!['requested_action_en'])
                      .toString(),
                  style: const TextStyle(color: ink, fontSize: 14, height: 1.5),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    (_incoming!['one_next_step_${c.language}'] ??
                            _incoming!['one_next_step_en'])
                        .toString(),
                    style: const TextStyle(
                      color: muted,
                      fontSize: 13.5,
                      height: 1.45,
                    ),
                  ),
                ),
                if (_incoming!['status'] != 'acknowledged') ...[
                  const SizedBox(height: 14),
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
        Heading(
          c.t('created_requests'),
          trailing: IconButton(
            onPressed: _refresh,
            tooltip: c.t('refresh'),
            icon: const Icon(Icons.refresh_rounded, size: 20, color: muted),
          ),
        ),
        if (c.familyRequests.isEmpty)
          Panel(
            color: surfaceSubtle,
            borderColor: borderSubtle,
            child: Row(
              children: [
                const Icon(
                  Icons.people_outline_rounded,
                  size: 20,
                  color: subtleText,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    c.t('no_requests'),
                    style: const TextStyle(color: muted, fontSize: 14),
                  ),
                ),
              ],
            ),
          )
        else
          for (final request in c.familyRequests)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        _statusPill(
                          (request['status'] ?? 'shared').toString(),
                          c.t((request['status'] ?? 'shared').toString()),
                        ),
                        if (request['ack_action'] != null) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              c.t(request['ack_action'].toString()),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: safeFg,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: surfaceSubtle,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: SelectableText(
                        request['share_id'].toString(),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          color: ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (request['server'] != null &&
                        request['server'] != c.server) ...[
                      const SizedBox(height: 8),
                      Text(
                        '${c.t('server')}: ${request['server']}',
                        style: const TextStyle(fontSize: 12, color: subtleText),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (!{'revoked', 'expired'}.contains(request['status']))
                      IntrinsicHeight(
                        child: SymmetricRow(
                          left: OutlinedButton.icon(
                            onPressed: () => guarded(context, () async {
                              await SharePlus.instance.share(
                                ShareParams(
                                  text:
                                      '${request['summary']}\n${request['share_path']}\n${c.t('family_intro')}',
                                ),
                              );
                            }),
                            icon: const Icon(Icons.ios_share_rounded, size: 17),
                            label: Text(
                              c.t('share'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          right: OutlinedButton.icon(
                            onPressed: () => guarded(context, () async {
                              if (request['server'] != null &&
                                  request['server'] != c.server) {
                                throw const FormatException('server_invalid');
                              }
                              await c.revokeFamily(request);
                            }),
                            icon: const Icon(
                              Icons.cancel_outlined,
                              size: 17,
                              color: dangerFg,
                            ),
                            label: Text(
                              c.t('revoke'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: dangerFg),
                            ),
                          ),
                        ),
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: () => guarded(context, () async {
                          await SharePlus.instance.share(
                            ShareParams(
                              text:
                                  '${request['summary']}\n${request['share_path']}\n${c.t('family_intro')}',
                            ),
                          );
                        }),
                        icon: const Icon(Icons.ios_share_rounded, size: 17),
                        label: Text(c.t('share')),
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
