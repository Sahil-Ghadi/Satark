import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import 'controller.dart';
import 'ui.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _watch = false;
  bool _sms = false;
  bool _camera = false;
  bool _mic = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _permissions());
  }

  Future<void> _permissions() async {
    if (kIsWeb) return;
    try {
      final watch =
          await DeviceBridge.invoke<bool>('getSmsMonitoring') ?? false;
      final sms = await Permission.sms.isGranted;
      final camera = await Permission.camera.isGranted;
      final mic = await Permission.microphone.isGranted;
      if (mounted) {
        setState(() {
          _watch = watch;
          _sms = sms;
          _camera = camera;
          _mic = mic;
        });
      }
    } catch (_) {
      /* No permission request is made just by opening settings. */
    }
  }

  Future<void> _server() async {
    final c = AppScope.of(context);
    final input = TextEditingController(text: c.server);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        scrollable: true,
        title: Text(
          c.t('server'),
          style: const TextStyle(fontWeight: FontWeight.w700, color: ink),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              c.t('server_note'),
              style: const TextStyle(color: muted, fontSize: 13.5, height: 1.5),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: input,
              autocorrect: false,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: c.t('server')),
            ),
          ],
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(c.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, input.text),
            child: Text(c.t('save')),
          ),
        ],
      ),
    );
    input.dispose();
    if (value == null || !mounted) return;
    await guarded(context, () => c.setServer(value));
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return PageScroll(
      children: [
        PageHeader(title: c.t('settings')),
        Heading(c.t('appearance')),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                key: ValueKey(c.language),
                initialValue: c.language,
                decoration: InputDecoration(labelText: c.t('language')),
                items: const [
                  DropdownMenuItem(value: 'hi', child: Text('हिन्दी')),
                  DropdownMenuItem(value: 'mr', child: Text('मराठी')),
                  DropdownMenuItem(value: 'en', child: Text('English')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    c.language = value;
                    c.persist();
                  }
                },
              ),
              const SizedBox(height: 12),
              const Divider(),
              SwitchListTile(
                contentPadding: const EdgeInsets.only(top: 6),
                title: Text(
                  c.t('large_text'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: ink,
                    fontSize: 14.5,
                  ),
                ),
                value: c.largeText,
                onChanged: (v) {
                  c.largeText = v;
                  c.persist();
                },
              ),
            ],
          ),
        ),
        Heading(
          c.t('capabilities'),
          trailing: IconButton(
            onPressed: () async {
              await c.refreshConnection();
              await _permissions();
            },
            icon: const Icon(Icons.refresh_rounded, size: 20, color: muted),
            tooltip: c.t('refresh'),
          ),
        ),
        Panel(
          child: Column(
            children: [
              _statusRow(
                c.t(c.connected == true ? 'connected' : 'disconnected'),
                c.connected == true,
                c.t(c.connected == true ? 'status_ready' : 'status_off'),
              ),
              const Divider(height: 20),
              _statusRow(
                c.t('models'),
                c.capabilities['models_ready'] == true,
                c.t(
                  c.capabilities['models_ready'] == true
                      ? 'status_ready'
                      : 'status_off',
                ),
              ),
              const Divider(height: 20),
              _statusRow(
                c.t('cloud'),
                c.capabilities['cloud_configured'] == true,
                c.t(
                  c.capabilities['cloud_configured'] == true
                      ? 'status_ready'
                      : 'status_off',
                ),
              ),
              if (!kIsWeb) ...[
                const Divider(height: 20),
                _statusRow(
                  c.t('sms'),
                  _sms,
                  c.t(_sms ? 'status_granted' : 'status_not_granted'),
                ),
                const Divider(height: 20),
                _statusRow(
                  c.t('qr'),
                  _camera,
                  c.t(_camera ? 'status_granted' : 'status_not_granted'),
                ),
                const Divider(height: 20),
                _statusRow(
                  c.t('voice'),
                  _mic,
                  c.t(_mic ? 'status_granted' : 'status_not_granted'),
                ),
              ],
            ],
          ),
        ),
        if (!kIsWeb) ...[
          const SizedBox(height: 14),
          Panel(
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                c.t('sms_watch'),
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: ink,
                  fontSize: 14.5,
                ),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  c.t('sms_watch_note'),
                  style: const TextStyle(color: muted, fontSize: 13, height: 1.45),
                ),
              ),
              value: _watch,
              onChanged: (value) => guarded(context, () async {
                final enabled =
                    await DeviceBridge.invoke<bool>('configureSmsMonitoring', {
                      'enabled': value,
                    }) ??
                    false;
                if (mounted) setState(() => _watch = enabled);
                await _permissions();
              }),
            ),
          ),
        ],
        Heading(c.t('server')),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: surfaceSubtle,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: SelectableText(
                        c.server,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          color: ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: _server,
                    child: Text(c.t('edit')),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                c.t('server_note'),
                style: const TextStyle(color: muted, fontSize: 13, height: 1.45),
              ),
            ],
          ),
        ),
        Heading(c.t('privacy_data')),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<int>(
                initialValue: c.retentionDays,
                decoration: InputDecoration(labelText: c.t('retention')),
                items: [
                  for (final days in [7, 30, 90])
                    DropdownMenuItem(
                      value: days,
                      child: Text('$days ${c.t('days')}'),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) {
                    c.retentionDays = v;
                    c.persist();
                  }
                },
              ),
              const SizedBox(height: 12),
              Text(
                c.t('storage_note'),
                style: const TextStyle(color: muted, fontSize: 13, height: 1.5),
              ),
              if (c.storageError) ...[
                const SizedBox(height: 10),
                InfoBanner(
                  icon: Icons.error_outline_rounded,
                  text: c.t('storage_error'),
                  fg: dangerFg,
                  bg: dangerBg,
                  border: dangerBorder,
                ),
              ],
              if (c.reports.containsValue('queued')) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => guarded(context, c.retryReports),
                  icon: const Icon(Icons.sync_rounded, size: 18),
                  label: Text(c.t('retry_reports')),
                ),
              ],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  if (await confirm(
                    context,
                    title: c.t('delete_all'),
                    message: c.t('storage_note'),
                    action: c.t('delete'),
                    destructive: true,
                  )) {
                    await c.clearHistory();
                  }
                },
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: dangerFg,
                ),
                label: Text(
                  c.t('delete_all'),
                  style: const TextStyle(color: dangerFg),
                ),
              ),
            ],
          ),
        ),
        Heading(c.t('blocked')),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                c.t('block_scope'),
                style: const TextStyle(color: muted, fontSize: 13, height: 1.45),
              ),
              const SizedBox(height: 12),
              if (c.blockedDomains.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    c.t('no_blocked'),
                    style: const TextStyle(color: subtleText, fontSize: 13),
                  ),
                )
              else
                for (var i = 0; i < c.blockedDomains.length; i++) ...[
                  if (i > 0) const Divider(height: 16),
                  Row(
                    children: [
                      const Icon(
                        Icons.block_rounded,
                        size: 16,
                        color: dangerFg,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          c.blockedDomains.elementAt(i),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13.5,
                            color: ink,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            c.unblock(c.blockedDomains.elementAt(i)),
                        child: Text(c.t('unblock')),
                      ),
                    ],
                  ),
                ],
            ],
          ),
        ),
        Heading(c.t('limitations_title')),
        Panel(
          color: surfaceSubtle,
          borderColor: borderSubtle,
          child: Text(
            c.t('limitations_body'),
            style: const TextStyle(color: muted, fontSize: 13.5, height: 1.55),
          ),
        ),
        Heading(c.t('support')),
        Material(
          color: surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: borderSubtle),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 6,
            ),
            leading: Container(
              width: 38,
              height: 38,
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
            title: Text(
              c.t('help'),
              style: const TextStyle(fontWeight: FontWeight.w700, color: ink),
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: subtleText,
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const HelpPage()),
            ),
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'Satark · सतर्क',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: subtleText,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _statusRow(String title, bool active, String statusText) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: ink,
          ),
        ),
      ),
      const SizedBox(width: 8),
      StatusPill(
        label: statusText,
        fg: active ? safeFg : muted,
        bg: active ? safeBg : surfaceSubtle,
        border: active ? safeBorder : borderSubtle,
        showDot: active,
      ),
    ],
  );
}

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final guides = <(String, String, IconData, Color, Color, Color)>[
      (
        'clicked',
        'help_clicked',
        Icons.link_off_rounded,
        warnFg,
        warnBg,
        warnBorder,
      ),
      (
        'shared_secret',
        'help_secret',
        Icons.password_rounded,
        dangerFg,
        dangerBg,
        dangerBorder,
      ),
      (
        'sent_money',
        'help_money',
        Icons.account_balance_outlined,
        dangerFg,
        dangerBg,
        dangerBorder,
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(c.t('help'))),
      body: PageScroll(
        children: [
          for (var i = 0; i < guides.length; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: guides[i].$5,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: guides[i].$6),
                        ),
                        child: Icon(
                          guides[i].$3,
                          color: guides[i].$4,
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          c.t(guides[i].$1),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: ink,
                            fontSize: 15.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    c.t(guides[i].$2),
                    style: const TextStyle(
                      color: muted,
                      fontSize: 14,
                      height: 1.55,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 22),
          FilledButton.icon(
            onPressed: () => guarded(context, () async {
              if (!await openOutsideSatark(
                Uri.parse('https://cybercrime.gov.in/'),
              )) {
                throw const FormatException('request_failed');
              }
            }),
            icon: const Icon(Icons.open_in_new_rounded, size: 19),
            label: Text(c.t('official_portal')),
          ),
        ],
      ),
    );
  }
}
