import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/models/scan_result.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/scan_provider.dart';
import 'widgets/deep_scan_modal.dart';
import 'widgets/verdict_ring.dart';

class ResultScreen extends ConsumerStatefulWidget {
  final ScanResult result;

  const ResultScreen({super.key, required this.result});

  @override
  ConsumerState<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends ConsumerState<ResultScreen> {
  bool _isReported = false;

  Future<void> _handleReport() async {
    final success = await ref
        .read(scanProvider.notifier)
        .reportThreat(widget.result.scanId, "phishing");
    if (mounted) {
      setState(() => _isReported = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success
              ? "Threat reported to PhishGuard Community Intelligence."
              : "Report logged locally."),
          backgroundColor: AppColors.primaryDark,
        ),
      );
    }
  }

  Future<void> _handleProceedAnyway() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Bypassing Protection?", style: TextStyle(color: Color(0xFFE11D48), fontWeight: FontWeight.w800)),
        content: const Text(
          "This destination has been flagged as high risk. Opening it may expose your credentials or financial accounts.\n\nAre you sure you want to proceed?",
          style: TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Go Back to Safety", style: TextStyle(color: Color(0xFF141414), fontWeight: FontWeight.w700)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE11D48),
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Proceed Anyway"),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final uri = Uri.tryParse(widget.result.target);
      if (uri != null && await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final res = widget.result;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textPrimary, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          "Assessment Report",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 18,
            letterSpacing: -0.4,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(_isReported ? Icons.check_circle_rounded : Icons.report_problem_outlined),
            color: _isReported ? const Color(0xFF15803D) : const Color(0xFFE11D48),
            tooltip: "Report Threat",
            onPressed: _isReported ? null : _handleReport,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ----------------------------------------------------
            // 1. Hero Verdict Arch Gauge Card (BizLink Style)
            // ----------------------------------------------------
            VerdictRing(
              verdict: res.verdict,
              riskScore: res.riskScore,
              confidence: res.confidence,
            ),
            const SizedBox(height: 16),

            // ----------------------------------------------------
            // 2. Brand Impersonation Alert Banner (if detected)
            // ----------------------------------------------------
            if (res.brandImpersonated != null) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFDF1EE),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFF9D5CE), width: 1.2),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: Color(0xFFBE123C), size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Brand Impersonation Detected",
                            style: TextStyle(
                              color: Color(0xFFBE123C),
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            res.brandImpersonated!,
                            style: const TextStyle(
                              color: Color(0xFF141414),
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // ----------------------------------------------------
            // 3. Consolidated Findings & Intelligence Card
            // ----------------------------------------------------
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFE8E8E4), width: 1.2),
                boxShadow: AppColors.cardShadow,
              ),
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Target Header with Copy
                  Row(
                    children: [
                      const Text(
                        "ANALYZED TARGET",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF8E8E93),
                          letterSpacing: 0.8,
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: res.target));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text("Target URL copied to clipboard")),
                          );
                        },
                        child: const Row(
                          children: [
                            Icon(Icons.copy_rounded, size: 12, color: Color(0xFF757575)),
                            SizedBox(width: 4),
                            Text(
                              "Copy",
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF757575)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Monospace Target Box
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6F6F3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: SelectableText(
                      res.target,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontFamily: "monospace",
                        color: Color(0xFF141414),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Category & Explainable AI Verdict
                  Row(
                    children: [
                      const Icon(Icons.psychology_rounded, size: 18, color: Color(0xFF141414)),
                      const SizedBox(width: 8),
                      const Text(
                        "Explainable Verdict",
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF141414),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F0ED),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          res.category.toUpperCase().replaceAll("_", " "),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF333333),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    res.explanation,
                    style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.5,
                      color: Color(0xFF444444),
                    ),
                  ),

                  // Threat Signals List (if any)
                  if (res.signals.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    const Divider(height: 1, thickness: 1, color: Color(0xFFF0F0ED)),
                    const SizedBox(height: 14),
                    const Text(
                      "KEY SIGNALS DETECTED",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF8E8E93),
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...res.signals.map((sig) {
                      final isHighWeight = sig.weight >= 0.3;
                      final dotColor = isHighWeight ? const Color(0xFFE11D48) : const Color(0xFFD97706);

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              margin: const EdgeInsets.only(top: 5),
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: dotColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                sig.detail,
                                style: const TextStyle(fontSize: 12.5, color: Color(0xFF333333), height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],

                  // Recommended Actions Checklist
                  if (res.advice.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Divider(height: 1, thickness: 1, color: Color(0xFFF0F0ED)),
                    const SizedBox(height: 14),
                    const Text(
                      "RECOMMENDED ACTION",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF8E8E93),
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...res.advice.map((adv) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.check_circle_rounded, color: Color(0xFF15803D), size: 15),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                adv,
                                style: const TextStyle(fontSize: 12.5, color: Color(0xFF333333)),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ----------------------------------------------------
            // 4. Action Buttons (Clean, spacious, high contrast)
            // ----------------------------------------------------
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF141414),
                side: const BorderSide(color: Color(0xFFE8E8E4), width: 1.2),
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              icon: const Icon(Icons.travel_explore_rounded, size: 18),
              label: const Text(
                "Launch Deep Scan Investigator",
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              onPressed: () {
                showDialog(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => DeepScanModal(
                    scanId: res.scanId,
                    url: res.target,
                  ),
                );
              },
            ),
            const SizedBox(height: 10),

            if (res.verdict == Verdict.dangerous || res.verdict == Verdict.suspicious) ...[
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF141414), // Solid matte black
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                icon: const Icon(Icons.shield_outlined, size: 18),
                label: const Text(
                  "Block & Report Threat",
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                onPressed: _handleReport,
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF757575),
                  side: const BorderSide(color: Color(0xFFE8E8E4)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text(
                  "Proceed Anyway (Dangerous)",
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                ),
                onPressed: _handleProceedAnyway,
              ),
            ] else ...[
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF141414),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                icon: const Icon(Icons.open_in_browser_rounded, size: 18),
                label: const Text(
                  "Safe: Open in Browser",
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                onPressed: () async {
                  final uri = Uri.tryParse(res.target);
                  if (uri != null && await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
              ),
            ],
            const SizedBox(height: 36),
          ],
        ),
      ),
    );
  }
}
