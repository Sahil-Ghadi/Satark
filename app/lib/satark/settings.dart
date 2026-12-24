import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import 'models.dart';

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
  Future<Map<String, dynamic>>? _metrics;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _permissions());
  }

  Future<void> _permissions() async {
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
        scrollable: true,
        title: Text(c.t('server')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(c.t('server_note')),
            const SizedBox(height: 16),
            TextField(
              controller: input,
              autocorrect: false,
              keyboardType: TextInputType.url,
            ),
          ],
        ),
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
      children: [
        Text(
          c.t('settings'),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        Heading(c.t('language')),
        DropdownButtonFormField<String>(
          key: ValueKey(c.language),
          initialValue: c.language,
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
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(c.t('large_text')),
          value: c.largeText,
          onChanged: (v) {
            c.largeText = v;
            c.persist();
          },
        ),
        Heading(c.t('server')),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(c.server),
              const SizedBox(height: 8),
              Text(c.t('server_note')),
              TextButton(onPressed: _server, child: Text(c.t('settings'))),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(child: Heading(c.t('capabilities'))),
            IconButton(
              onPressed: () async {
                await c.refreshConnection();
                await _permissions();
              },
              icon: const Icon(Icons.refresh),
              tooltip: c.t('refresh'),
            ),
          ],
        ),
        Panel(
          child: Column(
            children: [
              _cap(
                c.t(c.connected == true ? 'connected' : 'disconnected'),
                c.connected == true,
              ),
              _cap(c.t('models'), c.capabilities['models_ready'] == true),
              _cap(c.t('cloud'), c.capabilities['cloud_configured'] == true),
              _cap(c.t('sms'), _sms),
              _cap(c.t('qr'), _camera),
              _cap(c.t('voice'), _mic),
              const SizedBox(height: 8),
              Text(c.t('open_warning'), style: const TextStyle(color: muted)),
            ],
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(c.t('sms_watch')),
          subtitle: Text(c.t('sms_watch_note')),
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
        Heading(c.t('retention')),
        DropdownButtonFormField<int>(
          initialValue: c.retentionDays,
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
        Text(c.t('storage_note')),
        if (c.storageError)
          Text(c.t('storage_error'), style: const TextStyle(color: Colors.red)),
        TextButton.icon(
          onPressed: () async {
            if (await confirm(
              context,
              title: c.t('delete_all'),
              message: c.t('storage_note'),
              action: c.t('delete'),
            )) {
              await c.clearHistory();
            }
          },
          icon: const Icon(Icons.delete_outline),
          label: Text(c.t('delete')),
        ),
        if (c.reports.containsValue('queued'))
          TextButton(
            onPressed: () => guarded(context, c.retryReports),
            child: Text(c.t('retry_reports')),
          ),
        Heading(c.t('blocked')),
        Text(c.t('block_scope')),
        for (final domain in c.blockedDomains)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(domain),
            trailing: TextButton(
              onPressed: () => c.unblock(domain),
              child: Text(c.t('unblock')),
            ),
          ),
        const SizedBox(height: 20),
        OutlinedButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const HelpPage()),
          ),
          child: Text(c.t('help')),
        ),
        const SizedBox(height: 16),
        ExpansionTile(
          title: Text(c.t('development_metrics')),
          subtitle: Text(c.t('development_note')),
          onExpansionChanged: (open) {
            if (open && _metrics == null) {
              setState(() => _metrics = c.api.request('/v1/metrics'));
            }
          },
          children: [
            if (_metrics != null)
              FutureBuilder<Map<String, dynamic>>(
                future: _metrics,
                builder: (context, snapshot) {
                  if (snapshot.hasError) return Text(c.t('request_failed'));
                  if (!snapshot.hasData) return const LinearProgressIndicator();
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(prettyJson(snapshot.data!)),
                  );
                },
              ),
          ],
        ),
        const Text(
          'Satark · सतर्क',
          textAlign: TextAlign.center,
          style: TextStyle(color: muted),
        ),
      ],
    );
  }

  Widget _cap(String title, bool available) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      children: [
        Icon(
          available ? Icons.check_circle_outline : Icons.help_outline,
          color: available ? ink : muted,
          size: 22,
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(title)),
      ],
    ),
  );
}

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(c.t('help'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          for (final pair in [
            ('clicked', 'help_clicked'),
            ('shared_secret', 'help_secret'),
            ('sent_money', 'help_money'),
          ]) ...[Heading(c.t(pair.$1)), Panel(child: Text(c.t(pair.$2)))],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => guarded(context, () async {
              if (!await openOutsideSatark(
                Uri.parse('https://cybercrime.gov.in/'),
              )) {
                throw const FormatException('request_failed');
              }
            }),
            icon: const Icon(Icons.open_in_new),
            label: Text(c.t('official_portal')),
          ),
        ],
      ),
    );
  }
}
