import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/models/scan_result.dart';
import '../../../core/services/sms_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../scan/presentation/result_screen.dart';
import '../../scan/providers/scan_provider.dart';
import '../../warning/presentation/warning_gate_screen.dart';

class SmsScannerScreen extends ConsumerStatefulWidget {
  const SmsScannerScreen({super.key});

  @override
  ConsumerState<SmsScannerScreen> createState() => _SmsScannerScreenState();
}

class _SmsScannerScreenState extends ConsumerState<SmsScannerScreen> with WidgetsBindingObserver {
  bool _isScanning = false;
  bool _isLoadingInbox = false;
  bool _hasPermission = false;
  List<DeviceSms> _realMessages = [];
  final _smsController = TextEditingController();
  final _guardianPhoneController = TextEditingController();
  bool _autoForwardEnabled = false;
  bool _isSendingTestSms = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SmsService.initialize();
    _setupSmsListeners();
    _checkPermissionAndLoad();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPermissionAndLoad();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _smsController.dispose();
    _guardianPhoneController.dispose();
    SmsService.onSmsReceived = null;
    super.dispose();
  }

  void _setupSmsListeners() {
    SmsService.onSmsReceived = (newSms) async {
      if (mounted) {
        setState(() {
          _realMessages.removeWhere((item) => item.body == newSms.body && item.sender == newSms.sender);
          _realMessages.insert(0, newSms);
        });

        // Immediate background inspection: forward to backup number if > 50% suspicious
        try {
          final res = await ref.read(scanProvider.notifier).scan(newSms.body);
          if (res != null && mounted) {
            if (res.riskScore >= 0.50 || res.verdict == Verdict.dangerous || res.verdict == Verdict.suspicious) {
              await _triggerAutoForwardIfRisky(newSms.sender, newSms.body, res);
            }
          }
        } catch (_) {}

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFF141414),
              content: Row(
                children: [
                  const Icon(Icons.mark_chat_unread_rounded, color: Colors.white, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "New SMS received from ${newSms.sender}",
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _analyzeMessage(newSms),
                    child: const Text("View", style: TextStyle(color: Color(0xFFE8E8E4), fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          );
        }
      }
    };
  }

  Future<void> _checkPermissionAndLoad() async {
    final granted = await SmsService.hasPermissions();
    if (mounted) {
      setState(() => _hasPermission = granted);
      if (granted) {
        _loadInbox();
      }
    }
  }

  Future<void> _requestPermission() async {
    await SmsService.requestPermissions();
    // Wait briefly for system dialog to resolve
    await Future.delayed(const Duration(milliseconds: 600));
    _checkPermissionAndLoad();
  }

  Future<void> _loadInbox() async {
    setState(() => _isLoadingInbox = true);
    final messages = await SmsService.getInboxMessages(limit: 35);
    if (mounted) {
      setState(() {
        _realMessages = messages;
        _isLoadingInbox = false;
      });
    }
  }

  Future<void> _analyzeMessage(DeviceSms msg) async {
    setState(() => _isScanning = true);
    final res = await ref.read(scanProvider.notifier).scan(msg.body);
    setState(() => _isScanning = false);

    if (res != null && mounted) {
      // Auto-Forward to Guardian if risky (> 50% suspicious or dangerous)
      if (res.riskScore >= 0.50 || res.verdict == Verdict.dangerous || res.verdict == Verdict.suspicious) {
        _triggerAutoForwardIfRisky(msg.sender, msg.body, res);
      }

      if (res.verdict == Verdict.dangerous && res.redirectChain.isNotEmpty) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => WarningGateScreen(result: res)),
        );
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ResultScreen(result: res)),
        );
      }
    }
  }

  Future<void> _scanCustomSms() async {
    final text = _smsController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter or paste an SMS message to analyze.")),
      );
      return;
    }

    setState(() => _isScanning = true);
    final res = await ref.read(scanProvider.notifier).scan(text);
    setState(() => _isScanning = false);

    if (res != null && mounted) {
      if (res.riskScore >= 0.50 || res.verdict == Verdict.dangerous || res.verdict == Verdict.suspicious) {
        _triggerAutoForwardIfRisky("Pasted SMS", text, res);
      }

      if (res.verdict == Verdict.dangerous && res.redirectChain.isNotEmpty) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => WarningGateScreen(result: res)),
        );
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ResultScreen(result: res)),
        );
      }
    }
  }

  Future<void> _triggerAutoForwardIfRisky(String sender, String body, ScanResult res) async {
    if (!_autoForwardEnabled) return;
    final guardianNumber = _guardianPhoneController.text.trim();
    if (guardianNumber.isEmpty) return;

    final isDangerous = res.verdict == Verdict.dangerous;
    final firstLinkHost = res.redirectChain.isNotEmpty
        ? (Uri.tryParse(res.redirectChain.first)?.host ?? "unknown")
        : "none";
    final safeDomain = (firstLinkHost.isEmpty ? "unknown" : firstLinkHost).replaceAll(".", "[.]");
    final alertMsg =
        "[PhishGuard Family Summary] ${isDangerous ? 'HIGH RISK' : 'SUSPICIOUS'} message detected.\n"
        "Link domain (do not click): $safeDomain\n"
        "Guidance: Do not open links or share OTP. Please call to verify.\n"
        "(Original message text and credentials were omitted for privacy.)";

    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Confirm Family Summary Share"),
        content: Text("Send this redacted summary to $guardianNumber?\n\n$alertMsg"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Send Summary"),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final sent = await SmsService.sendDirectSms(
      recipient: guardianNumber,
      message: alertMsg,
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: isDangerous ? const Color(0xFF881337) : const Color(0xFF141414),
          content: Row(
            children: [
              Icon(
                sent ? Icons.forward_to_inbox_rounded : Icons.sms_failed_outlined,
                color: sent ? const Color(0xFF4ADE80) : const Color(0xFFF87171),
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  sent
                      ? "Threat alert auto-forwarded to Guardian ($guardianNumber)"
                      : "Could not auto-forward SMS to $guardianNumber",
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

  Future<void> _sendTestForwardSms() async {
    final guardianNumber = _guardianPhoneController.text.trim();
    if (guardianNumber.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter a valid Guardian phone number first.")),
      );
      return;
    }

    setState(() => _isSendingTestSms = true);
    final hasSendPerm = await SmsService.hasSendPermission();
    if (!hasSendPerm) {
      await SmsService.requestSendPermission();
    }

    final sent = await SmsService.sendDirectSms(
      recipient: guardianNumber,
      message: "[PhishGuard] Guardian Device Link active! Risky phishing and OTP scam SMS on this phone will be auto-forwarded to you.",
    );

    if (mounted) {
      setState(() => _isSendingTestSms = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: sent ? const Color(0xFF14532D) : const Color(0xFF7F1D1D),
          content: Text(
            sent
                ? "Test SMS successfully sent to $guardianNumber via native device SIM!"
                : "Failed to send test SMS. Ensure SEND_SMS permission is granted and SIM is active.",
          ),
        ),
      );
    }
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 60) {
      return "${diff.inMinutes}m ago";
    } else if (diff.inHours < 24) {
      return "${diff.inHours}h ago";
    } else {
      return DateFormat('MMM d, h:mm a').format(dt);
    }
  }

  @override
  Widget build(BuildContext context) {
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
          "SMS Phishing Shield",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 18,
            letterSpacing: -0.4,
          ),
        ),
        actions: [
          if (_hasPermission)
            IconButton(
              icon: _isLoadingInbox
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF141414)),
                    )
                  : const Icon(Icons.refresh_rounded, color: Color(0xFF141414)),
              tooltip: "Refresh Inbox",
              onPressed: _isLoadingInbox ? null : _loadInbox,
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
            // Header Hero Banner
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF141414), // Solid matte black SaaS card
                borderRadius: BorderRadius.circular(22),
                boxShadow: AppColors.cardShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _hasPermission ? const Color(0xFF15803D) : const Color(0xFF333333),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _hasPermission ? Icons.check_circle_rounded : Icons.shield_outlined,
                              color: Colors.white,
                              size: 12,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _hasPermission ? "DEVICE LINKED" : "MANUAL MODE",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    "Real SMS Protection",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    "Inspects carrier SMS alerts, bank OTP notifications, and smishing URLs in real-time with AI verification.",
                    style: TextStyle(color: Color(0xFFB0B0A8), fontSize: 12.5, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Family Guardian Backup & Auto-Forward Card (Direct Device-to-Device)
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF141414),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: _autoForwardEnabled
                      ? const Color(0xFF10B981).withValues(alpha: 0.45)
                      : const Color(0xFF282828),
                  width: 1.3,
                ),
                boxShadow: AppColors.cardShadow,
              ),
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.family_restroom_rounded, color: Color(0xFF10B981), size: 20),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Family Guardian Auto-Forward",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              "Direct Device-to-Device Carrier SMS",
                              style: TextStyle(color: Color(0xFF10B981), fontSize: 10.5, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: _autoForwardEnabled,
                        activeThumbColor: const Color(0xFF10B981),
                        onChanged: (val) => setState(() => _autoForwardEnabled = val),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    "Automatically forwards suspicious bank OTP alerts & smishing scams directly to a family member or guardian's phone via carrier SMS without third-party servers.",
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 12, height: 1.35),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E1E24),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                    child: Row(
                      children: [
                        const Icon(Icons.phone_android_rounded, color: Color(0xFF10B981), size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _guardianPhoneController,
                            keyboardType: TextInputType.phone,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: Colors.transparent,
                              hintText: "+91 9876543210 (Guardian Number)",
                              hintStyle: TextStyle(
                                color: Colors.white.withValues(alpha: 0.35),
                                fontSize: 12.5,
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(vertical: 12),
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 38,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF10B981),
                        side: BorderSide(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _isSendingTestSms ? null : _sendTestForwardSms,
                      icon: _isSendingTestSms
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF10B981)),
                            )
                          : const Icon(Icons.send_rounded, size: 15),
                      label: Text(
                        _isSendingTestSms ? "Sending Test SMS..." : "Send Test Forwarding Alert",
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Custom SMS Inspector Input Box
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
                  const Text(
                    "MANUAL SMS INSPECTION",
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF8E8E93),
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6F6F3),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFEBEBE6)),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: TextField(
                      controller: _smsController,
                      maxLines: 2,
                      style: const TextStyle(fontSize: 13, color: Color(0xFF141414)),
                      decoration: const InputDecoration(
                        hintText: "Paste any SMS message or verification code here...",
                        hintStyle: TextStyle(fontSize: 12.5, color: Color(0xFF8E8E93)),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF141414),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: _isScanning
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.shield_outlined, size: 16),
                    label: Text(
                      _isScanning ? "Analyzing Smishing..." : "Scan Message for Phishing",
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    onPressed: _isScanning ? null : _scanCustomSms,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Real Device SMS Section
            Row(
              children: [
                const Text(
                  "DEVICE SMS INBOX",
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF8E8E93),
                    letterSpacing: 0.8,
                  ),
                ),
                const Spacer(),
                if (_hasPermission)
                  Text(
                    "${_realMessages.length} Messages Synced",
                    style: const TextStyle(fontSize: 11, color: Color(0xFF8E8E93), fontWeight: FontWeight.w600),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            if (!_hasPermission)
              // Permission Request Banner
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFFE8E8E4), width: 1.2),
                  boxShadow: AppColors.cardShadow,
                ),
                child: Column(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF5F5F2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.sms_rounded, color: Color(0xFF141414), size: 26),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      "Connect Device Messages",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF141414),
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      "Allow PhishGuard to read incoming SMS on this phone to automatically detect bank frauds, impersonated KYC alerts, and malicious links.",
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: Color(0xFF757575), height: 1.45),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF141414),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: const Icon(Icons.lock_open_rounded, size: 16),
                        label: const Text(
                          "Grant SMS Permission",
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                        onPressed: _requestPermission,
                      ),
                    ),
                  ],
                ),
              )
            else if (_isLoadingInbox)
              Container(
                padding: const EdgeInsets.all(36),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFFE8E8E4)),
                ),
                child: const Column(
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF141414)),
                    ),
                    SizedBox(height: 14),
                    Text(
                      "Reading device SMS inbox...",
                      style: TextStyle(fontSize: 13, color: Color(0xFF757575), fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              )
            else if (_realMessages.isEmpty)
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFFE8E8E4)),
                ),
                child: const Center(
                  child: Text(
                    "No SMS messages found in device inbox.",
                    style: TextStyle(fontSize: 13, color: Color(0xFF757575), fontWeight: FontWeight.w600),
                  ),
                ),
              )
            else
              // Real Messages List
              ..._realMessages.map((sms) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE8E8E4), width: 1.2),
                    boxShadow: AppColors.cardShadow,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF5F5F2),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFE5E5E0)),
                            ),
                            child: Text(
                              sms.sender,
                              style: const TextStyle(
                                color: Color(0xFF141414),
                                fontWeight: FontWeight.w800,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            _formatDate(sms.timestamp),
                            style: const TextStyle(color: Color(0xFF8E8E93), fontSize: 11.5),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        sms.body,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          color: Color(0xFF141414),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF141414),
                              side: const BorderSide(color: Color(0xFFE5E5E0)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            ),
                            icon: const Icon(Icons.shield_outlined, size: 14),
                            label: const Text(
                              "Scan Threat",
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                            onPressed: _isScanning ? null : () => _analyzeMessage(sms),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 36),
          ],
        ),
      ),
    );
  }
}
