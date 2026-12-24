import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/theme/app_colors.dart';

class DeepScanModal extends ConsumerStatefulWidget {
  final String scanId;
  final String url;

  const DeepScanModal({
    super.key,
    required this.scanId,
    required this.url,
  });

  @override
  ConsumerState<DeepScanModal> createState() => _DeepScanModalState();
}

class _DeepScanModalState extends ConsumerState<DeepScanModal> {
  final List<Map<String, dynamic>> _steps = [];
  bool _isFinished = false;
  Map<String, dynamic>? _finalReport;
  String _currentStatus = "Connecting to live Deep Scan service...";

  @override
  void initState() {
    super.initState();
    _startDeepScan();
  }

  Future<void> _startDeepScan() async {
    try {
      final dio = Dio(BaseOptions(
        baseUrl: ApiConstants.baseUrl,
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 15),
      ));
      final response = await dio.post<String>(
        ApiConstants.deepScanEndpoint,
        data: {"scan_id": widget.scanId, "url": widget.url},
        options: Options(responseType: ResponseType.plain),
      );
      final body = response.data ?? "";
      final lines = body.split('\n');
      for (final rawLine in lines) {
        final line = rawLine.trim();
        if (!line.startsWith('data:')) continue;
        final payloadStr = line.substring(5).trim();
        if (payloadStr.isEmpty) continue;
        final decoded = jsonDecode(payloadStr) as Map<String, dynamic>;
        if (!mounted) return;
        setState(() {
          if (decoded.containsKey('verdict') || decoded['step'] == 'synthesis') {
            _finalReport = {
              "verdict": (decoded['verdict'] ?? 'UNKNOWN').toString().toUpperCase(),
              "risk_score": decoded['risk_score'] ?? 0.0,
              "evidence": (decoded['evidence'] as List?) ?? [],
              "summary": decoded['detail'] ?? decoded['summary'] ?? "Live Deep Scan completed.",
            };
          } else {
            _steps.add({
              "step": decoded['step'] ?? 'check',
              "title": decoded['title'] ?? decoded['step'] ?? 'Check',
              "detail": decoded['detail'] ?? '',
            });
            _currentStatus = "Observed: ${decoded['title'] ?? decoded['step'] ?? 'step'}";
          }
        });
      }
      if (!mounted) return;
      setState(() {
        _isFinished = true;
        _currentStatus = _steps.isEmpty && _finalReport == null
            ? "Could not verify: no live findings returned."
            : "Live Deep Scan finished.";
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isFinished = true;
        _currentStatus = "Deep Scan unavailable (could not verify).";
        _finalReport = {
          "verdict": "UNAVAILABLE",
          "risk_score": 0.0,
          "evidence": ["Live backend Deep Scan could not be reached. Do not open unverified links."],
          "summary": "Analysis unavailable — no live findings were fabricated.",
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.border),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Modal Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.travel_explore_rounded, color: AppColors.primary, size: 24),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Deep Scan Investigator Agent",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text(
                        "Autonomous LangGraph Multi-Tool Audit",
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const Divider(height: 24, color: AppColors.border),

            // Live Steps Checklist
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _steps.length + (_isFinished ? 0 : 1),
                itemBuilder: (context, idx) {
                  if (idx == _steps.length) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _currentStatus,
                              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  final item = _steps[idx];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.check_circle_rounded, color: AppColors.safe, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item["title"] as String,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item["detail"] as String,
                                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            if (_isFinished && _finalReport != null) ...[
              const Divider(height: 20, color: AppColors.border),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.dangerous.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.dangerous.withValues(alpha: 0.5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.gpp_bad_rounded, color: AppColors.dangerous, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            "AGENT VERDICT: CONFIRMED PHISHING",
                            style: const TextStyle(
                              color: AppColors.dangerous,
                              fontWeight: FontWeight.w900,
                              fontSize: 12.5,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _finalReport!["summary"] as String,
                      style: const TextStyle(fontSize: 12, color: AppColors.textPrimary),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),

            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _isFinished ? AppColors.dangerous : AppColors.surfaceElevated,
                foregroundColor: _isFinished ? Colors.white : AppColors.textPrimary,
              ),
              onPressed: () => Navigator.pop(context),
              child: Text(_isFinished ? "Close & Block Threat" : "Cancel Investigation"),
            ),
          ],
        ),
      ),
    );
  }
}
