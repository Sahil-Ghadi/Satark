import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_colors.dart';

class CleanScannerCard extends StatelessWidget {
  final TextEditingController inputController;
  final int activeScannerMode; // 0: Link, 1: SMS, 2: Voice, 3: Payment, 4: QR
  final ValueChanged<int> onScannerModeChanged;
  final VoidCallback onPaste;
  final VoidCallback onClear;
  final VoidCallback onScan;
  final bool isLoading;
  final String? errorMessage;

  const CleanScannerCard({
    super.key,
    required this.inputController,
    required this.activeScannerMode,
    required this.onScannerModeChanged,
    required this.onPaste,
    required this.onClear,
    required this.onScan,
    required this.isLoading,
    this.errorMessage,
  });

  static const List<Map<String, dynamic>> scannerModes = [
    {"label": "Link", "icon": Icons.link_rounded},
    {"label": "SMS", "icon": Icons.sms_outlined},
    {"label": "Voice", "icon": Icons.record_voice_over_outlined},
    {"label": "Payment", "icon": Icons.payments_outlined},
    {"label": "QR Code", "icon": Icons.qr_code_scanner_rounded},
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ------------------------------------------------------------------
        // Floating Mode Pills on Background (matching "To do / In progress" in BizLink)
        // ------------------------------------------------------------------
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: List.generate(scannerModes.length, (index) {
              final isSelected = index == activeScannerMode;
              final mode = scannerModes[index];

              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InkWell(
                  onTap: () => onScannerModeChanged(index),
                  borderRadius: BorderRadius.circular(20),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFF141414) : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isSelected ? const Color(0xFF141414) : const Color(0xFFE8E8E4),
                        width: 1.1,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              )
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          mode["icon"] as IconData,
                          size: 15,
                          color: isSelected ? Colors.white : const Color(0xFF666666),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          mode["label"] as String,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                            color: isSelected ? Colors.white : const Color(0xFF555555),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 12),

        // ------------------------------------------------------------------
        // Single Pristine White Card (NO nested borders, seamless recessed input)
        // ------------------------------------------------------------------
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFFE8E8E4), width: 1.2),
            boxShadow: AppColors.cardShadow,
          ),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Label & Quick Action Buttons
              Row(
                children: [
                  const Text(
                    "Target URL or Message",
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF141414),
                      letterSpacing: -0.2,
                    ),
                  ),
                  const Spacer(),
                  // Paste Button
                  InkWell(
                    onTap: onPaste,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F5F2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.content_paste_rounded, size: 13, color: Color(0xFF141414)),
                          SizedBox(width: 4),
                          Text(
                            "Paste",
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF141414),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Clear Button
                  InkWell(
                    onTap: onClear,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F5F2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.close_rounded, size: 13, color: Color(0xFF757575)),
                          SizedBox(width: 3),
                          Text(
                            "Clear",
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF757575),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Single Clean Recessed Input Field (No nested borders, transparent fill)
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F5F2),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFEBEBE6), width: 1.1),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.search_rounded,
                      color: Color(0xFF8E8E93),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: inputController,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF141414),
                        ),
                        decoration: const InputDecoration(
                          hintText: "Enter link, SMS, or domain...",
                          hintStyle: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFFA5A5A0),
                          ),
                          filled: false,
                          fillColor: Colors.transparent,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          errorBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              if (errorMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  errorMessage!,
                  style: const TextStyle(color: AppColors.dangerous, fontSize: 12),
                ),
              ],
              const SizedBox(height: 16),

              // Solid Matte Black Primary Button
              InkWell(
                onTap: isLoading ? null : onScan,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141414),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.16),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Center(
                    child: isLoading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.shield_outlined, color: Colors.white, size: 17),
                              SizedBox(width: 8),
                              Text(
                                "Scan & Detect Phishing",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
