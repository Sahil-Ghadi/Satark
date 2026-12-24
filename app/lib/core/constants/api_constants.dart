class ApiConstants {
  static const String defaultEmulatorUrl = "http://10.0.2.2:8000";
  static const String defaultLocalUrl = "http://127.0.0.1:8000";

  // Set at build time with: flutter build apk --dart-define=PHISHGUARD_API_URL=https://your-app.onrender.com
  static String baseUrl = const String.fromEnvironment(
    'PHISHGUARD_API_URL',
    defaultValue: defaultLocalUrl,
  );

  static const String checkEndpoint = "/v1/check";
  static const String linkEndpoint = "/v1/analyze/link";
  static const String textEndpoint = "/v1/analyze/text";
  static const String qrEndpoint = "/v1/analyze/qr";
  static const String deepScanEndpoint = "/v1/deepscan";
  static const String blocklistCheckEndpoint = "/v1/blocklist/check";
  static const String guardCheckEndpoint = "/v1/guard/check";
  static const String reportEndpoint = "/v1/report";
  static const String metricsEndpoint = "/v1/metrics";
  static const String healthEndpoint = "/health";
  static const String copilotEndpoint = "/v1/copilot/chat";
}
