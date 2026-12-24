import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'controller.dart';
import 'models.dart';

const ink = Color(0xFF123E35);
const canvas = Color(0xFFF5F4EE);
const muted = Color(0xFF5D6964);

Future<bool> openOutsideSatark(Uri uri) async {
  final result = await DeviceBridge.invoke<bool>(
    uri.scheme == 'upi' ? 'openPayment' : 'openWebsite',
    {'url': uri.toString()},
  );
  return result ?? await launchUrl(uri, mode: LaunchMode.externalApplication);
}

class AppScope extends InheritedNotifier<SatarkController> {
  const AppScope({
    super.key,
    required SatarkController controller,
    required super.child,
  }) : super(notifier: controller);
  static SatarkController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

class Panel extends StatelessWidget {
  final Widget child;
  final Color? color;
  const Panel({super.key, required this.child, this.color});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: color ?? Colors.white,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: Colors.black.withValues(alpha: .06)),
    ),
    child: child,
  );
}

class Heading extends StatelessWidget {
  final String text;
  const Heading(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

void toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
  );
}

Future<void> guarded(BuildContext context, Future<void> Function() work) async {
  final c = AppScope.of(context);
  try {
    await work();
  } catch (e) {
    if (!context.mounted) return;
    final key = e is FormatException
        ? e.message
        : e is ApiFailure && e.status == 410
        ? 'expired'
        : 'request_failed';
    toast(context, c.t(key));
  }
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  String? action,
}) async {
  final c = AppScope.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(message)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(c.t('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action ?? c.t('continue')),
            ),
          ],
        ),
      ) ??
      false;
}

Color verdictColor(String verdict) => verdict == 'dangerous'
    ? const Color(0xFF992F2B)
    : verdict == 'suspicious'
    ? const Color(0xFF80520C)
    : verdict == 'safe' || verdict == 'no_red_flags'
    ? ink
    : muted;

class AssessmentTile extends StatelessWidget {
  final Assessment assessment;
  final VoidCallback onTap;
  const AssessmentTile({
    super.key,
    required this.assessment,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final a = assessment;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: ListTile(
          minVerticalPadding: 16,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          leading: Icon(
            a.risky ? Icons.warning_amber_rounded : Icons.fact_check_outlined,
            color: verdictColor(a.verdict),
          ),
          title: Text(
            a.localized('verdict', c.language),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            a.preview,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      ),
    );
  }
}

class SafetyGuide extends StatelessWidget {
  const SafetyGuide({super.key});
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Panel(
      color: const Color(0xFFEFEDDF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.offline_bolt_outlined, color: ink),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  c.t('offline'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(c.t('offline_note')),
          const SizedBox(height: 10),
          Text(c.t('offline_steps')),
        ],
      ),
    );
  }
}
