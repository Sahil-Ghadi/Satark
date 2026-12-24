import 'package:material_ui/material_ui.dart';
import '../../../../core/models/scan_result.dart';
import '../../../../core/theme/app_colors.dart';
import '../result_screen.dart';

class RealScanHistoryList extends StatefulWidget {
  final List<ScanResult> history;
  final VoidCallback? onClearHistory;

  const RealScanHistoryList({
    super.key,
    required this.history,
    this.onClearHistory,
  });

  @override
  State<RealScanHistoryList> createState() => _RealScanHistoryListState();
}

class _RealScanHistoryListState extends State<RealScanHistoryList> {
  int _filterIndex = 0; // 0: All, 1: Threats, 2: Safe

  List<ScanResult> get _filteredHistory {
    switch (_filterIndex) {
      case 1:
        return widget.history
            .where((s) => s.verdict == Verdict.dangerous || s.verdict == Verdict.suspicious)
            .toList();
      case 2:
        return widget.history.where((s) => s.verdict == Verdict.safe).toList();
      case 0:
      default:
        return widget.history;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredHistory;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Filter Pills Row (matching reference "To do", "In progress", "On Review")
        Row(
          children: [
            _FilterPill(
              label: "All Scans",
              count: widget.history.length,
              isSelected: _filterIndex == 0,
              onTap: () => setState(() => _filterIndex = 0),
            ),
            const SizedBox(width: 8),
            _FilterPill(
              label: "Threats",
              count: widget.history
                  .where((s) => s.verdict == Verdict.dangerous || s.verdict == Verdict.suspicious)
                  .length,
              isSelected: _filterIndex == 1,
              onTap: () => setState(() => _filterIndex = 1),
            ),
            const SizedBox(width: 8),
            _FilterPill(
              label: "Safe",
              count: widget.history.where((s) => s.verdict == Verdict.safe).length,
              isSelected: _filterIndex == 2,
              onTap: () => setState(() => _filterIndex = 2),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // List of Real Scan Cards
        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
              boxShadow: AppColors.cardShadow,
            ),
            child: Column(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    color: Color(0xFFF0F0ED),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.shield_outlined, color: Color(0xFF757575), size: 22),
                ),
                const SizedBox(height: 12),
                const Text(
                  "No Activity Recorded",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF141414),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  "Scanned destinations and verified alerts will appear here.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF757575),
                  ),
                ),
              ],
            ),
          )
        else
          ...filtered.map((item) {
            final isThreat = item.verdict == Verdict.dangerous || item.verdict == Verdict.suspicious;

            Color tagBg;
            Color tagFg;
            String tagText;

            if (item.verdict == Verdict.dangerous) {
              tagBg = const Color(0xFFFDF0EE);
              tagFg = const Color(0xFFBE123C);
              tagText = "High Risk";
            } else if (item.verdict == Verdict.suspicious) {
              tagBg = const Color(0xFFFEF8E8);
              tagFg = const Color(0xFFB45309);
              tagText = "Suspicious";
            } else {
              tagBg = const Color(0xFFEDF7EE);
              tagFg = const Color(0xFF15803D);
              tagText = "Verified Safe";
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ResultScreen(result: item)),
                  );
                },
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
                      // Line 1: Title & Status Tag with Colored Dot (matching reference)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              item.target,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF141414),
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: tagBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: tagFg,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  tagText,
                                  style: TextStyle(
                                    color: tagFg,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),

                      // Line 2: Category & Timestamp
                      Text(
                        "${item.category.replaceAll('_', ' ').toUpperCase()} • ${_timeAgo(item.timestamp)}",
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF757575),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Line 3: Horizontal Progress Line (matching reference)
                      Row(
                        children: [
                          Text(
                            isThreat ? "Threat Risk" : "Safety Confidence",
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF555555),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: isThreat ? item.riskScore : item.confidence,
                                minHeight: 4,
                                backgroundColor: const Color(0xFFF0F0ED),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  isThreat ? const Color(0xFFBE123C) : const Color(0xFF141414),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            "${((isThreat ? item.riskScore : item.confidence) * 100).toInt()}%",
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF141414),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  static String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return "Just now";
    if (diff.inMinutes < 60) return "${diff.inMinutes}m ago";
    if (diff.inHours < 24) return "${diff.inHours}h ago";
    return "${diff.inDays}d ago";
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final int count;
  final bool isSelected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.count,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF141414) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? const Color(0xFF141414) : const Color(0xFFE5E5E0),
          ),
          boxShadow: isSelected ? null : AppColors.cardShadow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected ? Colors.white : const Color(0xFF444444),
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white.withValues(alpha: 0.2) : const Color(0xFFF0F0ED),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  "$count",
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : const Color(0xFF555555),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
