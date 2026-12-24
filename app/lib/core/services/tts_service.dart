import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Singleton service managing Vernacular Text-to-Speech audio output.
/// Powers Copilot vernacular audio warnings in native Hindi and Indian English.
class TtsService {
  static final TtsService _instance = TtsService._internal();
  factory TtsService() => _instance;
  TtsService._internal();

  final FlutterTts _flutterTts = FlutterTts();
  bool _isInitialized = false;

  final ValueNotifier<bool> isSpeakingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String?> currentSpeakingIdNotifier = ValueNotifier<String?>(null);
  final ValueNotifier<String> currentLanguageNotifier = ValueNotifier<String>('hi');
  final ValueNotifier<double> speechRateNotifier = ValueNotifier<double>(0.48); // Natural, clear pace for elderly family members

  bool get isSpeaking => isSpeakingNotifier.value;
  String? get currentSpeakingId => currentSpeakingIdNotifier.value;
  String get currentLanguage => currentLanguageNotifier.value;
  double get speechRate => speechRateNotifier.value;

  Completer<void>? _initCompleter;

  Future<void> init() async {
    if (_isInitialized) return;
    if (_initCompleter != null) {
      return _initCompleter!.future;
    }
    final completer = Completer<void>();
    _initCompleter = completer;

    try {
      await _flutterTts.awaitSynthCompletion(true);
      await _flutterTts.setVolume(1.0);
      await _flutterTts.setPitch(1.0);
      await _flutterTts.setSpeechRate(speechRateNotifier.value);

      _flutterTts.setStartHandler(() {
        isSpeakingNotifier.value = true;
      });

      _flutterTts.setCompletionHandler(() {
        isSpeakingNotifier.value = false;
        currentSpeakingIdNotifier.value = null;
      });

      _flutterTts.setCancelHandler(() {
        isSpeakingNotifier.value = false;
        currentSpeakingIdNotifier.value = null;
      });

      _flutterTts.setErrorHandler((dynamic message) {
        debugPrint("TtsService error: $message");
        isSpeakingNotifier.value = false;
        currentSpeakingIdNotifier.value = null;
      });

      _isInitialized = true;
      completer.complete();
    } catch (e) {
      debugPrint("Error initializing TtsService: $e");
      completer.complete();
    }
  }

  /// Sets the active vernacular voice language ('hi' or 'en')
  Future<void> setLanguage(String langCode) async {
    await init();
    final normalized = langCode.toLowerCase().startsWith('hi') ? 'hi' : 'en';
    currentLanguageNotifier.value = normalized;

    try {
      if (normalized == 'hi') {
        final dynamic isAvailable = await _flutterTts.isLanguageAvailable("hi-IN");
        if (isAvailable == true) {
          await _flutterTts.setLanguage("hi-IN");
        } else {
          await _flutterTts.setLanguage("hi");
        }
      } else {
        // Use Indian English (en-IN) so Indian terms and names sound natural
        final dynamic isEnInAvailable = await _flutterTts.isLanguageAvailable("en-IN");
        if (isEnInAvailable == true) {
          await _flutterTts.setLanguage("en-IN");
        } else {
          await _flutterTts.setLanguage("en-US");
        }
      }
    } catch (e) {
      debugPrint("Error setting TTS language: $e");
    }
  }

  /// Sets the speech pace (0.42 = slow/spasht for elderly, 0.48 = standard conversational)
  Future<void> setSpeechRate(double rate) async {
    await init();
    speechRateNotifier.value = rate;
    try {
      await _flutterTts.setSpeechRate(rate);
    } catch (e) {
      debugPrint("Error setting speech rate: $e");
    }
  }

