import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/models/scan_result.dart';

class WarningGateScreen extends StatefulWidget {
  final ScanResult result;

  const WarningGateScreen({super.key, required this.result});

  @override
  State<WarningGateScreen> createState() => _WarningGateScreenState();
}

class _WarningGateScreenState extends State<WarningGateScreen> {
  bool _confirmedRisk = false;
  bool _showDetails = false;

  Future<void> _proceedAnyway() async {
    final target = widget.result.target.trim();
    final urlString = target.startsWith('http://') || target.startsWith('https://')
        ? target
        : 'https://$target';
    final uri = Uri.tryParse(urlString);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final res = widget.result;
    final isDangerous = res.verdict == Verdict.dangerous;
    final accentColor = isDangerous ? const Color(0xFFFF334B) : const Color(0xFFF59E0B);
    final riskPercent = (res.riskScore * 100).toInt();

    return Scaffold(
      backgroundColor: const Color(0xFF0F0B0E),
      body: Stack(
        children: [
          // Ambient background glow
          Positioned(
            top: -120,
            left: MediaQuery.of(context).size.width / 2 - 160,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    accentColor.withValues(alpha: 0.22),
                    accentColor.withValues(alpha: 0.04),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // Top App Bar / Dismiss
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.shield_rounded, size: 14, color: accentColor),
                            const SizedBox(width: 6),
                            const Text(
                              "PHISHGUARD GATE",
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.white70),
                        tooltip: "Close & Return to Safety",
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const SizedBox(height: 12),

                        // Animated Shield Pulse Container
                        Container(
                          width: 88,
                          height: 88,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: accentColor.withValues(alpha: 0.12),
                            border: Border.all(
                              color: accentColor.withValues(alpha: 0.35),
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: accentColor.withValues(alpha: 0.3),
                                blurRadius: 28,
                                spreadRadius: 4,
                              ),
                            ],
                          ),
                          child: Center(
                            child: Icon(
                              isDangerous ? Icons.gpp_bad_rounded : Icons.gpp_maybe_rounded,
                              color: accentColor,
                              size: 46,
                            ),
                          ),
                        ),

                        const SizedBox(height: 18),

                        // Status Badge
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: accentColor.withValues(alpha: 0.4)),
                          ),
                          child: Text(
                            isDangerous ? "CRITICAL THREAT BLOCKED" : "SUSPICIOUS DESTINATION",
                            style: TextStyle(
                              color: accentColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.5,
                            ),
                          ),
                        ),

                        const SizedBox(height: 10),

                        const Text(
                          "Pre-Redirect Interception",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),

                        const SizedBox(height: 6),

                        const Text(
                          "This link was blocked before reaching your browser to protect your accounts and credentials.",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF9E9E9E),
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),

                        const SizedBox(height: 20),

                        // Threat Information Card (Glassmorphism Dark)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFF191316),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: accentColor.withValues(alpha: 0.3),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.4),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Card Header with Risk Score Tag
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Icons.link_off_rounded, size: 16, color: accentColor),
                                      const SizedBox(width: 6),
                                      const Text(
                                        "TARGET DESTINATION",
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFFB0B0B0),
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.1,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: accentColor.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      "$riskPercent% Risk",
                                      style: TextStyle(
                                        color: accentColor,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 10),

                              // URL Box with monospaced text & copy hint
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                                ),
                                child: SelectableText(
                                  res.target,
                                  style: const TextStyle(
                                    fontFamily: "monospace",
                                    color: Color(0xFFFF8595),
                                    fontSize: 12,
                                    height: 1.35,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),

                              const SizedBox(height: 14),

                              // AI Explanation Banner
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    margin: const EdgeInsets.only(top: 2),
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: accentColor.withValues(alpha: 0.15),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(Icons.info_outline_rounded, size: 14, color: accentColor),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      res.explanation.isNotEmpty
                                          ? res.explanation
                                          : "Deceptive link matching known phishing and credential harvesting patterns.",
                                      style: const TextStyle(
                                        color: Color(0xFFE2E2E2),
                                        fontSize: 13,
                                        height: 1.45,
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                              if (res.signals.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                InkWell(
                                  onTap: () => setState(() => _showDetails = !_showDetails),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 4),
                                    child: Row(
                                      children: [
                                        Text(
                                          _showDetails ? "Hide detected signals" : "View detected signals (${res.signals.length})",
                                          style: TextStyle(
                                            color: accentColor,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Icon(
                                          _showDetails ? Icons.expand_less : Icons.expand_more,
                                          size: 16,
                                          color: accentColor,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (_showDetails) ...[
                                  const SizedBox(height: 8),
                                  ...res.signals.map(
                                    (sig) => Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Icon(Icons.warning_amber_rounded, size: 13, color: accentColor),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              sig.detail.isNotEmpty ? sig.detail : sig.name,
                                              style: const TextStyle(
                                                color: Color(0xFFB5B5B5),
                                                fontSize: 12,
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
                        ),

                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),

                // Bottom Action Buttons Area (Fixed Sticky)
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F0B0E),
                    border: Border(
                      top: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Recommended Action: Block & Safe Exit
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: const Color(0xFF062A1F),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () => Navigator.pop(context),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.shield_rounded, size: 20),
                              SizedBox(width: 8),
                              Text(
                                "Block & Return to Safety",
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),

                      // Confirmation Checkbox
                      Theme(
                        data: Theme.of(context).copyWith(
                          unselectedWidgetColor: const Color(0xFF5A5A5A),
                        ),
                        child: CheckboxListTile(
                          value: _confirmedRisk,
                          onChanged: (val) => setState(() => _confirmedRisk = val ?? false),
                          activeColor: accentColor,
                          checkColor: Colors.white,
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            "I understand this site poses severe financial & identity theft risk.",
                            style: TextStyle(
                              color: Color(0xFF9E9E9E),
                              fontSize: 11.5,
                              height: 1.3,
                            ),
                          ),
                          controlAffinity: ListTileControlAffinity.leading,
                        ),
                      ),

                      const SizedBox(height: 4),

                      // Bypass Button
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _confirmedRisk ? accentColor : const Color(0xFF6B6B6B),
                            side: BorderSide(
                              color: _confirmedRisk ? accentColor.withValues(alpha: 0.6) : Colors.white.withValues(alpha: 0.12),
                              width: 1,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _confirmedRisk ? _proceedAnyway : null,
                          child: Text(
                            "Proceed Anyway (Unsafe)",
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: _confirmedRisk ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

