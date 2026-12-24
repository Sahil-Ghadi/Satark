import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../core/models/scan_result.dart';
import '../../../core/theme/app_colors.dart';
import '../../scan/presentation/result_screen.dart';
import '../../scan/providers/scan_provider.dart';
import '../../warning/presentation/warning_gate_screen.dart';

class QrScannerScreen extends ConsumerStatefulWidget {
  const QrScannerScreen({super.key});

  @override
  ConsumerState<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends ConsumerState<QrScannerScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _payloadController = TextEditingController();
  MobileScannerController? _scannerController;
  late AnimationController _animController;

  PermissionStatus _permissionStatus = PermissionStatus.denied;
  bool _isCheckingPermission = true;
  bool _isAnalyzing = false;
  bool _isScanningPaused = false;
  bool _torchEnabled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _checkPermission();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_scannerController != null) {
        _scannerController?.start();
      } else {
        _checkPermission();
      }
    } else if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _scannerController?.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _payloadController.dispose();
    _animController.dispose();
    _disposeScanner();
    super.dispose();
  }

  Future<void> _checkPermission() async {
    setState(() => _isCheckingPermission = true);
    try {
      var status = await Permission.camera.status;
      if (!status.isGranted && !status.isPermanentlyDenied) {
        // Automatically request camera permission on screen open
        status = await Permission.camera.request();
      }
      if (!mounted) return;
      setState(() {
        _permissionStatus = status;
        _isCheckingPermission = false;
      });

      if (status.isGranted) {
        _initScanner();
      } else {
        _disposeScanner();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isCheckingPermission = false;
      });
    }
  }

  Future<void> _requestPermission() async {
    try {
      final status = await Permission.camera.request();
      if (!mounted) return;
      setState(() {
        _permissionStatus = status;
        _isCheckingPermission = false;
      });

      if (status.isGranted) {
        _initScanner();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isCheckingPermission = false;
      });
    }
  }

  void _initScanner() {
    if (_scannerController != null) {
      _scannerController?.start();
      return;
    }
    _scannerController = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      detectionTimeoutMs: 800,
      facing: CameraFacing.back,
      torchEnabled: false,
      formats: const <BarcodeFormat>[], // Scans all 1D & 2D formats, including QR variants
      autoZoom: true,
    );
    _isScanningPaused = false;
    _torchEnabled = false;
    if (mounted) setState(() {});
  }

  void _disposeScanner() {
    _scannerController?.dispose();
    _scannerController = null;
    _torchEnabled = false;
  }

  void _onDetect(BarcodeCapture capture) {
    if (_isScanningPaused || _isAnalyzing) return;
    final barcodes = capture.barcodes;
    for (final barcode in barcodes) {
      final raw = barcode.rawValue ?? barcode.displayValue;
      if (raw != null && raw.trim().isNotEmpty) {
        _handleDetectedBarcode(raw.trim());
        break;
      }
    }
  }

  Future<void> _handleDetectedBarcode(String payload) async {
    setState(() => _isScanningPaused = true);
    try {
      await _scannerController?.stop();
    } catch (_) {}

    await _processQrPayload(payload);

    if (mounted) {
      setState(() => _isScanningPaused = false);
      try {
        await _scannerController?.start();
      } catch (_) {}
    }
  }

  Future<void> _toggleTorch() async {
    if (_scannerController == null) return;
    try {
      await _scannerController!.toggleTorch();
      setState(() {
        _torchEnabled = !_torchEnabled;
      });
    } catch (_) {}
  }

  Future<void> _switchCamera() async {
    if (_scannerController == null) return;
    try {
      await _scannerController!.switchCamera();
    } catch (_) {}
  }

  Future<void> _processQrPayload(String raw) async {
    final payload = raw.trim();
    if (payload.isEmpty) return;

    setState(() => _isAnalyzing = true);

    try {
      final res = await ref.read(scanProvider.notifier).scan(payload);
      if (!mounted) return;
      setState(() => _isAnalyzing = false);

      if (res != null) {
        if (res.verdict == Verdict.dangerous && res.redirectChain.isNotEmpty) {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => WarningGateScreen(result: res)),
          );
        } else {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ResultScreen(result: res)),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAnalyzing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("QR analysis failed: $e")),
      );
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
          "QR Quishing Shield",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 18,
            letterSpacing: -0.4,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status Hero Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF141414),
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
                          color: _permissionStatus.isGranted
                              ? const Color(0xFF15803D)
                              : const Color(0xFF333333),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _permissionStatus.isGranted
                                  ? Icons.camera_alt_rounded
                                  : Icons.shield_outlined,
                              color: Colors.white,
                              size: 12,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _permissionStatus.isGranted
                                  ? "CAMERA SHIELD ACTIVE"
                                  : "CAMERA INACTIVE",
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
                    "Quishing Link Inspection",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    "Inspects QR codes and resolves full redirect chains before opening in your browser, shielding against payment and phishing scams.",
                    style: TextStyle(color: Color(0xFFB0B0A8), fontSize: 12.5, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Live Camera Viewfinder or Permission Asking UI
            Container(
              height: 300,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFF282828), width: 1.5),
                boxShadow: AppColors.cardShadow,
              ),
              clipBehavior: Clip.antiAlias,
              child: _buildScannerContent(),
            ),
            const SizedBox(height: 24),

            // Manual Payload Input Fallback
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
                    "MANUAL QR PAYLOAD / UPI STRING",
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
                      controller: _payloadController,
                      style: const TextStyle(fontSize: 13, color: Color(0xFF141414)),
                      decoration: const InputDecoration(
                        hintText: "Paste decoded QR string, UPI code, or link...",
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
                    icon: _isAnalyzing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.qr_code_scanner_rounded, size: 16),
                    label: Text(
                      _isAnalyzing ? "Analyzing QR Destination..." : "Pre-Scan QR Payload",
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    onPressed: _isAnalyzing ? null : () => _processQrPayload(_payloadController.text),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildScannerContent() {
    if (_isCheckingPermission) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
            ),
            SizedBox(height: 12),
            Text(
              "Checking camera access...",
              style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
            ),
          ],
        ),
      );
    }

    // Permanently denied or restricted state
    if (_permissionStatus.isPermanentlyDenied || _permissionStatus.isRestricted) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: const Color(0xFF1E1E1E),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF333333)),
              ),
              child: const Icon(
                Icons.no_photography_rounded,
                color: Color(0xFFF59E0B),
                size: 26,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              "Camera Access Blocked",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              "Camera permission is blocked in system settings. Enable camera permission to scan QR codes directly with your device.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF9CA3AF),
                fontSize: 12,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF141414),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                  icon: const Icon(Icons.settings_outlined, size: 16),
                  label: const Text(
                    "Open App Settings",
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                  onPressed: () => openAppSettings(),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFF444444)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                  onPressed: _checkPermission,
                  child: const Text("Re-check", style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // First time or denied once
    if (!_permissionStatus.isGranted) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: const Color(0xFF1E1E1E),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF333333)),
              ),
              child: const Icon(
                Icons.camera_alt_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              "Enable Camera to Scan QR",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              "PhishGuard inspects links before opening to prevent quishing (QR phishing). Camera access is solely used for real-time scanning.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF9CA3AF),
                fontSize: 12,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF141414),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              icon: const Icon(Icons.lock_open_rounded, size: 16),
              label: const Text(
                "Grant Camera Access",
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              onPressed: _requestPermission,
            ),
          ],
        ),
      );
    }

    // Permission is granted: Render live camera preview
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_scannerController != null)
          MobileScanner(
            controller: _scannerController,
            onDetect: _onDetect,
            errorBuilder: (context, error) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: Color(0xFFF59E0B), size: 36),
                      const SizedBox(height: 8),
                      Text(
                        error.errorCode == MobileScannerErrorCode.permissionDenied
                            ? "Camera permission denied"
                            : "Camera error: ${error.errorCode.name}",
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton(
                        onPressed: _checkPermission,
                        child: const Text("Retry"),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),

        // Cyber Corner Viewfinder Reticle
        Center(
          child: SizedBox(
            width: 190,
            height: 190,
            child: CustomPaint(
              painter: _ScannerOverlayPainter(
                borderColor: Colors.white.withValues(alpha: 0.85),
                borderRadius: 16,
                borderLength: 26,
                borderWidth: 3.5,
              ),
            ),
          ),
        ),

        // Animated Laser Sweep Line (inside viewfinder)
        AnimatedBuilder(
          animation: _animController,
          builder: (context, child) {
            return Positioned(
              top: 55 + _animController.value * 180,
              left: 45,
              right: 45,
              child: Container(
                height: 2,
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: Colors.redAccent.withValues(alpha: 0.85),
                      blurRadius: 10,
                      spreadRadius: 2,
                    ),
                  ],
                  color: Colors.redAccent,
                ),
              ),
            );
          },
        ),

        // Top Right Controls (Torch & Camera Switch)
        Positioned(
          top: 12,
          right: 12,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ScannerControlButton(
                icon: _torchEnabled ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                isActive: _torchEnabled,
                onPressed: _toggleTorch,
                tooltip: "Flashlight",
              ),
              const SizedBox(width: 8),
              _ScannerControlButton(
                icon: Icons.flip_camera_ios_rounded,
                isActive: false,
                onPressed: _switchCamera,
                tooltip: "Flip Camera",
              ),
            ],
          ),
        ),

        // Bottom Guidance Text
        Positioned(
          bottom: 12,
          left: 16,
          right: 16,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
              ),
              child: const Text(
                "Point camera at any QR code to analyze link",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),

        // Analyzing Overlay
        if (_isAnalyzing)
          Container(
            color: Colors.black.withValues(alpha: 0.8),
            alignment: Alignment.center,
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 30,
                  height: 30,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                ),
                SizedBox(height: 14),
                Text(
                  "Inspecting QR Payload...",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  "Checking destination & redirect chain",
                  style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ScannerControlButton extends StatelessWidget {
  final IconData icon;
  final bool isActive;
  final VoidCallback onPressed;
  final String tooltip;

  const _ScannerControlButton({
    required this.icon,
    required this.isActive,
    required this.onPressed,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.6),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        icon: Icon(icon, color: isActive ? const Color(0xFFFACC15) : Colors.white, size: 20),
        tooltip: tooltip,
        onPressed: onPressed,
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

class _ScannerOverlayPainter extends CustomPainter {
  final Color borderColor;
  final double borderRadius;
  final double borderLength;
  final double borderWidth;

  _ScannerOverlayPainter({
    required this.borderColor,
    this.borderRadius = 16,
    this.borderLength = 28,
    this.borderWidth = 3.5,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = borderColor
      ..strokeWidth = borderWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final r = borderRadius;
    final l = borderLength;

    // Top-left
    final tlPath = Path()
      ..moveTo(rect.left, rect.top + l)
      ..lineTo(rect.left, rect.top + r)
      ..arcToPoint(Offset(rect.left + r, rect.top), radius: Radius.circular(r))
      ..lineTo(rect.left + l, rect.top);
    canvas.drawPath(tlPath, paint);

    // Top-right
    final trPath = Path()
      ..moveTo(rect.right - l, rect.top)
      ..lineTo(rect.right - r, rect.top)
      ..arcToPoint(Offset(rect.right, rect.top + r), radius: Radius.circular(r))
      ..lineTo(rect.right, rect.top + l);
    canvas.drawPath(trPath, paint);

    // Bottom-left
    final blPath = Path()
      ..moveTo(rect.left, rect.bottom - l)
      ..lineTo(rect.left, rect.bottom - r)
      ..arcToPoint(Offset(rect.left + r, rect.bottom), radius: Radius.circular(r))
      ..lineTo(rect.left + l, rect.bottom);
    canvas.drawPath(blPath, paint);

    // Bottom-right
    final brPath = Path()
      ..moveTo(rect.right - l, rect.bottom)
      ..lineTo(rect.right - r, rect.bottom)
      ..arcToPoint(Offset(rect.right, rect.bottom - r), radius: Radius.circular(r))
      ..lineTo(rect.right, rect.bottom - l);
    canvas.drawPath(brPath, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

