import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

class PaymentParsedData {
  final String rawUrl;
  final String payeeVpa;
  final String payeeName;
  final double? amount;
  final String currency;
  final String note;
  final String appScheme;
  final bool isCollectRequest;
  final bool isHighValue;
  final bool isSuspiciousNote;
  final String riskLevel; // 'SAFE' | 'SUSPICIOUS' | 'DANGEROUS'
  final List<String> warnings;

  PaymentParsedData({
    required this.rawUrl,
    required this.payeeVpa,
    required this.payeeName,
    required this.amount,
    required this.currency,
    required this.note,
    required this.appScheme,
    required this.isCollectRequest,
    required this.isHighValue,
    required this.isSuspiciousNote,
    required this.riskLevel,
    required this.warnings,
  });
}

class TransactionGuardScreen extends ConsumerStatefulWidget {
  final String? initialPayload;
  const TransactionGuardScreen({super.key, this.initialPayload});

  @override
  ConsumerState<TransactionGuardScreen> createState() => _TransactionGuardScreenState();
}

class _TransactionGuardScreenState extends ConsumerState<TransactionGuardScreen> {
  final _urlController = TextEditingController();
  PaymentParsedData? _parsedData;
  bool _isAnalyzing = false;
  int _coolingSeconds = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.initialPayload != null && widget.initialPayload!.isNotEmpty) {
      _urlController.text = widget.initialPayload!;
      _inspectPaymentUrl(widget.initialPayload!);
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _timer?.cancel();
    super.dispose();
  }

  PaymentParsedData _parsePaymentUrl(String rawInput) {
    final input = rawInput.trim();
    String payeeVpa = "";
    String payeeName = "";
    double? amount;
    String currency = "INR";
    String note = "";
    String appScheme = "UPI";
    final warnings = <String>[];

    Uri? uri = Uri.tryParse(input);

    if (uri != null) {
      if (uri.scheme.toLowerCase() == "upi") {
        appScheme = "Universal UPI";
      } else if (input.contains("gpay") || input.contains("google.com/pay")) {
        appScheme = "Google Pay";
      } else if (input.contains("phonepe")) {
        appScheme = "PhonePe";
      } else if (input.contains("paytm")) {
        appScheme = "Paytm";
      }

      final queryParams = uri.queryParameters;
      payeeVpa = queryParams['pa'] ?? "";
      payeeName = Uri.decodeComponent(queryParams['pn'] ?? "");
      note = Uri.decodeComponent(queryParams['tn'] ?? "");
      currency = queryParams['cu'] ?? "INR";

      final amStr = queryParams['am'];
      if (amStr != null) {
        amount = double.tryParse(amStr);
      }
    }

    // Fallback regex parsing if raw or malformed deep link
    if (payeeVpa.isEmpty) {
      final paMatch = RegExp(r'[?&]pa=([^&]+)').firstMatch(input);
      if (paMatch != null) payeeVpa = Uri.decodeComponent(paMatch.group(1) ?? "");
    }
    if (payeeName.isEmpty) {
      final pnMatch = RegExp(r'[?&]pn=([^&]+)').firstMatch(input);
      if (pnMatch != null) payeeName = Uri.decodeComponent(pnMatch.group(1) ?? "");
    }
    if (amount == null) {
      final amMatch = RegExp(r'[?&]am=([0-9.]+)').firstMatch(input);
      if (amMatch != null) amount = double.tryParse(amMatch.group(1) ?? "");
    }
    if (note.isEmpty) {
      final tnMatch = RegExp(r'[?&]tn=([^&]+)').firstMatch(input);
      if (tnMatch != null) note = Uri.decodeComponent(tnMatch.group(1) ?? "");
    }

    if (payeeName.isEmpty && payeeVpa.isNotEmpty) {
      payeeName = payeeVpa;
    }

    final lowerNote = note.toLowerCase();
    final lowerPayee = payeeName.toLowerCase();

    // 1. Critical Scam: "Receive / Cashback / Refund / Enter PIN" collect traps
    final hasReceiveWords = lowerNote.contains("receive") ||
        lowerNote.contains("cashback") ||
        lowerNote.contains("refund") ||
        lowerNote.contains("claim") ||
        lowerNote.contains("pin") ||
        lowerPayee.contains("reward") ||
        lowerPayee.contains("cashback");

    bool isCollectRequest = (amount != null && amount > 0);
    bool isSuspiciousNote = hasReceiveWords;
    bool isHighValue = (amount != null && amount >= 10000);

    String risk = "SAFE";

    if (isCollectRequest && isSuspiciousNote) {
      risk = "DANGEROUS";
      warnings.add(
        "REVERSE COLLECT FRAUD TRAP: The sender claims you are 'receiving money' or 'cashback', but this link is programmed to DEBIT ₹${amount.toStringAsFixed(2)} FROM YOUR ACCOUNT!",
      );
      warnings.add(
        "Entering your UPI PIN on this link will instantly withdraw ₹${amount.toStringAsFixed(2)} to '${payeeVpa.isNotEmpty ? payeeVpa : payeeName}'.",
      );
    } else if (isHighValue) {
      risk = "SUSPICIOUS";
      warnings.add(
        "HIGH VALUE MONEY REQUEST: This URL requests an immediate debit of ₹${amount.toStringAsFixed(2)}.",
      );
      warnings.add("Verify that the recipient UPI ID '$payeeVpa' matches an authentic merchant.");
    }

    // Check payee spoofing
    if (lowerPayee.contains("bank") || lowerPayee.contains("sbi") || lowerPayee.contains("police") || lowerPayee.contains("support")) {
      if (!payeeVpa.endsWith(".sbi") && !payeeVpa.endsWith(".gov.in") && !payeeVpa.contains("hdfcbank") && !payeeVpa.contains("icici")) {
        risk = "DANGEROUS";
        warnings.add("BRAND IMPERSONATION: Display name '$payeeName' pretends to be an official institution, but resolves to individual VPA '$payeeVpa'.");
      }
    }

    if (amount == null || amount <= 0) {
      warnings.add("Dynamic / Open Amount: The recipient did not lock the transaction amount. Always verify the debit screen in your UPI app.");
    }

    return PaymentParsedData(
      rawUrl: input,
      payeeVpa: payeeVpa,
      payeeName: payeeName,
      amount: amount,
      currency: currency,
      note: note,
      appScheme: appScheme,
      isCollectRequest: isCollectRequest,
      isHighValue: isHighValue,
      isSuspiciousNote: isSuspiciousNote,
      riskLevel: risk,
      warnings: warnings,
    );
  }

  void _inspectPaymentUrl(String rawUrl) {
    if (rawUrl.trim().isEmpty) return;
    setState(() => _isAnalyzing = true);

    final data = _parsePaymentUrl(rawUrl);

    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() {
          _parsedData = data;
          _isAnalyzing = false;
        });

        if (data.riskLevel == "DANGEROUS") {
          _startCoolingTimer(30);
        }
      }
    });
  }

  void _startCoolingTimer(int seconds) {
    _coolingSeconds = seconds;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        if (_coolingSeconds > 0) {
          setState(() => _coolingSeconds--);
        } else {
          timer.cancel();
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF7F7F5),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF141414), size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          "Payment URL & Amount Inspector",
          style: TextStyle(
            color: Color(0xFF141414),
            fontWeight: FontWeight.w800,
            fontSize: 18,
            letterSpacing: -0.4,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Info Banner (Light Surface with Subtle Border)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE8E8E4)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDF7EE),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.account_balance_wallet_rounded, color: Color(0xFF10B981), size: 24),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Google Pay & UPI Deep Link Shield",
                          style: TextStyle(color: Color(0xFF141414), fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        SizedBox(height: 3),
                        Text(
                          "Inspects encoded amounts, recipient VPA, and reverse collect traps before you authorize or enter your UPI PIN.",
                          style: TextStyle(color: Color(0xFF6B7280), fontSize: 11.5, height: 1.3),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Dashboard-Style Scanner Console Card
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFE8E8E4), width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top Row: Label & Quick Action Buttons (matching dashboard CleanScannerCard)
                  Row(
                    children: [
                      const Text(
                        "Payment Link or UPI URI",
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
                        onTap: () async {
                          final data = await Clipboard.getData(Clipboard.kTextPlain);
                          if (data?.text != null) {
                            _urlController.text = data!.text!;
                            _inspectPaymentUrl(data.text!);
                          }
                        },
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
                        onTap: () {
                          _urlController.clear();
                          setState(() => _parsedData = null);
                        },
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

                  // Single Clean Recessed Input Field (matching dashboard CleanScannerCard)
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
                          Icons.payments_rounded,
                          color: Color(0xFF8E8E93),
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _urlController,
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF141414),
                            ),
                            decoration: const InputDecoration(
                              hintText: "Paste Google Pay link, PhonePe, or upi://pay...",
                              hintStyle: TextStyle(
                                fontSize: 13,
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
                  const SizedBox(height: 16),

                  // Solid Matte Black Primary Action Button (matching dashboard CleanScannerCard)
                  InkWell(
                    onTap: _isAnalyzing ? null : () => _inspectPaymentUrl(_urlController.text),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141414),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Center(
                        child: _isAnalyzing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.shield_outlined, color: Colors.white, size: 18),
                                  SizedBox(width: 8),
                                  Text(
                                    "Inspect Payment Amount",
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

            const SizedBox(height: 18),

            // Parsed Inspection Result Card
            if (_parsedData != null) ...[
              _buildParsedPaymentCard(_parsedData!),
              const SizedBox(height: 24),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildParsedPaymentCard(PaymentParsedData data) {
    final isDanger = data.riskLevel == "DANGEROUS";
    final isSuspicious = data.riskLevel == "SUSPICIOUS";
    final themeColor = isDanger
        ? const Color(0xFFE11D48)
        : (isSuspicious ? const Color(0xFFD97706) : const Color(0xFF10B981));
    final themeBg = isDanger
        ? const Color(0xFFFDF0EE)
        : (isSuspicious ? const Color(0xFFFEF8E8) : const Color(0xFFEDF7EE));

    final amountFormatted = data.amount != null
        ? "₹${data.amount!.toStringAsFixed(2)}"
        : "Not Specified (Open)";

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: themeColor.withValues(alpha: 0.4), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: themeColor.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Verdict Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: themeBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isDanger
                      ? Icons.dangerous_rounded
                      : (isSuspicious ? Icons.warning_amber_rounded : Icons.verified_user_rounded),
                  color: themeColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isDanger
                          ? "CRITICAL PAYMENT FRAUD DETECTED"
                          : (isSuspicious ? "SUSPICIOUS PAYMENT REQUEST" : "CLEARED PAYMENT LINK"),
                      style: TextStyle(
                        color: themeColor,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        letterSpacing: 0.3,
                      ),
                    ),
                    Text(
                      data.appScheme,
                      style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const Divider(height: 24, color: Color(0xFFE8E8E4)),

          // Highlighted Amount Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: themeBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: themeColor.withValues(alpha: 0.3)),
            ),
            child: Column(
              children: [
                Text(
                  isDanger
                      ? "UNAUTHORIZED DEBIT REQUESTED"
                      : "TRANSFER AMOUNT DETECTED",
                  style: TextStyle(
                    color: themeColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  amountFormatted,
                  style: const TextStyle(
                    color: Color(0xFF141414),
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                  ),
                ),
                if (data.isCollectRequest)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      "⚠️ WARNING: This link will WITHDRAW money from your account, not credit it!",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: themeColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Payee & Note Details Table
          _buildDetailRow("Payee Display Name", data.payeeName.isNotEmpty ? data.payeeName : "Unknown"),
          const SizedBox(height: 8),
          _buildDetailRow("Payee UPI ID (VPA)", data.payeeVpa.isNotEmpty ? data.payeeVpa : "None embedded"),
          const SizedBox(height: 8),
          _buildDetailRow("Transaction Note (tn)", data.note.isNotEmpty ? data.note : "None"),

          // Warnings List
          if (data.warnings.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              "SHIELD AUDIT FINDINGS:",
              style: TextStyle(
                color: Color(0xFF141414),
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 8),
            ...data.warnings.map(
              (w) => Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9F9FB),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE8E8E4)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.shield_outlined, color: themeColor, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        w,
                        style: const TextStyle(
                          color: Color(0xFF374151),
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 20),

          // Safety Actions
          if (isDanger) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFDF0EE),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFF9D5CE)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.timer_outlined, color: Color(0xFFE11D48), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _coolingSeconds > 0
                          ? "Security Lock Active (${_coolingSeconds}s cooling-off period)"
                          : "Cooling-off completed. Never share your UPI PIN to receive money.",
                      style: const TextStyle(
                        color: Color(0xFFBE123C),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF141414),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.cancel_rounded, size: 18),
              label: const Text(
                "Block & Abort Payment (Recommended)",
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
              onPressed: () {
                setState(() => _parsedData = null);
                _urlController.clear();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text("Fraudulent payment request safely blocked."),
                    backgroundColor: Color(0xFF141414),
                  ),
                );
              },
            ),
          ] else ...[
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF141414),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: Text(
                "Open in ${data.appScheme}",
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
              onPressed: () async {
                final uri = Uri.tryParse(data.rawUrl);
                if (uri != null) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(
            label,
            style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11.5),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: Color(0xFF141414),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
