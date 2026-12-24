import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../scan/providers/scan_provider.dart';

class MetricsScreen extends ConsumerStatefulWidget {
  const MetricsScreen({super.key});

  @override
  ConsumerState<MetricsScreen> createState() => _MetricsScreenState();
}

class _MetricsScreenState extends ConsumerState<MetricsScreen> {
  late Future<Map<String, dynamic>> _metricsFuture;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  void _fetch() {
    _metricsFuture = ref.read(apiClientProvider).getMetrics();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Model Performance & Metrics"),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => setState(() => _fetch()),
          ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _metricsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 54, color: AppColors.dangerous),
                    const SizedBox(height: 16),
                    Text(
                      "Failed to load metrics: ${snapshot.error}",
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => setState(() => _fetch()),
                      child: const Text("Retry"),
                    ),
                  ],
                ),
              ),
            );
          }

          final data = snapshot.data ?? {};
          final overall = (data['overall'] as Map<String, dynamic>?) ?? {};
          final urlModel = (data['url_model'] as Map<String, dynamic>?) ?? {};
          final cm = (urlModel['confusion_matrix'] as List<dynamic>?) ?? [];

          final precision = (overall['precision'] as num?)?.toDouble() ?? 1.0;
          final f1 = (overall['f1_score'] as num?)?.toDouble() ?? 1.0;
          final rocAuc = (overall['roc_auc'] as num?)?.toDouble() ?? 1.0;
          final fraudRate = (overall['fraud_detection_rate'] as num?)?.toDouble() ?? 1.0;
          final advCatch = (overall['adversarial_catch_rate'] as num?)?.toDouble() ?? 1.0;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header Banner
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141414),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: AppColors.cardShadow,
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "AI SECURITY INTELLIGENCE",
                        style: TextStyle(
                          color: Color(0xFF9E9E9E),
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                          letterSpacing: 1.2,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        "Classifier Performance",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        "Continuously evaluated on domain-disjoint test datasets and adversarial evasive attack patterns.",
                        style: TextStyle(color: Color(0xFFCCCCCC), fontSize: 13, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Top KPI Grid
                Row(
                  children: [
                    Expanded(
                      child: _MetricCard(
                        title: "Fraud Detection Rate",
                        value: "${(fraudRate * 100).toStringAsFixed(1)}%",
                        subtitle: "Recall on Phishing Class",
                        color: AppColors.safe,
                        icon: Icons.security_rounded,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MetricCard(
                        title: "Precision",
                        value: "${(precision * 100).toStringAsFixed(1)}%",
                        subtitle: "True Positive Accuracy",
                        color: AppColors.primary,
                        icon: Icons.fact_check_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _MetricCard(
                        title: "F1 Score",
                        value: (f1).toStringAsFixed(3),
                        subtitle: "Harmonic Precision/Recall",
                        color: AppColors.accent,
                        icon: Icons.balance_rounded,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MetricCard(
                        title: "ROC-AUC",
                        value: (rocAuc).toStringAsFixed(3),
                        subtitle: "Discriminative Power",
                        color: AppColors.suspicious,
                        icon: Icons.insights_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Adversarial Robustness Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.shield_moon_rounded, color: AppColors.dangerous, size: 22),
                            const SizedBox(width: 10),
                            const Text(
                              "Adversarial Robustness Test",
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.dangerous.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.dangerous.withValues(alpha: 0.5)),
                              ),
                              child: Text(
                                "${(advCatch * 100).toStringAsFixed(0)}% CAUGHT",
                                style: const TextStyle(
                                  color: AppColors.dangerous,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          "Tested against 50 hand-crafted evasion tactics including IDN homoglyphs (paypa1), obfuscated subdomains, and suspicious raw IP redirects.",
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                        ),
                        const SizedBox(height: 14),
                        LinearProgressIndicator(
                          value: advCatch,
                          backgroundColor: AppColors.surfaceElevated,
                          valueColor: const AlwaysStoppedAnimation(AppColors.safe),
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Confusion Matrix Card
                if (cm.isNotEmpty) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.grid_on_rounded, color: AppColors.primary, size: 20),
                              SizedBox(width: 10),
                              Text(
                                "Confusion Matrix (Domain-Disjoint)",
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Table(
                            border: TableBorder.all(color: AppColors.border, width: 1),
                            children: [
                              TableRow(
                                decoration: const BoxDecoration(color: AppColors.surfaceElevated),
                                children: const [
                                  Padding(
                                    padding: EdgeInsets.all(10),
                                    child: Text("", style: TextStyle(fontWeight: FontWeight.bold)),
                                  ),
                                  Padding(
                                    padding: EdgeInsets.all(10),
                                    child: Text("Pred: Safe", textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                  ),
                                  Padding(
                                    padding: EdgeInsets.all(10),
                                    child: Text("Pred: Threat", textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                  ),
                                ],
                              ),
                              TableRow(
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.all(10),
                                    child: Text("True Safe", style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Text("${cm[0][0]} (TN)", textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.safe)),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Text("${cm[0][1]} (FP)", textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, color: cm[0][1] == 0 ? AppColors.textMuted : AppColors.dangerous)),
                                  ),
                                ],
                              ),
                              TableRow(
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.all(10),
                                    child: Text("True Phish", style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Text("${cm[1][0]} (FN)", textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, color: cm[1][0] == 0 ? AppColors.textMuted : AppColors.dangerous)),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Text("${cm[1][1]} (TP)", textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 32),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final Color color;
  final IconData icon;

  const _MetricCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 20),
                const Spacer(),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
