import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'models.dart';
import 'strings.dart';

abstract class Vault {
  Future<String?> read();
  Future<void> write(String value);
}

class DeviceVault implements Vault {
  final FlutterSecureStorage storage = const FlutterSecureStorage();
  @override
  Future<String?> read() => storage.read(key: 'satark_private_v1');
  @override
  Future<void> write(String value) =>
      storage.write(key: 'satark_private_v1', value: value);
}

class MemoryVault implements Vault {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async {
    this.value = value;
  }
}

class ApiFailure implements Exception {
  final int? status;
  const ApiFailure(this.status);
}

class SatarkApi {
  VoidCallback? onUnavailable;
  final Dio dio;
  final String Function() baseUrl;
  static const String _serviceKey = String.fromEnvironment(
    'SATARK_SERVICE_KEY',
    defaultValue: '',
  );
  SatarkApi(this.baseUrl, {Dio? client})
    : dio =
          client ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 25),
              sendTimeout: const Duration(seconds: 25),
              receiveTimeout: const Duration(seconds: 65),
              headers: {
                'Accept': 'application/json',
                if (_serviceKey.isNotEmpty) 'X-Service-Key': _serviceKey,
              },
            ),
          );
  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    dynamic data,
    Map<String, dynamic>? headers,
  }) async {
    try {
      final response = await dio.request<dynamic>(
        '${baseUrl()}$path',
        data: data,
        options: Options(method: method, headers: headers),
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      if (e.response == null) onUnavailable?.call();
      throw ApiFailure(e.response?.statusCode);
    }
  }

  Stream<Map<String, dynamic>> deepScan(
    Assessment assessment,
    String url,
    CancelToken cancel,
  ) async* {
    final response = await dio.post<ResponseBody>(
      '${baseUrl()}/v1/deepscan',
      data: {'scan_id': assessment.id, 'url': url},
      cancelToken: cancel,
      options: Options(responseType: ResponseType.stream),
    );
    final body = response.data;
    if (body == null) throw const ApiFailure(null);
    await for (final line
        in body.stream
            .cast<List<int>>()
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      if (line.startsWith('data:')) {
        yield Map<String, dynamic>.from(
          jsonDecode(line.substring(5).trim()) as Map,
        );
      }
    }
  }
}

class SatarkController extends ChangeNotifier {
  final Vault vault;
  late final SatarkApi api;
  String language = 'hi';
  String server = const String.fromEnvironment(
    'SATARK_API_URL',
    defaultValue: 'https://satark-bharat.onrender.com',
  );
  bool largeText = false;
  int retentionDays = 30;
  bool storageError = false;
  bool? connected;
  Map<String, dynamic> capabilities = {};
  List<Assessment> history = [];
  Set<String> blockedDomains = {};
  Map<String, String> reports = {};
  List<Map<String, dynamic>> familyRequests = [];
  Future<void> _writes = Future.value();
  SatarkController({Vault? vault, SatarkApi? api})
    : vault = vault ?? DeviceVault() {
    this.api = api ?? SatarkApi(() => server);
    this.api.onUnavailable = () {
      connected = false;
      capabilities = {};
      notifyListeners();
    };
  }
  String t(String key) => tr(key, language);

