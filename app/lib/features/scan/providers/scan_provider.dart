import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/scan_result.dart';
import '../../../core/network/api_client.dart';

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient();
});

class ScanState {
  final bool isLoading;
  final String? errorMessage;
  final ScanResult? currentResult;
  final List<ScanResult> history;

  const ScanState({
    this.isLoading = false,
    this.errorMessage,
    this.currentResult,
    this.history = const [],
  });

  ScanState copyWith({
    bool? isLoading,
    String? errorMessage,
    ScanResult? currentResult,
    List<ScanResult>? history,
    bool clearError = false,
  }) {
    return ScanState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      currentResult: currentResult ?? this.currentResult,
      history: history ?? this.history,
    );
  }
}

class ScanNotifier extends Notifier<ScanState> {
  @override
  ScanState build() => const ScanState();

  ApiClient get _client => ref.read(apiClientProvider);

  Future<ScanResult?> scan(String input, {String lang = "en"}) async {
    final cleanInput = input.trim();
    if (cleanInput.isEmpty) {
      state = state.copyWith(errorMessage: "Please enter a valid link or message.");
      return null;
    }

    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final bool isUrl = cleanInput.startsWith("http://") ||
          cleanInput.startsWith("https://") ||
          (cleanInput.contains(".") && !cleanInput.contains(" ") && cleanInput.length < 200);

      final ScanResult result;
      if (isUrl) {
        result = await _client.analyzeLink(cleanInput, lang: lang);
      } else {
        result = await _client.analyzeText(cleanInput, lang: lang);
      }

      final updatedHistory = [result, ...state.history];
      state = state.copyWith(
        isLoading: false,
        currentResult: result,
        history: updatedHistory,
      );
      return result;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
      return null;
    }
  }

  Future<bool> reportThreat(String scanId, String kind) async {
    return await _client.reportThreat(scanId, kind);
  }

  void clearCurrent() {
    state = state.copyWith(currentResult: null, clearError: true);
  }
}

final scanProvider = NotifierProvider<ScanNotifier, ScanState>(ScanNotifier.new);