  /// Speaks vernacular audio warning text.
  /// When speaking Hindi, [devanagariText] ensures the TTS engine uses native Hindi phonetics and authentic accent.
  Future<void> speak(
    String text, {
    String? devanagariText,
    String? language,
    String? messageId,
    double? rate,
  }) async {
    await init();

    final targetLang = language ?? currentLanguageNotifier.value;
    await setLanguage(targetLang);

    // If Hindi, ALWAYS prefer Devanagari script so Android's Hindi voice model
    // pronounces every syllable with genuine native Indian cadence.
    String textToSpeak = text.trim();
    if (targetLang == 'hi') {
      if (devanagariText != null && devanagariText.trim().isNotEmpty) {
        textToSpeak = devanagariText.trim();
      } else {
        textToSpeak = _transliterateHinglishToDevanagari(textToSpeak);
      }
    }

    if (textToSpeak.isEmpty) return;

    // Stop ongoing speech before starting new sentence
    if (isSpeaking) {
      await stop();
      // If tapping the same message that was speaking, act as toggle Stop
      if (currentSpeakingId == messageId) {
        return;
      }
    }

    if (rate != null) {
      await setSpeechRate(rate);
    }

    currentSpeakingIdNotifier.value = messageId;
    isSpeakingNotifier.value = true;

    try {
      final res = await _flutterTts.speak(textToSpeak);
      if (res != 1) {
        debugPrint("Tts speak returned: $res");
      }
    } catch (e) {
      debugPrint("TtsService speak exception: $e");
      isSpeakingNotifier.value = false;
      currentSpeakingIdNotifier.value = null;
    }
  }

  /// Transliterates common Romanized Hinglish sentences to Devanagari
  /// so that Android Hindi TTS synthesizers pronounce them with a true Hindi accent.
  String _transliterateHinglishToDevanagari(String text) {
    // If text already has Devanagari characters, return directly
    final hasDevanagari = text.runes.any((r) => r >= 0x0900 && r <= 0x097F);
    if (hasDevanagari) return text;

    String res = text;
    final Map<String, String> phraseMap = {
      "Savdhaan!": "सावधान!",
      "savdhaan!": "सावधान!",
      "Savdhaan": "सावधान",
      "savdhaan": "सावधान",
      "Khatra!": "खतरा!",
      "khatra!": "खतरा!",
      "Surakshit!": "सुरक्षित!",
      "surakshit!": "सुरक्षित!",
      "Namaste!": "नमस्ते!",
      "namaste!": "नमस्ते!",
      "Yeh message nakli": "यह मैसेज नकली",
      "yeh message nakli": "यह मैसेज नकली",
      "Isme diya gaya link": "इसमें दिया गया लिंक",
      "isme diya gaya link": "इसमें दिया गया लिंक",
      "par le jata hai": "पर ले जाता है",
      "Bank kabhi bhi": "बैंक कभी भी",
      "bank kabhi bhi": "बैंक कभी भी",
      "SMS par PAN update karne ke liye nahi kehta": "SMS पर पैन अपडेट करने के लिए नहीं कहता",
      "Bijli katne ka yeh sandesh": "बिजली कटने का यह संदेश",
      "poori tarah se farzi hai": "पूरी तरह से फ़र्ज़ी है",
      "Digital Arrest ek poora nakli scam hai": "डिजिटल अरेस्ट एक पूरा नकली स्कैम है",
      "apna PIN ya OTP kisi ko na dein": "अपना पिन या ओटीपी किसी को न दें",
      "Is link ya sandesh par vishwaas na karein": "इस लिंक या संदेश पर विश्वास न करें",
      "sandigdh phishing activity payi hai": "संदिग्ध फ़िशिंग गतिविधि पाई है",
      "Apni banking jaankari kisi anjaan source ke saath share na karein": "अपनी बैंकिंग जानकारी किसी अनजान सोर्स के साथ शेयर न करें",
      "Jaanch poori hui": "जाँच पूरी हुई",
      "surakshit aur aadhikarik lagta hai": "सुरक्षित और आधिकारिक लगता है",
    };

    for (final entry in phraseMap.entries) {
      res = res.replaceAll(entry.key, entry.value);
    }
    return res;
  }

  /// Halts any active speech playback
  Future<void> stop() async {
    try {
      await _flutterTts.stop();
    } catch (e) {
      debugPrint("TtsService stop error: $e");
    } finally {
      isSpeakingNotifier.value = false;
      currentSpeakingIdNotifier.value = null;
    }
  }

  void dispose() {
    stop();
  }
}
