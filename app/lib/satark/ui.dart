import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'controller.dart';
import 'models.dart';

// Neutral slate ramp
const ink = Color(0xFF0F172A);
const canvas = Color(0xFFF8FAFC);
const surface = Color(0xFFFFFFFF);
const surfaceSubtle = Color(0xFFF1F5F9);
const borderSubtle = Color(0xFFE2E8F0);
const borderStrong = Color(0xFFCBD5E1);
const muted = Color(0xFF475569);
const subtleText = Color(0xFF64748B);

// Brand accent (authoritative SaaS cobalt)
const brand = Color(0xFF1D4ED8);
const brandSoft = Color(0xFFEFF6FF);
const brandBorder = Color(0xFFBFDBFE);

// Semantic status tokens
const safeFg = Color(0xFF047857);
const safeBg = Color(0xFFECFDF5);
const safeBorder = Color(0xFFA7F3D0);

const warnFg = Color(0xFFB45309);
const warnBg = Color(0xFFFFFBEB);
const warnBorder = Color(0xFFFDE68A);

const dangerFg = Color(0xFFDC2626);
const dangerBg = Color(0xFFFEF2F2);
const dangerBorder = Color(0xFFFECACA);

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

class VerdictTheme {
  final Color fg;
  final Color bg;
  final Color border;
  final IconData icon;
  const VerdictTheme({
    required this.fg,
    required this.bg,
    required this.border,
    required this.icon,
  });
}

VerdictTheme verdictTheme(String verdict) => verdict == 'dangerous'
    ? const VerdictTheme(
        fg: dangerFg,
        bg: dangerBg,
        border: dangerBorder,
        icon: Icons.gpp_bad_outlined,
      )
    : verdict == 'suspicious'
    ? const VerdictTheme(
        fg: warnFg,
        bg: warnBg,
        border: warnBorder,
        icon: Icons.warning_amber_rounded,
      )
    : verdict == 'safe' || verdict == 'no_red_flags'
    ? const VerdictTheme(
        fg: safeFg,
        bg: safeBg,
        border: safeBorder,
        icon: Icons.verified_user_outlined,
      )
    : const VerdictTheme(
        fg: muted,
        bg: surfaceSubtle,
        border: borderStrong,
        icon: Icons.help_outline_rounded,
      );

Color verdictColor(String verdict) => verdictTheme(verdict).fg;

class PageScroll extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  const PageScroll({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(20, 20, 20, 40),
  });
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: padding,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

class Panel extends StatelessWidget {
  final Widget child;
  final Color? color;
  final Color? borderColor;
  final EdgeInsetsGeometry padding;
  const Panel({
    super.key,
    required this.child,
    this.color,
    this.borderColor,
    this.padding = const EdgeInsets.all(18),
  });
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: color ?? surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: borderColor ?? borderSubtle),
      boxShadow: color == null
          ? const [
              BoxShadow(
                color: Color(0x0A0F172A),
                blurRadius: 10,
                offset: Offset(0, 2),
              ),
            ]
          : null,
    ),
    child: Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(15),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class Heading extends StatelessWidget {
  final String text;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  const Heading(
    this.text, {
    super.key,
    this.trailing,
    this.padding = const EdgeInsets.only(top: 28, bottom: 12),
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: ink,
              letterSpacing: -0.2,
            ),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    ),
  );
}

class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: ink,
                letterSpacing: -0.4,
                height: 1.2,
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
      if (subtitle != null) ...[
        const SizedBox(height: 6),
        Text(
          subtitle!,
          style: const TextStyle(color: muted, fontSize: 14, height: 1.5),
        ),
      ],
    ],
  );
}

class StatusPill extends StatelessWidget {
  final String label;
  final Color fg;
  final Color bg;
  final Color border;
  final IconData? icon;
  final bool showDot;
  const StatusPill({
    super.key,
    required this.label,
    required this.fg,
    required this.bg,
    required this.border,
    this.icon,
    this.showDot = false,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
        ] else if (showDot) ...[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
        ),
      ],
    ),
  );
}

class SymmetricRow extends StatelessWidget {
  final Widget left;
  final Widget right;
  final double gap;
  const SymmetricRow({
    super.key,
    required this.left,
    required this.right,
    this.gap = 12,
  });
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(child: left),
      SizedBox(width: gap),
      Expanded(child: right),
    ],
  );
}

class InfoBanner extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color fg;
  final Color bg;
  final Color border;
  const InfoBanner({
    super.key,
    required this.icon,
    required this.text,
    this.fg = brand,
    this.bg = brandSoft,
    this.border = brandBorder,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: border),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 18, color: fg),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: fg, fontSize: 13, height: 1.45),
          ),
        ),
      ],
    ),
  );
}

void toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(text),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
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
  bool destructive = false,
}) async {
  final c = AppScope.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700, color: ink),
          ),
          content: SingleChildScrollView(
            child: Text(
              message,
              style: const TextStyle(color: muted, height: 1.5),
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(c.t('cancel')),
            ),
            FilledButton(
              style: destructive
                  ? FilledButton.styleFrom(backgroundColor: dangerFg)
                  : null,
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action ?? c.t('continue')),
            ),
          ],
        ),
      ) ??
      false;
}

String sourceLabel(SatarkController c, String source) {
  switch (source) {
    case 'voice':
      return c.t('voice');
    case 'screenshot':
      return c.t('screenshot');
    case 'qr':
      return c.t('source_qr');
    case 'sms':
      return c.t('source_sms');
    default:
      return c.t('source_message');
  }
}

class AssessmentTile extends StatelessWidget {
  final Assessment assessment;
  final VoidCallback onTap;
  final VoidCallback? onDelete;
  final bool showMeta;
  const AssessmentTile({
    super.key,
    required this.assessment,
    required this.onTap,
    this.onDelete,
    this.showMeta = false,
  });
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final a = assessment;
    final vt = verdictTheme(a.verdict);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: borderSubtle),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: vt.bg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: vt.border),
                  ),
                  child: Icon(vt.icon, color: vt.fg, size: 20),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.localized('verdict', c.language),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: ink,
                          fontSize: 15,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        a.preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: muted,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                      if (showMeta) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            StatusPill(
                              label: sourceLabel(c, a.source),
                              fg: muted,
                              bg: surfaceSubtle,
                              border: borderSubtle,
                            ),
                            Text(
                              a.created.toLocal().toString().substring(0, 16),
                              style: const TextStyle(
                                fontSize: 12,
                                color: subtleText,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (onDelete != null)
                  IconButton(
                    onPressed: onDelete,
                    tooltip: c.t('delete'),
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 20,
                      color: subtleText,
                    ),
                  )
                else
                  const Padding(
                    padding: EdgeInsets.only(top: 8, left: 4),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      color: subtleText,
                      size: 20,
                    ),
                  ),
              ],
            ),
          ),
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
      color: warnBg,
      borderColor: warnBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: warnBorder),
                ),
                child: const Icon(
                  Icons.offline_bolt_outlined,
                  color: warnFg,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  c.t('offline'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: ink,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            c.t('offline_note'),
            style: const TextStyle(
              color: warnFg,
              fontWeight: FontWeight.w600,
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            c.t('offline_steps'),
            style: const TextStyle(color: ink, fontSize: 13.5, height: 1.55),
          ),
        ],
      ),
    );
  }
}
