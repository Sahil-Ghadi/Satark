import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/network/api_client.dart';
import '../../../core/services/sms_service.dart';
import '../../../core/services/tts_service.dart';
import '../../../core/theme/app_colors.dart';

class VoiceVerdictData {
  final String hindi;
  final String? hindiDevanagari;
  final String english;
  final String threatLevel;
  final String summarySpoken;
  final String title;
  final String? detectedBrand;
  final String? actionAdvice;

  VoiceVerdictData({
    required this.hindi,
    this.hindiDevanagari,
    required this.english,
    required this.threatLevel,
    required this.summarySpoken,
    this.title = "Voice Verdict",
    this.detectedBrand,
    this.actionAdvice,
  });

  factory VoiceVerdictData.fromJson(Map<String, dynamic> json) {
    return VoiceVerdictData(
      hindi: json['hindi'] as String? ?? '',
      hindiDevanagari: json['hindi_devanagari'] as String?,
      english: json['english'] as String? ?? '',
      threatLevel: (json['threat_level'] as String? ?? 'info').toLowerCase(),
      summarySpoken: json['summary_spoken'] as String? ?? '',
      title: json['title'] as String? ?? 'Voice Verdict',
      detectedBrand: json['detected_brand'] as String?,
      actionAdvice: json['action_advice'] as String?,
    );
  }
}

class CopilotMessage {
  final String id;
  final bool isUser;
  final String text;
  final String? toolUsed;
  final Map<String, dynamic>? toolOutput;
  final String? modelUsed;
  final VoiceVerdictData? voiceVerdict;
  final DateTime timestamp;