  Future<void> load() async {
    try {
      final raw = await vault.read();
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        language = {'hi', 'mr', 'en'}.contains(data['language'])
            ? data['language'] as String
            : 'hi';
        final savedServer = data['server'] as String?;
        if (savedServer != null && validServer(savedServer)) {
          server = savedServer;
        }
        largeText = data['large_text'] == true;
        retentionDays = {7, 30, 90}.contains(data['retention'])
            ? data['retention'] as int
            : 30;
        history = (data['history'] as List? ?? [])
            .whereType<Map>()
            .map((m) => Assessment.fromJson(Map<String, dynamic>.from(m)))
            .toList();
        blockedDomains = (data['blocked'] as List? ?? [])
            .map((e) => e.toString())
            .toSet();
        reports = Map<String, String>.from(data['reports'] as Map? ?? {});
        familyRequests = (data['family'] as List? ?? [])
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
      }
      prune();
    } catch (_) {
      storageError = true;
    }
    notifyListeners();
  }

  static bool validServer(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return false;
    }
    return uri.scheme == 'https' ||
        (uri.scheme == 'http' &&
            {'localhost', '127.0.0.1', '10.0.2.2', '::1'}.contains(uri.host));
  }

  void prune() {
    final cutoff = DateTime.now().subtract(Duration(days: retentionDays));
    history = history
        .where((a) => a.created.isAfter(cutoff))
        .take(100)
        .toList();
    final ids = history.map((a) => a.id).toSet();
    reports.removeWhere((id, state) => !ids.contains(id));
  }

  Future<void> persist() {
    prune();
    final snapshot = jsonEncode({
      'language': language,
      'server': server,
      'large_text': largeText,
      'retention': retentionDays,
      'history': history.map((a) => a.toJson()).toList(),
      'blocked': blockedDomains.toList(),
      'reports': reports,
      'family': familyRequests,
    });
    _writes = _writes
        .then((_) => vault.write(snapshot))
        .then((_) {
          if (storageError) {
            storageError = false;
            notifyListeners();
          }
        })
        .catchError((Object _) {
          storageError = true;
          notifyListeners();
        });
    notifyListeners();
    return _writes;
  }

  Future<void> setServer(String value) async {
    if (!validServer(value.trim())) {
      throw const FormatException('server_invalid');
    }
    server = value.trim().replaceFirst(RegExp(r'/$'), '');
    capabilities = {};
    connected = null;
    await persist();
    await refreshConnection();
  }

  Future<void> refreshConnection() async {
    try {
      capabilities = await api.request('/v1/capabilities');
      connected = true;
    } catch (_) {
      connected = false;
      capabilities = {};
    }
    notifyListeners();
  }

  Future<Assessment> checkText(
    String input, {
    String source = 'message',
  }) async {
    final text = input.trim();
    if (text.isEmpty || text.length > 4000) {
      throw const FormatException('invalid_input');
    }
    final scheme = Uri.tryParse(text)?.scheme.toLowerCase();
    if (RegExp(
          r'^(javascript|file|data|intent|content|blob):',
          caseSensitive: false,
        ).hasMatch(text) ||
        (!RegExp(r'\s').hasMatch(text) &&
            text.contains('://') &&
            !{'http', 'https'}.contains(scheme))) {
      throw const FormatException('invalid_input');
    }
    final urls = websiteLinks(text);
    if (RegExp(r'^https?://', caseSensitive: false).hasMatch(text) &&
        !text.contains(' ') &&
        websiteUri(text) == null) {
      throw const FormatException('invalid_input');
    }
    final normalized = websiteUri(text)?.toString() ?? text;
    final data = await api.request(
      '/v1/check',
      method: 'POST',
      data: {'text': normalized, 'lang': language},
    );
    connected = true;
    final result = Assessment(data, urls: urls, source: source);
    await addResult(result);
    return result;
  }

  Future<Assessment> addVoiceResult(Map<String, dynamic> response) async {
    final data = Map<String, dynamic>.from(response['message_check'] as Map);
    final result = Assessment(data, source: 'voice');
    await addResult(result);
    return result;
  }

  Future<void> addResult(Assessment result) async {
    result.data['_backend'] = server;
    history.removeWhere((a) => a.id == result.id);
    history.insert(0, result);
    await persist();
  }

  Future<void> remove(String id) async {
    history.removeWhere((a) => a.id == id);
    reports.remove(id);
    await persist();
  }

  Future<void> clearHistory() async {
    history.clear();
    reports.clear();
    await persist();
  }

  Future<void> block(String domain) async {
    blockedDomains.add(domain.toLowerCase());
    await persist();
  }

  Future<void> unblock(String domain) async {
    blockedDomains.remove(domain.toLowerCase());
    await persist();
  }

  bool isBlocked(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? url.toLowerCase();
    return blockedDomains.any((d) => host == d || host.endsWith('.$d'));
  }

  Future<void> report(Assessment assessment) async {
    if (assessment.data['_backend'] != null &&
        assessment.data['_backend'] != server) {
      throw const FormatException('different_server');
    }
    if (reports[assessment.id] == 'submitted') return;
    reports[assessment.id] = 'queued';
    await persist();
    try {
      final response = await api.request(
        '/v1/report',
        method: 'POST',
        data: {'scan_id': assessment.id, 'kind': 'phishing'},
      );
      if (response['status'] != 'submitted' || response['report_id'] == null) {
        throw const ApiFailure(502);
      }
      reports[assessment.id] = 'submitted';
    } on ApiFailure catch (e) {
      reports[assessment.id] = e.status == 404 ? 'expired' : 'queued';
    }
    await persist();
    if (storageError && reports[assessment.id] == 'queued') {
      reports[assessment.id] = 'not_saved';
      notifyListeners();
    }
  }

  Future<void> retryReports() async {
    for (final a in history.where((a) => reports[a.id] == 'queued').toList()) {
      await report(a);
    }
  }

  Future<Map<String, dynamic>> createFamilyRequest(Assessment a) async {
    final payload = <String, dynamic>{
      'verdict_code': a.data['verdict_code'],
      'defanged_domains': a.data['defanged_domains'] ?? [],
    };
    for (final code in ['hi', 'mr', 'en']) {
      for (final key in ['verdict', 'requested_action', 'one_next_step']) {
        payload['${key}_$code'] = a.localized(key, code);
      }
    }
    final result = await api.request(
      '/v1/guardian/share',
      method: 'POST',
      data: payload,
    );
    result['server'] = server;
    result['summary'] = a.localized('family_summary', language);
    familyRequests.insert(0, result);
    familyRequests = familyRequests.take(50).toList();
    await persist();
    return result;
  }

  Future<void> refreshFamily(Map<String, dynamic> request) async {
    final data = await api.request(
      '/v1/guardian/share/${Uri.encodeComponent(request['share_id'] as String)}/status',
    );
    request.addAll(data);
    await persist();
  }

  Future<void> revokeFamily(Map<String, dynamic> request) async {
    await api.request(
      '/v1/guardian/share/${Uri.encodeComponent(request['share_id'] as String)}',
      method: 'DELETE',
      headers: {'X-Satark-Revoke-Token': request['revoke_token']},
    );
    request['status'] = 'revoked';
    await persist();
  }
}

class DeviceBridge {
  // Retained for upgrade compatibility with the existing Android application ID.
  static const channel = MethodChannel('com.phishguard.phishguard/sms');
  static Future<T?> invoke<T>(String method, [dynamic args]) async {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    return channel.invokeMethod<T>(method, args);
  }
}
