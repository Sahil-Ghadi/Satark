import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../constants/api_constants.dart';
import '../models/scan_result.dart';

class ApiClient {
  late final Dio _dio;

  ApiClient({String? customBaseUrl}) {
    _dio = Dio(
      BaseOptions(
        baseUrl: customBaseUrl ?? ApiConstants.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onError: (DioException err, handler) async {
          // If Wi-Fi IP fails or times out, try 127.0.0.1 (ADB reverse over USB cable)
          if ((err.type == DioExceptionType.connectionTimeout ||
                  err.type == DioExceptionType.connectionError ||
                  err.type == DioExceptionType.receiveTimeout) &&
              !_dio.options.baseUrl.contains("127.0.0.1")) {
            final fallbackUrl = ApiConstants.defaultLocalUrl;
            _dio.options.baseUrl = fallbackUrl;
            ApiConstants.baseUrl = fallbackUrl;
            
            final reqOpts = err.requestOptions;
            reqOpts.baseUrl = fallbackUrl;
            try {
              final response = await _dio.fetch(reqOpts);
              return handler.resolve(response);
            } catch (retryErr) {
              // If retry also fails, continue with original error
            }
          }
          return handler.next(err);
        },
      ),
    );

    if (kDebugMode) {
      _dio.interceptors.add(
        LogInterceptor(
          requestBody: true,
          responseBody: true,
          error: true,
        ),
      );
    }
  }

  void updateBaseUrl(String newUrl) {
    _dio.options.baseUrl = newUrl;
    ApiConstants.baseUrl = newUrl;
  }

  Future<ScanResult> analyzeLink(String url, {String lang = "en"}) async {
    try {
      final response = await _dio.post(
        ApiConstants.linkEndpoint,
        data: {
          'url': url,
          'source': 'direct',
          'lang': lang,
        },
      );
      return ScanResult.fromJson(response.data as Map<String, dynamic>, target: url);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  Future<ScanResult> analyzeText(String text, {String? sender, String lang = "en"}) async {
    try {
      final response = await _dio.post(
        ApiConstants.textEndpoint,
        data: {
          'text': text,
          'sender': ?sender,
          'lang': lang,
        },
      );
      return ScanResult.fromJson(response.data as Map<String, dynamic>, target: text);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  Future<Map<String, dynamic>> analyzeVoice({String? transcript, String? filePath, String? fileName}) async {
    try {
      final map = <String, dynamic>{};
      if (transcript != null) map['transcript'] = transcript;
      if (filePath != null) {
        map['file'] = await MultipartFile.fromFile(filePath, filename: fileName ?? 'recording.m4a');
      }

      final response = await _dio.post(
        "/v1/analyze/voice",
        data: FormData.fromMap(map),
      );
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  Future<Map<String, dynamic>> checkGuard(String payee, double amount, List<String> recentScanIds) async {
    try {
      final response = await _dio.post(
        ApiConstants.guardCheckEndpoint,
        data: {
          'payee': payee,
          'amount': amount,
          'recent_scan_ids': recentScanIds,
        },
      );
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  Future<bool> reportThreat(String scanId, String kind, {String? comment}) async {
    try {
      final response = await _dio.post(
        ApiConstants.reportEndpoint,
        data: {
          'scan_id': scanId,
          'kind': kind,
          'comment': ?comment,
        },
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> getMetrics() async {
    try {
      final response = await _dio.get(ApiConstants.metricsEndpoint);
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  Future<Map<String, dynamic>> chatCopilot({
    required String query,
    String? lastSmsBody,
    String? lastSmsSender,
    List<Map<String, dynamic>>? recentSmsList,
    String? lang,
  }) async {
    try {
      final payload = <String, dynamic>{
        'query': query,
      };
      if (lastSmsBody != null && lastSmsBody.isNotEmpty) {
        payload['last_sms_body'] = lastSmsBody;
      }
      if (lastSmsSender != null && lastSmsSender.isNotEmpty) {
        payload['last_sms_sender'] = lastSmsSender;
      }
      // Privacy minimization: do not transmit bulk inbox history (recentSmsList) to Copilot.
      if (lang != null && lang.isNotEmpty) {
        payload['lang'] = lang;
      }
      final response = await _dio.post(
        ApiConstants.copilotEndpoint,
        data: payload,
      );
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  String _handleDioError(DioException error) {
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      return "Network connection timed out. Please check if PhishGuard backend server is running.";
    }
    if (error.type == DioExceptionType.connectionError) {
      return "Cannot connect to server at ${_dio.options.baseUrl}. Ensure backend is running.";
    }
    if (error.response != null) {
      final data = error.response?.data;
      if (data is Map && data.containsKey('detail')) {
        return data['detail'].toString();
      }
      return "Server returned error: ${error.response?.statusCode}";
    }
    return "Unexpected error occurred: ${error.message}";
  }
}