  CopilotMessage({
    required this.id,
    required this.isUser,
    required this.text,
    this.toolUsed,
    this.toolOutput,
    this.modelUsed,
    this.voiceVerdict,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

class CopilotScreen extends StatefulWidget {
  final String? initialQuery;
  final bool isEmbedded;

  const CopilotScreen({
    super.key,
    this.initialQuery,
    this.isEmbedded = false,
  });

  @override
  State<CopilotScreen> createState() => _CopilotScreenState();
}

class _CopilotScreenState extends State<CopilotScreen> with SingleTickerProviderStateMixin {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ApiClient _apiClient = ApiClient();
  final SpeechToText _speechToText = SpeechToText();
  final TtsService _ttsService = TtsService();

  final List<CopilotMessage> _messages = [];
  bool _isLoading = false;
  bool _speechEnabled = false;
  bool _isListening = false;
  String _liveSpeechText = "";

  // Vernacular Audio Warnings (Voice Verdict in Hindi / English)
  bool _autoSpeakVerdict = true; // Automatically speaks verdict aloud on arrival
  String _activeLang = "en"; // 'en' = English (Default), 'hi' = Hindi / Hinglish
  final double _activeSpeechRate = 0.50; // Balanced cadence for vernacular speech
  final Map<String, String> _cardLanguageOverride = {};

  // Real-time device SMS tracking
  DeviceSms? _latestSms;
  List<DeviceSms> _recentSmsList = [];
  bool _hasNewIncomingSms = false;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  void _onTtsStateChanged() {
    if (mounted) setState(() {});
  }

  void _onLiveSmsReceived(DeviceSms sms) {
    if (mounted) {
      setState(() {
        _latestSms = sms;
        _recentSmsList.insert(0, sms);
        _hasNewIncomingSms = true;
      });
      HapticFeedback.heavyImpact();
    }
  }

  @override
  void initState() {
    super.initState();
    _initSpeech();
    _refreshDeviceSms();

    // Multicast live SMS listener across app screens
    SmsService.addSmsListener(_onLiveSmsReceived);

    // Initialize Vernacular TTS engine
    _ttsService.setLanguage('en');
    _ttsService.isSpeakingNotifier.addListener(_onTtsStateChanged);
    _ttsService.currentSpeakingIdNotifier.addListener(_onTtsStateChanged);

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.25).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Initial greeting message with clean English default
    _messages.add(
      CopilotMessage(
        id: "msg_welcome",
        isUser: false,
        text: "Hello! I am your AI Security Copilot.\n\n"
            "Ask me to analyze any suspicious bank SMS, verify hidden links, or trace domain ownership. "
            "I provide clear, plain-language security verdicts to protect you and your family.",
        voiceVerdict: VoiceVerdictData(
          hindi: "Namaste! Main aapka PhishGuard AI Security Copilot hoon. Kisi bhi sandigdh bank SMS ya link ki jaanch karwane ke liye mujhse poochein.",
          hindiDevanagari: "नमस्ते! मैं आपका फ़िशगार्ड AI सिक्योरिटी कोपायलट हूँ। किसी भी संदिग्ध बैंक SMS या लिंक की जाँच करवाने के लिए मुझसे पूछें।",
          english: "Hello! I am your AI Security Copilot. Ask me to inspect any suspicious SMS, verify a link, or check sender legitimacy.",
          threatLevel: "info",
          summarySpoken: "Hello! I am your AI Security Copilot. Ask me to inspect any suspicious SMS, verify a link, or check sender legitimacy.",
          title: "AI Security Assistant",
          actionAdvice: "Never share one-time passcodes (OTP) or personal banking credentials.",
        ),
      ),
    );

    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleSend(widget.initialQuery!);
      });
    }
  }

  Future<void> _refreshDeviceSms() async {
    try {
      final messages = await SmsService.getInboxMessages(limit: 25);
      if (mounted && messages.isNotEmpty) {
        setState(() {
          _latestSms = messages.first;
          _recentSmsList = messages;
        });
      }
    } catch (e) {
      debugPrint("Error fetching device SMS in copilot: $e");
    }
  }

  Future<void> _initSpeech() async {
    try {
      _speechEnabled = await _speechToText.initialize(
        onError: (err) {
          debugPrint("Speech error: $err");
          if (mounted) {
            setState(() => _isListening = false);
          }
        },
        onStatus: (status) {
          debugPrint("Speech status: $status");
          if (mounted && (status == "done" || status == "notListening")) {
            setState(() => _isListening = false);
          }
        },
      );
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint("Speech init exception: $e");
      _speechEnabled = false;
    }
  }

  Future<void> _toggleListening() async {
    HapticFeedback.lightImpact();
    if (_isListening) {
      try {
        await _speechToText.stop();
      } catch (_) {}
      setState(() => _isListening = false);
      if (_textController.text.trim().isNotEmpty) {
        final query = _textController.text.trim();
        _handleSend(query);
      }
    } else {
      if (!_speechEnabled) {
        await _initSpeech();
      }
      if (!_speechEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Microphone or speech permission not available. Please grant mic permission."),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      setState(() {
        _isListening = true;
        _liveSpeechText = "";
      });

      await _speechToText.listen(
        onResult: (SpeechRecognitionResult result) {
          if (mounted) {
            setState(() {
              _liveSpeechText = result.recognizedWords;
              _textController.text = result.recognizedWords;
            });
            if (result.finalResult && result.recognizedWords.trim().isNotEmpty) {
              final query = result.recognizedWords.trim();
              _handleSend(query);
            }
          }
        },
        listenOptions: SpeechListenOptions(
          listenFor: const Duration(seconds: 40),
          pauseFor: const Duration(seconds: 4),
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.dictation,
        ),
      );
    }
  }

  Future<void> _handleSend(String query) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty || _isLoading) return;

    if (_isListening) {
      try {
        await _speechToText.stop();
      } catch (_) {}
      _isListening = false;
    }

    _textController.clear();
    HapticFeedback.selectionClick();

    setState(() {
      _messages.add(
        CopilotMessage(
          id: "usr_${DateTime.now().millisecondsSinceEpoch}",
          isUser: true,
          text: cleanQuery,
        ),
      );
      _isLoading = true;
      _hasNewIncomingSms = false; // Reset incoming alert once user initiates action
    });

    _scrollToBottom();

    // Dynamically refresh SMS in real time to guarantee up-to-the-second accuracy
    await _refreshDeviceSms();

    final recentSmsPayload = _recentSmsList
        .map((m) => {"sender": m.sender, "body": m.body})
        .toList();

    try {
      final res = await _apiClient.chatCopilot(
        query: cleanQuery,
        lastSmsBody: _latestSms?.body,
        lastSmsSender: _latestSms?.sender,
        recentSmsList: recentSmsPayload,
        lang: _activeLang,
      );

      final agentReply = res["response"] as String? ?? "Analysis completed.";
      final toolUsed = res["tool_used"] as String?;
      final toolOutput = res["tool_output"] as Map<String, dynamic>?;
      final modelUsed = res["model_used"] as String?;
      final voiceVerdictJson = res["voice_verdict"] as Map<String, dynamic>?;
      final voiceVerdict = voiceVerdictJson != null ? VoiceVerdictData.fromJson(voiceVerdictJson) : null;

      final newMsgId = "bot_${DateTime.now().millisecondsSinceEpoch}";
      final newBotMsg = CopilotMessage(
        id: newMsgId,
        isUser: false,
        text: agentReply,
        toolUsed: toolUsed,
        toolOutput: toolOutput,
        modelUsed: modelUsed,
        voiceVerdict: voiceVerdict,
      );

      if (mounted) {
        setState(() {
          _messages.add(newBotMsg);
          _isLoading = false;
        });
        _scrollToBottom();
      }

      // Auto-speak vernacular warning aloud for non-tech-savvy/elderly user defense
      if (_autoSpeakVerdict && voiceVerdict != null) {
        final textToSpeak = _activeLang == 'hi' ? voiceVerdict.hindi : voiceVerdict.english;
        _ttsService.speak(
          textToSpeak,
          devanagariText: voiceVerdict.hindiDevanagari,
          language: _activeLang,
          messageId: newMsgId,
          rate: _activeSpeechRate,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _messages.add(
            CopilotMessage(
              id: "bot_err_${DateTime.now().millisecondsSinceEpoch}",
              isUser: false,
              text: "⚠️ Copilot Tool execution encountered an issue: $e\n\nEnsure backend server is running.",
            ),
          );
          _isLoading = false;
        });
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _ttsService.isSpeakingNotifier.removeListener(_onTtsStateChanged);
    _ttsService.currentSpeakingIdNotifier.removeListener(_onTtsStateChanged);
    _ttsService.stop();
    SmsService.removeSmsListener(_onLiveSmsReceived);
    _pulseController.dispose();
    _speechToText.stop();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: !widget.isEmbedded,
        leading: widget.isEmbedded
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: Color(0xFF141414)),
                onPressed: () => Navigator.pop(context),
              ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFF141414),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 16),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    "AI Security Copilot",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF141414),
                      letterSpacing: -0.3,
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Color(0xFF15803D),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Flexible(
                        child: Text(
                          "5 Tools Active",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF15803D),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // Vernacular Language Selector: [ 🇮🇳 HI ] / [ 🇬🇧 EN ]
          InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              final nextLang = _activeLang == 'hi' ? 'en' : 'hi';
              setState(() {
                _activeLang = nextLang;
              });
              _ttsService.setLanguage(nextLang);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(nextLang == 'hi'
                      ? "🇮🇳 Vernacular Voice: Hindi (हिंदी) active"
                      : "🇬🇧 Vernacular Voice: English active"),
                  duration: const Duration(seconds: 1),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Text(
                _activeLang == 'hi' ? "🇮🇳 HI" : "🇬🇧 EN",
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),

          // Auto-Speak Verdict Speaker Toggle
          IconButton(
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
            icon: Icon(
              _autoSpeakVerdict ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              size: 20,
              color: _autoSpeakVerdict ? const Color(0xFF16A34A) : const Color(0xFF94A3B8),
            ),
            tooltip: _autoSpeakVerdict
                ? "Auto-Speak Warning: ON"
                : "Auto-Speak Warning: OFF",
            onPressed: () {
              HapticFeedback.mediumImpact();
              setState(() {
                _autoSpeakVerdict = !_autoSpeakVerdict;
              });
              if (!_autoSpeakVerdict && _ttsService.isSpeaking) {
                _ttsService.stop();
              }
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(_autoSpeakVerdict
                      ? "🎙️ Auto-Speak Vernacular Warning ON"
                      : "🔇 Vernacular Audio muted"),
                  duration: const Duration(seconds: 1),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
          ),
          const SizedBox(width: 2),

          // Consolidated Menu for Sync SMS & Clear Chat (Eliminates AppBar button clutter)
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, size: 20, color: Color(0xFF64748B)),
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
            onSelected: (value) async {
              if (value == 'refresh') {
                final messenger = ScaffoldMessenger.of(context);
                await _refreshDeviceSms();
                if (mounted) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(_latestSms != null
                          ? "Synced latest SMS from ${_latestSms!.sender}"
                          : "Inbox scanned (No SMS found)"),
                      duration: const Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              } else if (value == 'clear') {
                setState(() => _messages.clear());
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'refresh',
                child: Row(
                  children: [
                    Icon(Icons.refresh_rounded, size: 18, color: Color(0xFF1E293B)),
                    SizedBox(width: 10),
                    Text("Sync Latest SMS", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'clear',
                child: Row(
                  children: [
                    Icon(Icons.delete_sweep_outlined, size: 18, color: Color(0xFFEF4444)),
                    SizedBox(width: 10),
                    Text("Clear Chat", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFEF4444))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ONE single correctly aligned Quick Prompt card (Visible before conversation starts)
            if (_messages.length <= 1) _buildRealTimeQuickPromptCard(),

            // Chat Message Stream
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                itemCount: _messages.length + (_isLoading ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == _messages.length && _isLoading) {
                    return _buildLoadingBubble();
                  }
                  final msg = _messages[index];
                  return _buildMessageBubble(msg);
                },
              ),
            ),

            // Speech Listening Indicator Overlay
            if (_isListening) _buildListeningBanner(),

            // Active Vernacular Voice Warning banner (when agent is speaking aloud)
            if (_ttsService.isSpeaking) _buildActiveSpeakingBanner(),

            // Unified clean chat input bar (Zero nested double borders, perfectly aligned)
            _buildInputBar(),
          ],
        ),
      ),
    );
  }

  /// Single, perfectly aligned real-time prompt card that reflects incoming device SMS live
  Widget _buildRealTimeQuickPromptCard() {
    final senderTitle = _latestSms != null ? "Analyze Last SMS (${_latestSms!.sender})" : "Analyze My Last SMS";
    final snippet = _latestSms != null
        ? _latestSms!.body.replaceAll('\n', ' ').trim()
        : "Tap to fetch and audit your device carrier inbox for smishing & OTP threats";

    final displaySnippet = snippet.length > 60 ? "${snippet.substring(0, 60)}..." : snippet;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _hasNewIncomingSms ? const Color(0xFF15803D) : const Color(0xFFE8E8E4),
                width: _hasNewIncomingSms ? 1.5 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => _handleSend("Analyze my last SMS for phishing and smishing risk"),
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: _hasNewIncomingSms ? const Color(0xFF15803D) : const Color(0xFF141414),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Center(
                          child: Icon(
                            _hasNewIncomingSms ? Icons.mark_chat_unread_rounded : Icons.sms_outlined,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    senderTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF141414),
                                    ),
                                  ),
                                ),
                                if (_hasNewIncomingSms) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEDF7EE),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: const Color(0xFFBBE5C2)),
                                    ),
                                    child: const Text(
                                      "NEW",
                                      style: TextStyle(
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF15803D),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 1),
                            Text(
                              displaySnippet,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF757575),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F7F5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE2E2DC)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Text(
                              "Run",
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF141414),
                              ),
                            ),
                            SizedBox(width: 2),
                            Icon(Icons.arrow_forward_rounded, size: 11, color: Color(0xFF141414)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildQuickActionChip(
                  icon: Icons.list_alt_rounded,
                  label: "List All My SMS",
                  prompt: "List all my SMS messages and give verdicts for each",
                ),
                const SizedBox(width: 6),
                _buildQuickActionChip(
                  icon: Icons.alt_route_rounded,
                  label: "Trace bit.ly/3xyz",
                  prompt: "Where does https://bit.ly/3xyz really go?",
                ),
                const SizedBox(width: 6),
                _buildQuickActionChip(
                  icon: Icons.dns_rounded,
                  label: "WHOIS Google",
                  prompt: "Who owns google.com and when was it created?",
                ),
                const SizedBox(width: 6),
                _buildQuickActionChip(
                  icon: Icons.psychology_outlined,
                  label: "Explain Safety Verdict",
                  prompt: "Explain why this message is safe or dangerous",
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionChip({
    required IconData icon,
    required String label,
    required String prompt,
  }) {
    return InkWell(
      onTap: () => _handleSend(prompt),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE4E4DF)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: const Color(0xFF141414)),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF141414),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(CopilotMessage msg) {
    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12, left: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF141414),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(4),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            msg.text,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              height: 1.35,
            ),
          ),
        ),
      );
    }

    // Bot / Copilot Message: render Unified Dashboard Card if verdict or tool output is present
    if (msg.voiceVerdict != null || msg.toolOutput != null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: _buildUnifiedDashboardCard(msg),
      );
    }

    // Standard conversational Bot Message
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12, right: 36),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(16),
          ),
          border: Border.all(color: const Color(0xFFE8E8E4)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              msg.text,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: Color(0xFF141414),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                InkWell(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    final isThisSpeaking = _ttsService.isSpeaking && _ttsService.currentSpeakingId == msg.id;
                    if (isThisSpeaking) {
                      _ttsService.stop();
                    } else {
                      final cardLang = _cardLanguageOverride[msg.id] ?? _activeLang;
                      _ttsService.speak(
                        msg.text,
                        language: cardLang,
                        messageId: msg.id,
                        rate: _activeSpeechRate,
                      );
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          (_ttsService.isSpeaking && _ttsService.currentSpeakingId == msg.id)
                              ? Icons.stop_circle_rounded
                              : Icons.volume_up_outlined,
                          size: 14,
                          color: (_ttsService.isSpeaking && _ttsService.currentSpeakingId == msg.id)
                              ? const Color(0xFFDC2626)
                              : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          (_ttsService.isSpeaking && _ttsService.currentSpeakingId == msg.id)
                              ? "Stop"
                              : "Listen",
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: (_ttsService.isSpeaking && _ttsService.currentSpeakingId == msg.id)
                                ? const Color(0xFFDC2626)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Minimal, clean Security Dashboard Card
  Widget _buildUnifiedDashboardCard(CopilotMessage msg) {
    final verdict = msg.voiceVerdict;
    final cardLang = _cardLanguageOverride[msg.id] ?? _activeLang;
    final isHindi = cardLang == 'hi';
    final spokenWarning = verdict != null
        ? (isHindi ? verdict.hindi : verdict.english)
        : msg.text;
    final devanagariText = verdict?.hindiDevanagari;
    final isThisSpeaking = _ttsService.isSpeaking && _ttsService.currentSpeakingId == msg.id;

    // Determine threat level
    String threatLevel = verdict?.threatLevel ?? 'info';
    if (threatLevel == 'info' && msg.toolOutput != null) {
      final v = msg.toolOutput!['verdict']?.toString().toUpperCase() ?? '';
      if (v.contains('DANGEROUS')) {
        threatLevel = 'dangerous';
      } else if (v.contains('SUSPICIOUS')) {
        threatLevel = 'suspicious';
      } else if (v.contains('SAFE')) {
        threatLevel = 'safe';
      }
    }

    Color badgeBg;
    Color badgeColor;
    String badgeTitle;
    IconData badgeIcon;

    switch (threatLevel) {
      case 'dangerous':
        badgeBg = const Color(0xFFFEE2E2);
        badgeColor = const Color(0xFFDC2626);
        badgeTitle = "DANGEROUS PHISHING";
        badgeIcon = Icons.dangerous_rounded;
        break;
      case 'suspicious':
        badgeBg = const Color(0xFFFEF3C7);
        badgeColor = const Color(0xFFB45309);
        badgeTitle = "SUSPICIOUS RISK";
        badgeIcon = Icons.warning_rounded;
        break;
      case 'safe':
        badgeBg = const Color(0xFFECFDF5);
        badgeColor = const Color(0xFF059669);
        badgeTitle = "VERIFIED SAFE";
        badgeIcon = Icons.verified_user_rounded;
        break;
      default:
        badgeBg = const Color(0xFFF1F5F9);
        badgeColor = const Color(0xFF0F172A);
        badgeTitle = "SECURITY ADVISORY";
        badgeIcon = Icons.info_rounded;
        break;
    }

    // Risk score percentage (e.g. 47.2%)
    double? riskScore;
    if (msg.toolOutput != null && msg.toolOutput!['risk_score'] != null) {
      riskScore = (msg.toolOutput!['risk_score'] as num).toDouble();
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14, right: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8E8E4), width: 1.2),
        boxShadow: AppColors.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Minimal Dashboard Status Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
            child: Row(
              children: [
                // Threat Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(badgeIcon, size: 12, color: badgeColor),
                      const SizedBox(width: 4),
                      Text(
                        badgeTitle,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: badgeColor,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
                if (riskScore != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F4F5),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFE4E4E7)),
                    ),
                    child: Text(
                      "${(riskScore * 100).toStringAsFixed(1)}% Risk",
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ],
                const Spacer(),

                // Audio Play / Stop Button
                InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    if (isThisSpeaking) {
                      _ttsService.stop();
                    } else {
                      _ttsService.speak(
                        spokenWarning,
                        devanagariText: devanagariText,
                        language: cardLang,
                        messageId: msg.id,
                        rate: _activeSpeechRate,
                      );
                    }
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141414),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isThisSpeaking ? Icons.stop_rounded : Icons.volume_up_rounded,
                          size: 12,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isThisSpeaking
                              ? (isHindi ? "बंद करें" : "Stop")
                              : (isHindi ? "सुनें" : "Listen"),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 5),

                // Language Switcher [ EN | HI ]
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4F4F5),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE4E4E7)),
                  ),
                  padding: const EdgeInsets.all(1.5),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildLanguageChip(
                        label: "EN",
                        isActive: !isHindi,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          setState(() => _cardLanguageOverride[msg.id] = 'en');
                          if (isThisSpeaking) {
                            _ttsService.speak(
                              verdict?.english ?? msg.text,
                              language: 'en',
                              messageId: msg.id,
                              rate: _activeSpeechRate,
                            );
                          }
                        },
                      ),
                      _buildLanguageChip(
                        label: "HI",
                        isActive: isHindi,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          setState(() => _cardLanguageOverride[msg.id] = 'hi');
                          if (isThisSpeaking) {
                            _ttsService.speak(
                              verdict?.hindi ?? msg.text,
                              devanagariText: verdict?.hindiDevanagari,
                              language: 'hi',
                              messageId: msg.id,
                              rate: _activeSpeechRate,
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1, thickness: 1, color: Color(0xFFEFEFEA)),

          // 2. Direct Security Verdict (Conversational plain language)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Text(
              spokenWarning,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF141414),
                height: 1.45,
                letterSpacing: -0.15,
              ),
            ),
          ),

          // 3. Compact Metrics (If tool output is present)
          if (msg.toolOutput != null) _buildDashboardMetrics(msg.toolUsed, msg.toolOutput!),

          // 4. Action Advice Banner
          if (verdict?.actionAdvice != null && verdict!.actionAdvice!.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F4F5),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFE4E4E7)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.shield_outlined, size: 13, color: Color(0xFF141414)),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        verdict.actionAdvice!,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF141414),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          // 5. Minimal Footnote
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  "PhishGuard AI • ${msg.toolUsed?.replaceAll('tool_', '').replaceAll('_', ' ') ?? 'Security Copilot'}",
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFFA1A1AA),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardMetrics(String? toolName, Map<String, dynamic> data) {
    final List<Widget> items = [];

    // SMS Inspection details
    if (data.containsKey("sender")) {
      items.add(_buildMetricRow("📱 SENDER", data["sender"]?.toString() ?? "Unknown"));
    }
    if (data.containsKey("embedded_urls") && (data["embedded_urls"] as List).isNotEmpty) {
      final url = (data["embedded_urls"] as List).first.toString();
      items.add(_buildMetricRow("🔗 LINK", url));
    }

    // URL Expand details
    if (data.containsKey("final_url")) {
      final initialUrl = data["initial_url"]?.toString();
      final finalUrl = data["final_url"]?.toString();
      if (initialUrl != null && initialUrl != finalUrl) {
        items.add(_buildMetricRow("🔗 ORIGIN", initialUrl));
      }
      if (finalUrl != null) {
        items.add(_buildMetricRow("🏁 TARGET", finalUrl));
      }
    }

    // Domain Intel details
    if (data.containsKey("domain")) {
      final domain = data["domain"]?.toString() ?? "";
      final age = data["age_days"];
      final ssl = (data["ssl"] as Map?)?["valid"] == true ? "Valid" : "Untrusted";
      items.add(_buildMetricRow("🌐 DOMAIN", "$domain (${age != null ? '$age days • ' : ''}SSL: $ssl)"));
    }

    if (items.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF8F8F6),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE8E8E4)),
        ),
        child: Column(
          children: items,
        ),
      ),
    );
  }

  Widget _buildMetricRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 78,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: Color(0xFF71717A),
                letterSpacing: 0.3,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF141414),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageChip({
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFF141414) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
            color: isActive ? Colors.white : const Color(0xFF71717A),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveSpeakingBanner() {
    final isHindi = _ttsService.currentLanguage == 'hi';
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF141414),
        borderRadius: BorderRadius.circular(14),
        boxShadow: AppColors.cardShadow,
      ),
      child: Row(
        children: [
          ScaleTransition(
            scale: _pulseAnimation,
            child: const Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 16),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              "Playing voice warning (${isHindi ? 'Hindi' : 'English'})...",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                letterSpacing: -0.1,
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              _ttsService.stop();
            },
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.stop_rounded, size: 12, color: Colors.white),
                  SizedBox(width: 3),
                  Text(
                    "Stop",
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE8E8E4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: const [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF141414)),
            ),
            SizedBox(width: 10),
            Text(
              "Copilot analyzing with security tools...",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF666666),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildListeningBanner() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF141414),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          ScaleTransition(
            scale: _pulseAnimation,
            child: Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                color: Color(0xFFEF4444),
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _liveSpeechText.isEmpty ? "Listening... Speak your command" : _liveSpeechText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
          InkWell(
            onTap: _toggleListening,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF2E2E2E),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                "Done",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Unified clean chat input bar:
  /// - Elevated bottom clearance above floating dock
  /// - Single clean pill container (Zero double borders)
  /// - Vertically centered mic, text field, and send button
  Widget _buildInputBar() {
    return Container(
      margin: EdgeInsets.only(
        left: 14,
        right: 14,
        bottom: widget.isEmbedded ? 94 : 12,
        top: 6,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFE2E2DC), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Voice Mic Button
          InkWell(
            onTap: _toggleListening,
            borderRadius: BorderRadius.circular(22),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _isListening ? const Color(0xFFDC2626) : const Color(0xFFF4F4F2),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Icon(
                  _isListening ? Icons.mic_off_rounded : Icons.mic_rounded,
                  size: 20,
                  color: _isListening ? Colors.white : const Color(0xFF141414),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Text Field (Single crisp text area without nested double border)
          Expanded(
            child: TextField(
              controller: _textController,
              textInputAction: TextInputAction.send,
              onSubmitted: _handleSend,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: Color(0xFF141414),
              ),
              decoration: const InputDecoration(
                hintText: "Type command or tap mic...",
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF9E9E9E),
                  fontWeight: FontWeight.w400,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 6),

          // Send Button
          InkWell(
            onTap: () => _handleSend(_textController.text),
            borderRadius: BorderRadius.circular(22),
            child: Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Color(0xFF141414),
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Icon(
                  Icons.arrow_upward_rounded,
                  size: 20,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
