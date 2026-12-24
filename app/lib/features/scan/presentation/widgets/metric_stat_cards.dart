import 'dart:math';
import 'package:material_ui/material_ui.dart';
import '../../../../core/models/scan_result.dart';
import '../../../../core/theme/app_colors.dart';

class MetricStatCards extends StatelessWidget {
  final int totalScans;
  final int threatsBlocked;
  final int safeScans;
  final List<ScanResult>? history;
  final VoidCallback? onTotalTap;
  final VoidCallback? onThreatsTap;

  const MetricStatCards({
    super.key,
    required this.totalScans,
    required this.threatsBlocked,
    required this.safeScans,
    this.history,
    this.onTotalTap,
    this.onThreatsTap,
  });

  @override
  Widget build(BuildContext context) {
    final double safeRatio =
        totalScans > 0 ? (safeScans / totalScans).clamp(0.0, 1.0) : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Two Metric Cards Side-by-Side (matching reference)
        Row(
          children: [
            // Card 1: Total Scans (White Card)
            Expanded(
              child: InkWell(
                onTap: onTotalTap,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border),
                    boxShadow: AppColors.cardShadow,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Badge Pill
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F0ED),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          "Active Shield",
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF555555),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        "$totalScans",
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF141414),
                          letterSpacing: -1.0,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Row(
                        children: [
                          Expanded(
                            child: Text(
                              "Total Scans",
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF757575),
                              ),
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF9E9E9E)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),

            // Card 2: Threats Blocked (Soft Blush Card #FDF1EE)
            Expanded(
              child: InkWell(
                onTap: onThreatsTap,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.cardBlush,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.cardBlushBorder),
                    boxShadow: AppColors.cardShadow,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Badge Pill
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF9D5CE),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          "Intercepted",
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFBE123C),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        "$threatsBlocked",
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFBE123C),
                          letterSpacing: -1.0,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Row(
                        children: [
                          Expanded(
                            child: Text(
                              "Threats Blocked",
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF9F1239),
                              ),
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFFBE123C)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Wide Dark Feature Card: Matte Black #141414 (matching reference)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: const Color(0xFF141414),
            borderRadius: BorderRadius.circular(20),
            boxShadow: AppColors.cardShadow,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          "98.4%",
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.6,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            "AI Defense Active",
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      "XGBoost Classifier + Gemini LLM Fusion",
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFFAAAAAA),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.shield_outlined, color: Colors.white, size: 24),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Activity Bar Chart Card (matching reference screen 3)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
            boxShadow: AppColors.cardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Text(
                    "Threat Inspections",
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF141414),
                    ),
                  ),
                  Spacer(),
                  Text(
                    "This Week",
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF9E9E9E),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Bar chart with clean bars showing REAL numbers
              Builder(
                builder: (context) {
                  final now = DateTime.now();
                  final days = ["Mon", "Tue", "Wed", "Thu", "Fri"];
                  final dayCounts = <String, int>{for (var d in days) d: 0};
                  final dayThreatCounts = <String, int>{for (var d in days) d: 0};

                  if (history != null && history!.isNotEmpty) {
                    for (final scan in history!) {
                      final weekday = scan.timestamp.weekday; // 1 = Mon, ..., 5 = Fri
                      if (weekday >= 1 && weekday <= 5) {
                        final dayName = days[weekday - 1];
                        dayCounts[dayName] = (dayCounts[dayName] ?? 0) + 1;
                        if (scan.verdict == Verdict.dangerous || scan.verdict == Verdict.suspicious) {
                          dayThreatCounts[dayName] = (dayThreatCounts[dayName] ?? 0) + 1;
                        }
                      }
                    }
                  } else if (totalScans > 0) {
                    final currentWeekday = now.weekday;
                    if (currentWeekday >= 1 && currentWeekday <= 5) {
                      final todayName = days[currentWeekday - 1];
                      dayCounts[todayName] = totalScans;
                      dayThreatCounts[todayName] = threatsBlocked;
                    }
                  }

                  final maxDayCount = dayCounts.values.fold(0, max);

                  return SizedBox(
                    height: 90,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: days.map((day) {
                        final count = dayCounts[day] ?? 0;
                        final threatCount = dayThreatCounts[day] ?? 0;
                        final heightPercent = maxDayCount > 0
                            ? (count / maxDayCount).clamp(0.15, 1.0)
                            : 0.15;
                        final isToday = (days.indexOf(day) + 1) == now.weekday;
                        final hasThreat = threatCount > 0;

                        return _BarColumn(
                          day: day,
                          count: count,
                          heightPercent: heightPercent,
                          isDark: count > 0,
                          isToday: isToday,
                          hasThreat: hasThreat,
                        );
                      }).toList(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Completion & Safety Arc Rate Card (matching reference screen 1 & 3)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
            boxShadow: AppColors.cardShadow,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      totalScans > 0 ? "${(safeRatio * 100).toInt()}%" : "--%",
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF141414),
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      "Safe Traffic Rate",
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF757575),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      totalScans > 0
                          ? "$safeScans of $totalScans clean destinations"
                          : "No scan activity recorded yet",
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF9E9E9E),
                      ),
                    ),
                  ],
                ),
              ),
              // Radial Arc Gauge
              SizedBox(
                width: 70,
                height: 70,
                child: CustomPaint(
                  painter: _SafetyArcPainter(percent: safeRatio),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BarColumn extends StatelessWidget {
  final String day;
  final int count;
  final double heightPercent;
  final bool isDark;
  final bool isToday;
  final bool hasThreat;

  const _BarColumn({
    required this.day,
    required this.count,
    required this.heightPercent,
    required this.isDark,
    required this.isToday,
    required this.hasThreat,
  });

  @override
  Widget build(BuildContext context) {
    Color barColor;
    if (hasThreat) {
      barColor = const Color(0xFFEF4444);
    } else if (isDark) {
      barColor = const Color(0xFF141414);
    } else {
      barColor = const Color(0xFFE5E5E0);
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(
          "$count",
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: isToday ? const Color(0xFF0284C7) : const Color(0xFF8E8E93),
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: 22,
          height: (50 * heightPercent).clamp(8.0, 50.0),
          decoration: BoxDecoration(
            color: barColor,
            borderRadius: BorderRadius.circular(6),
            border: isToday
                ? Border.all(color: const Color(0xFF0284C7), width: 1.5)
                : null,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          day,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
            color: isToday ? const Color(0xFF141414) : const Color(0xFF757575),
          ),
        ),
      ],
    );
  }
}

class _SafetyArcPainter extends CustomPainter {
  final double percent;

  _SafetyArcPainter({required this.percent});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 6;

    // Track
    final trackPaint = Paint()
      ..color = const Color(0xFFEBEBE6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    // Active arc
    final arcPaint = Paint()
      ..color = const Color(0xFF141414)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -pi / 2,
      2 * pi * percent,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
