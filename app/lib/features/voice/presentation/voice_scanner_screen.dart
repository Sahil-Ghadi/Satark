import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../../scan/providers/scan_provider.dart';

class VoiceScannerScreen extends ConsumerStatefulWidget {
  const VoiceScannerScreen({super.key});

  @override
  ConsumerState<VoiceScannerScreen> createState() => _VoiceScannerScreenState();
}

class _VoiceScannerScreenState extends ConsumerState<VoiceScannerScreen>
    with SingleTickerProviderStateMixin {
  final _transcriptController = TextEditingController();
  final SpeechToText _speechToText = SpeechToText();
  bool _speechEnabled = false;
  bool _isAnalyzing = false;
  bool _isRecording = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  Map<String, dynamic>? _analysisResult;
  String _activeTab = "mic"; // 'mic' | 'upload' | 'presets'
  String _liveStatus = "Ready to listen to call or speech";

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  // Real-world high-profile Indian & global vishing presets for quick testing
  final List<Map<String, String>> _fraudPresets = [
    {
      "title": "Digital Arrest / Police Impersonation",
      "badge": "CRITICAL RISK",
      "color": "red",
      "text":
          "This is Senior Inspector Rajesh Sharma calling from Delhi Cyber Crime Police HQ. A courier parcel registered under your Aadhaar card containing narcotics and fake passports was intercepted at Mumbai airport customs. A non-bailable arrest warrant has been signed against you by the magistrate. You are in digital custody right now. Do not disconnect this Skype call, keep this strictly confidential, and immediately transfer ₹95,000 to the court verification escrow account to avoid immediate police arrival at your home.",
    },
    {
      "title": "SBI KYC Expiry & OTP Trap",
      "badge": "BANKING SCAM",
      "color": "red",
      "text":
          "Good morning sir, I am calling from State Bank of India main branch Mumbai. Your account PAN-KYC is expiring in 2 hours and your debit card will be blocked permanently tonight. I have generated a fast re-verification code to your mobile number. Kindly read out the 6-digit OTP code immediately right now so I can unblock your account.",
    },
    {
      "title": "AnyDesk Remote Device Takeover",
      "badge": "DEVICE TAKEOVER",
      "color": "red",
      "text":
          "Sir your Google Pay transaction failed and money is stuck on server. To refund your amount immediately, open Google Play Store and install AnyDesk or TeamViewer QuickSupport app. Once installed, read out the 9-digit remote address code displayed on screen and accept the permission request so our technician can clear the pending refund.",
    },
    {
      "title": "Electricity Disconnection Warning",
      "badge": "UTILITY FRAUD",
      "color": "orange",
      "text":
          "Dear consumer, your electricity power will be disconnected tonight at 9:30 PM from the power station because your previous month bill was not updated in our software. Immediately call our state electricity executive officer at 9876543210 and pay 10 rupees test fee via the provided link to update your bill.",
    },
    {
      "title": "Legitimate Bank Inquiry (Safe)",
      "badge": "GENUINE CALL",
      "color": "green",
      "text":
          "Hello, I am calling from HDFC Bank to notify you that your newly ordered credit card has been dispatched via BlueDart courier with tracking number BD10294. Please have your photo ID ready for physical delivery. We never ask for your card PIN, password, or OTP over call.",
    },
  ];

  @override
  void initState() {
    super.initState();
    _initSpeech();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.25).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  String _accumulatedTranscript = "";

  Future<void> _initSpeech() async {
    try {
      _speechEnabled = await _speechToText.initialize(
        onError: (val) {
          if (mounted) {
            // If recognized error is not fatal and user is still recording, auto-resume
            if (_isRecording) {
              Future.delayed(const Duration(milliseconds: 300), () {
                if (_isRecording && mounted) _resumeListeningIfNeeded();
              });
            }
          }
        },
        onStatus: (val) {
          if (mounted) {
            // Keep speech recognizer alive continuously for speakerphone calls
            if (_isRecording && (val == "done" || val == "notListening")) {
              _resumeListeningIfNeeded();
            } else if (!_isRecording && (val == "done" || val == "notListening")) {
              setState(() => _liveStatus = "Listening stopped");
            }
          }
        },
      );
      if (mounted) setState(() {});
    } catch (e) {
      _speechEnabled = false;
    }
  }

  void _resumeListeningIfNeeded() {
    if (!_isRecording || !mounted) return;
    try {
      if (!_speechToText.isListening) {
        _speechToText.listen(
          onResult: _onSpeechResult,
          listenOptions: SpeechListenOptions(
            listenFor: const Duration(minutes: 10),
            pauseFor: const Duration(seconds: 15),
            partialResults: true,
            cancelOnError: false,
            listenMode: ListenMode.dictation,
          ),
        );
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _speechToText.stop();
    _pulseController.dispose();
    _transcriptController.dispose();
    super.dispose();
  }

  void _toggleLiveListening() {
    if (_isRecording) {
      _stopListeningAndAnalyze();
    } else {
      _startLiveListening();
    }
  }

  Future<void> _startLiveListening() async {
    if (!_speechEnabled) {
      await _initSpeech();
    }

    setState(() {
      _isRecording = true;
      _recordSeconds = 0;
      _accumulatedTranscript = "";
      _transcriptController.clear();
      _analysisResult = null;
      _liveStatus = "Recording call on speakerphone (WhatsApp / Phone call)...";
    });

    // Start live microphone / speaker stream
    try {
      if (_speechEnabled) {
        await _speechToText.listen(
          onResult: _onSpeechResult,
          listenOptions: SpeechListenOptions(
            listenFor: const Duration(minutes: 10),
            pauseFor: const Duration(seconds: 15),
            partialResults: true,
            cancelOnError: false,
            listenMode: ListenMode.dictation,
          ),
        );
      } else {
        setState(() {
          _liveStatus = "Mic ready. Put call on speakerphone and speak.";
        });
      }
    } catch (e) {
      setState(() {
        _liveStatus = "Mic active (notice: $e)";
      });
    }

    // Keep timer updating UI
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() => _recordSeconds++);
      }
    });
  }

  void _onSpeechResult(SpeechRecognitionResult result) {
    if (mounted) {
      setState(() {
        if (result.finalResult) {
          if (_accumulatedTranscript.isNotEmpty) {
            _accumulatedTranscript += " ${result.recognizedWords}";
          } else {
            _accumulatedTranscript = result.recognizedWords;
          }
          _transcriptController.text = _accumulatedTranscript;
        } else {
          final current = _accumulatedTranscript.isNotEmpty
              ? "$_accumulatedTranscript ${result.recognizedWords}"
              : result.recognizedWords;
          _transcriptController.text = current;
        }
        _liveStatus = "Recording & transcribing live call speech...";
      });
    }
  }

  Future<void> _stopListeningAndAnalyze() async {
    _recordTimer?.cancel();
    try {
      await _speechToText.stop();
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _isRecording = false;
      _liveStatus = "Captured audio transcript";
    });

    final recordedText = _transcriptController.text.trim();
    if (recordedText.isNotEmpty) {
      _analyzeVoice(recordedText);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("No speech was detected. Please try speaking closer to the microphone or test a preset scenario."),
          backgroundColor: Color(0xFF141414),
        ),
      );
    }
  }

  Future<void> _analyzeVoice([String? customTranscript]) async {
    final text = customTranscript ?? _transcriptController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please speak, paste a transcript, or select a sample scenario.")),
      );
      return;
    }

    setState(() {
      _isAnalyzing = true;
      _transcriptController.text = text;
      _analysisResult = null;
    });

    try {
      final client = ref.read(apiClientProvider);
      final res = await client.analyzeVoice(transcript: text);
      if (!mounted) return;
      setState(() {
        _isAnalyzing = false;
        _analysisResult = res;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAnalyzing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Voice analysis error: $e")),
      );
    }
  }

  Future<void> _pickAndUploadAudioFile() async {
    try {
      List<PlatformFile> files;
      try {
        files = await FilePicker.pickFiles(
          type: FileType.audio,
        );
      } catch (_) {
        files = await FilePicker.pickFiles(
          type: FileType.any,
        );
      }

      if (files.isEmpty) {
        return; // User cancelled the picker
      }

      final file = files.first;
      final path = file.path;
      final fileName = file.name;

      if (path == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not read chosen file path")),
        );
        return;
      }

      setState(() {
        _isAnalyzing = true;
        _analysisResult = null;
        _transcriptController.text = "Uploading and transcribing: $fileName...";
      });

      final client = ref.read(apiClientProvider);
      final res = await client.analyzeVoice(
        filePath: path,
        fileName: fileName,
      );

      if (!mounted) return;
      setState(() {
        _isAnalyzing = false;
        _analysisResult = res;
        _transcriptController.text = res["transcript"] as String? ?? "Audio transcribed successfully.";
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAnalyzing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Audio upload error: $e"),
          backgroundColor: const Color(0xFF1F1215),
        ),
      );
    }
  }

  Color _getVerdictColor(String verdict) {
    switch (verdict.toLowerCase()) {
      case "safe":
        return const Color(0xFF10B981);
      case "suspicious":
        return const Color(0xFFF59E0B);
      case "dangerous":
      default:
        return const Color(0xFFFF334B);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0E12),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F0E12),
        elevation: 0,
        title: const Row(
          children: [
            Icon(Icons.record_voice_over_rounded, color: Color(0xFFFF334B), size: 22),
            SizedBox(width: 10),
            Text(
              "Voice Vishing Shield",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 18,
                letterSpacing: -0.2,
              ),
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Mode Selector Tabs (Live Mic / Upload File / Scam Presets)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFF1B1921),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildTabButton(
                      id: "mic",
                      icon: Icons.mic_rounded,
                      label: "Live Mic",
                    ),
                  ),
                  Expanded(
                    child: _buildTabButton(
                      id: "upload",
                      icon: Icons.upload_file_rounded,
                      label: "Audio File",
                    ),
                  ),
                  Expanded(
                    child: _buildTabButton(
                      id: "presets",
                      icon: Icons.flash_on_rounded,
                      label: "Scam Presets",
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // Tab 1: Live Microphone / Speakerphone Listener
            if (_activeTab == "mic") ...[
              _buildLiveMicCard(),
            ],

            // Tab 2: Upload Audio File
            if (_activeTab == "upload") ...[
              _buildUploadCard(),
            ],

            // Tab 3: Sample Scam Scenarios
            if (_activeTab == "presets") ...[
              _buildPresetsCard(),
            ],

            const SizedBox(height: 18),

            // Transcript text area (editable for inspection)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF16141C),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "CALL TRANSCRIPT STREAM",
                        style: TextStyle(
                          color: Color(0xFF9E9E9E),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                      if (_transcriptController.text.isNotEmpty)
                        GestureDetector(
                          onTap: () => setState(() => _transcriptController.clear()),
                          child: const Text(
                            "Clear",
                            style: TextStyle(color: Color(0xFFFF8595), fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0D0B12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                    ),
                    child: TextField(
                      controller: _transcriptController,
                      maxLines: 4,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        height: 1.45,
                        fontFamily: "monospace",
                      ),
                      decoration: InputDecoration(
                        filled: false,
                        fillColor: Colors.transparent,
                        contentPadding: EdgeInsets.zero,
                        hintText: "Spoken transcript appears here in real-time or type here...",
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.32),
                          fontSize: 12.5,
                          fontFamily: "sans-serif",
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF282534),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _isAnalyzing ? null : () => _analyzeVoice(),
                      icon: _isAnalyzing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.analytics_rounded, size: 18),
                      label: Text(
                        _isAnalyzing ? "Analyzing Intent & Coercion..." : "Analyze Transcript",
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Analysis Result Section
            if (_analysisResult != null) ...[
              _buildAnalysisResultCard(_analysisResult!),
            ],

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton({required String id, required IconData icon, required String label}) {
    final isSelected = _activeTab == id;
    return GestureDetector(
      onTap: () => setState(() => _activeTab = id),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF2E2B3A) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: isSelected ? Colors.white : const Color(0xFF8E8E93),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isSelected ? Colors.white : const Color(0xFF8E8E93),
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 11.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveMicCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF16141C),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _isRecording
              ? const Color(0xFFFF334B).withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "LIVE CALL INTERCEPTOR",
                    style: TextStyle(
                      color: Color(0xFFB0B0B0),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    "Put suspicious call on speakerphone",
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
              if (_isRecording)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF334B).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFFF334B).withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFF334B),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        "00:0${_recordSeconds}s REC",
                        style: const TextStyle(
                          color: Color(0xFFFF334B),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),

          const SizedBox(height: 24),

          // Central Microphone Button with Animated Pulse
          GestureDetector(
            onTap: _toggleLiveListening,
            child: ScaleTransition(
              scale: _isRecording ? _pulseAnimation : const AlwaysStoppedAnimation(1.0),
              child: Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _isRecording ? const Color(0xFFFF334B) : const Color(0xFF2E2B3A),
                  boxShadow: [
                    BoxShadow(
                      color: _isRecording
                          ? const Color(0xFFFF334B).withValues(alpha: 0.45)
                          : Colors.black.withValues(alpha: 0.3),
                      blurRadius: _isRecording ? 30 : 12,
                      spreadRadius: _isRecording ? 4 : 0,
                    ),
                  ],
                ),
                child: Icon(
                  _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                  color: Colors.white,
                  size: 44,
                ),
              ),
            ),
          ),

          const SizedBox(height: 16),

          Text(
            _isRecording ? "🔴 Listening... (Tap button to Stop & Inspect)" : "Tap Mic to Start Live Listening",
            style: TextStyle(
              color: _isRecording ? const Color(0xFFFF334B) : Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _liveStatus,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _isRecording ? const Color(0xFFFF8595) : const Color(0xFF7E7E88),
              fontSize: 12,
              fontWeight: _isRecording ? FontWeight.w600 : FontWeight.normal,
              height: 1.3,
            ),
          ),
          if (_isRecording) ...[
            const SizedBox(height: 14),
            SizedBox(
              height: 42,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF334B),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                ),
                onPressed: _stopListeningAndAnalyze,
                icon: const Icon(Icons.stop_circle_rounded, size: 20),
                label: const Text(
                  "Stop & Analyze Spoken Words",
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildUploadCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF16141C),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        children: [
          const Icon(Icons.audio_file_rounded, color: Color(0xFF10B981), size: 48),
          const SizedBox(height: 12),
          const Text(
            "Upload Call Recording / Audio File",
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
          ),
          const SizedBox(height: 6),
          const Text(
            "Supports .mp3, .wav, .m4a call recordings, WhatsApp audio notes, and voicemails.",
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF8E8E93), fontSize: 12),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: const Color(0xFF04281E),
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _pickAndUploadAudioFile,
              icon: const Icon(Icons.folder_open_rounded, size: 20),
              label: const Text(
                "Select Audio File (.m4a / .mp3)",
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPresetsCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            "TEST REAL-WORLD CALL SCENARIOS",
            style: TextStyle(
              color: Color(0xFF9E9E9E),
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
        ),
        const SizedBox(height: 10),
        ..._fraudPresets.map((preset) {
          final isRed = preset["color"] == "red";
          final isOrange = preset["color"] == "orange";
          final badgeColor = isRed
              ? const Color(0xFFFF334B)
              : (isOrange ? const Color(0xFFF59E0B) : const Color(0xFF10B981));

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              onTap: () {
                _analyzeVoice(preset["text"]!);
              },
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF16141C),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top row: Category Badge on left, 'Simulate Call' CTA on right
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: badgeColor.withValues(alpha: 0.28)),
                          ),
                          child: Text(
                            preset["badge"]!,
                            style: TextStyle(
                              color: badgeColor,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Row(
                          children: [
                            Text(
                              "Simulate",
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.42),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(Icons.arrow_forward_ios_rounded, color: Colors.white.withValues(alpha: 0.3), size: 10),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Content Row: Circular threat icon + Title & Subtitle
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isRed ? Icons.warning_rounded : Icons.shield_rounded,
                            color: badgeColor,
                            size: 16,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                preset["title"]!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                preset["text"]!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.55),
                                  fontSize: 11.5,
                                  height: 1.35,
                                ),
                              ),
                            ],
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

  Widget _buildAnalysisResultCard(Map<String, dynamic> res) {
    final verdict = res["verdict"] as String? ?? "dangerous";
    final riskScore = (res["risk_score"] as num?)?.toDouble() ?? 0.0;
    final color = _getVerdictColor(verdict);
    final intents = (res["detected_intents"] as List<dynamic>?) ?? [];
    final advice = (res["advice"] as List<dynamic>?) ?? [];
    final explanation = res["explanation"] as String? ?? "";
    final scamType = res["scam_type"] as String? ?? "Detected Threat";
    final radar = res["manipulation_radar"] as Map<String, dynamic>? ?? {};

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF16141C),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.15),
            blurRadius: 20,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Verdict Banner
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  verdict == "safe" ? Icons.verified_user_rounded : Icons.gpp_bad_rounded,
                  color: color,
                  size: 24,
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    verdict.toUpperCase(),
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: color,
                      letterSpacing: 1.2,
                    ),
                  ),
                  Text(
                    scamType,
                    style: const TextStyle(color: Color(0xFFB0B0B0), fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  "${(riskScore * 100).toStringAsFixed(0)}% Risk",
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: color,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Psychological Manipulation Levers (Urgency, Authority, Fear, Isolation, Financial Demand)
          if (radar.isNotEmpty && verdict != "safe") ...[
            const Text(
              "PSYCHOLOGICAL COERCION TACTICS",
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF9E9E9E), letterSpacing: 1.1),
            ),
            const SizedBox(height: 10),
            _buildManipulationMeter("Urgency / Pressure", (radar["urgency"] as num?)?.toDouble() ?? 0.0),
            _buildManipulationMeter("False Authority / Police", (radar["authority"] as num?)?.toDouble() ?? 0.0),
            _buildManipulationMeter("Fear / Arrest Intimidation", (radar["fear"] as num?)?.toDouble() ?? 0.0),
            _buildManipulationMeter("Isolation ('Don't tell')", (radar["isolation"] as num?)?.toDouble() ?? 0.0),
            _buildManipulationMeter("Financial / OTP Demand", (radar["financial_demand"] as num?)?.toDouble() ?? 0.0),
            const SizedBox(height: 14),
          ],

          // Detected Intents Chips
          if (intents.isNotEmpty) ...[
            const Text(
              "DETECTED FRAUD INDICATORS",
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF9E9E9E), letterSpacing: 1.1),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: intents.map((i) {
                final evidence = i["evidence"] as String? ?? "";
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: color.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    evidence,
                    style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
          ],

          // Explanation
          const Text(
            "ASSESSMENT",
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF9E9E9E), letterSpacing: 1.1),
          ),
          const SizedBox(height: 6),
          Text(
            explanation,
            style: const TextStyle(fontSize: 12.5, height: 1.45, color: Colors.white70),
          ),
          const SizedBox(height: 14),

          // Action Plan
          if (advice.isNotEmpty) ...[
            const Text(
              "IMMEDIATE ACTION PLAN",
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF9E9E9E), letterSpacing: 1.1),
            ),
            const SizedBox(height: 8),
            ...advice.map((adv) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 15),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          adv.toString(),
                          style: const TextStyle(fontSize: 12, color: Colors.white, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                )),
          ],
        ],
      ),
    );
  }

  Widget _buildManipulationMeter(String label, double value) {
    if (value <= 0.05) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
              Text("${(value * 100).toInt()}%", style: const TextStyle(color: Color(0xFFFF8595), fontSize: 11, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 5,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
              valueColor: const AlwaysStoppedAnimation(Color(0xFFFF334B)),
            ),
          ),
        ],
      ),
    );
  }
}
