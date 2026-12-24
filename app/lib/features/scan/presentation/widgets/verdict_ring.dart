import 'dart:math';
import 'package:material_ui/material_ui.dart';
import '../../../../core/models/scan_result.dart';
import '../../../../core/theme/app_colors.dart';

class VerdictRing extends StatefulWidget {
  final Verdict verdict;
  final double riskScore;
  final double confidence;

  const VerdictRing({
    super.key,
    required this.verdict,
    required this.riskScore,
    required this.confidence,
  });

  @override
  State<VerdictRing> createState() => _VerdictRingState();
}

class _VerdictRingState extends State<VerdictRing> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _animation = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color get _statusColor {
    switch (widget.verdict) {
      case Verdict.safe:
        return const Color(0xFF15803D);
      case Verdict.suspicious:
        return const Color(0xFFD97706);
      case Verdict.dangerous:
        return const Color(0xFFE11D48);
    }
  }

  Color get _statusBgColor {
    switch (widget.verdict) {
      case Verdict.safe:
        return const Color(0xFFEDF7EE);
      case Verdict.suspicious:
        return const Color(0xFFFEF8E8);
      case Verdict.dangerous:
        return const Color(0xFFFDF0EE);
    }
  }

  String get _statusLabel {
    switch (widget.verdict) {
      case Verdict.safe:
        return "VERIFIED SAFE";
      case Verdict.suspicious:
        return "SUSPICIOUS THREAT";
      case Verdict.dangerous:
        return "CRITICAL DANGER";
    }
  }

  IconData get _statusIcon {
    switch (widget.verdict) {
      case Verdict.safe:
        return Icons.verified_user_rounded;
      case Verdict.suspicious:
        return Icons.warning_amber_rounded;
      case Verdict.dangerous:
        return Icons.gpp_bad_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        final currentProgress = (widget.riskScore * _animation.value).clamp(0.0, 1.0);
        final percentText = (currentProgress * 100).toStringAsFixed(0);

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFE8E8E4), width: 1.2),
            boxShadow: AppColors.cardShadow,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Top Status Pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: _statusBgColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _statusColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_statusIcon, size: 14, color: _statusColor),
                    const SizedBox(width: 6),
                    Text(
                      _statusLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: _statusColor,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Arch Gauge (matching Screen 1 of BizLink reference)
              SizedBox(
                width: 210,
                height: 120,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    CustomPaint(
                      size: const Size(210, 120),
                      painter: _ArchGaugePainter(
                        progress: currentProgress,
                        activeColor: _statusColor,
                        trackColor: const Color(0xFFEBEBE6),
                      ),
                    ),
                    // Centered Big Percentage & Subtitle
                    Positioned(
                      bottom: 0,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            "$percentText%",
                            style: const TextStyle(
                              fontSize: 42,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF141414),
                              letterSpacing: -1.5,
                              height: 1.0,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            "Threat Probability",
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF8E8E93),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const Divider(height: 1, thickness: 1, color: Color(0xFFF0F0ED)),
              const SizedBox(height: 16),

              // Bottom Stats Row (Confidence & Engine)
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "CONFIDENCE",
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF9E9E9E),
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          "${(widget.confidence * 100).toStringAsFixed(0)}% Certainty",
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF141414),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 28,
                    color: const Color(0xFFEBEBE6),
                  ),
                  const SizedBox(width: 16),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "DETECTION ENGINE",
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF9E9E9E),
                            letterSpacing: 0.8,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          "XGBoost + Gemini",
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF141414),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ArchGaugePainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color trackColor;

  _ArchGaugePainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height);
    final radius = size.width / 2 - 12;

    const strokeWidth = 10.0;
    const startAngle = pi; // 180 degrees (from left to right)
    const sweepTotal = pi; // 180 degrees sweep

    // 1. Draw Background Track Arch
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepTotal,
      false,
      trackPaint,
    );

    // 2. Draw Subtle Radial Tick Marks (BizLink Style)
    final tickPaint = Paint()
      ..color = const Color(0xFFDCDCD7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    const tickCount = 28;
    for (int i = 0; i <= tickCount; i++) {
      final tickAngle = startAngle + (sweepTotal * (i / tickCount));
      final innerR = radius + 8;
      final outerR = radius + (i % 4 == 0 ? 15 : 12);

      final p1 = Offset(center.dx + innerR * cos(tickAngle), center.dy + innerR * sin(tickAngle));
      final p2 = Offset(center.dx + outerR * cos(tickAngle), center.dy + outerR * sin(tickAngle));

      canvas.drawLine(p1, p2, tickPaint);
    }

    // 3. Draw Active Progress Arch
    if (progress > 0.01) {
      final activePaint = Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepTotal * progress,
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ArchGaugePainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.activeColor != activeColor;
  }
}
