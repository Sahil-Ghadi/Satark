import 'dart:convert';

String redactLocal(String value) {
  var text = value;
  for (final rule in <(String, String)>[
    (r'\b\d{4}[ -]?\d{4}[ -]?\d{4}\b', '[ID removed]'),
    (r'\b\d{13,19}\b', '[account removed]'),
    (r'\b[A-Z]{5}\d{4}[A-Z]\b', '[PAN removed]'),
    (r'\b\d{4,8}\b', '[number removed]'),
    (r'\b(?:\+?91[ -]?)?[6-9]\d{9}\b', '[phone removed]'),
    (r'[\w.+-]+@[\w.-]+', '[address removed]'),
  ]) {
    text = text.replaceAll(RegExp(rule.$1, caseSensitive: false), rule.$2);
  }
  return text.replaceAllMapped(
    RegExp(r'https?://[^\s<>]+', caseSensitive: false),
    (m) {
      return (Uri.tryParse(m[0]!)?.host ?? 'link').replaceAll('.', '[.]');
    },
  );
}

Uri? websiteUri(String text) {
  var value = text.trim();
  if (RegExp(r'\s').hasMatch(value) || value.length > 2048) return null;
  if (!value.contains('://')) {
    if (!value.contains('.') || value.contains(':')) return null;
    value = 'https://$value';
  }
  final uri = Uri.tryParse(value);
  if (uri == null ||
      !{'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
      uri.host.isEmpty) {
    return null;
  }
  try {
    uri.port;
  } on FormatException {
    return null;
  }
  return uri;
}

List<String> websiteLinks(String text) {
  final direct = websiteUri(text);
  if (direct != null) return [direct.toString()];
  return RegExp(r'''https?://[^\s<>"']+''', caseSensitive: false)
      .allMatches(text)
      .map((m) => m[0]!.replaceFirst(RegExp(r'[.,;)]+$'), ''))
      .where((s) => websiteUri(s) != null)
      .take(5)
      .toList();
}

class Assessment {
  final Map<String, dynamic> data;
  final DateTime created;
  // Full URLs exist only for the current review, never in persistent history.
  final List<String> urls;
  final String source;
  Assessment(
    this.data, {
    DateTime? created,
    this.urls = const [],
    this.source = 'message',
  }) : created = created ?? DateTime.now();
  String get id => data['scan_id'] as String? ?? '';
  String get verdict => data['verdict'] as String? ?? 'could_not_verify';
  bool get risky => verdict == 'dangerous' || verdict == 'suspicious';
  String localized(String key, String lang) =>
      (data['${key}_$lang'] ?? data['${key}_en'] ?? '').toString();
  String spoken(String lang) =>
      (data[{
                'hi': 'spoken_hindi',
                'mr': 'spoken_marathi',
                'en': 'spoken_english',
              }[lang]] ??
              localized('one_next_step', lang))
          .toString();
  List<Map<String, dynamic>> items(String key) => (data[key] as List? ?? [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
  List<String> get domains => (data['defanged_domains'] as List? ?? [])
      .map((e) => e.toString().replaceAll('[.]', '.'))
      .toSet()
      .toList();
  String get preview =>
      (data['redacted_text'] ?? localized('observed_reason', 'en')).toString();
  Map<String, dynamic> toJson() => {
    'data': data,
    'created': created.toIso8601String(),
    'source': source,
  };
  factory Assessment.fromJson(Map<String, dynamic> json) => Assessment(
    Map<String, dynamic>.from(json['data'] as Map),
    created: DateTime.parse(json['created'] as String),
    source: json['source'] as String? ?? 'message',
  );
  String export(String lang) =>
      '${localized('verdict', lang)}\n${localized('observed_reason', lang)}\n${localized('one_next_step', lang)}\n${localized('family_summary', lang)}';
}

class PaymentDetails {
  final String vpa, name, note, currency;
  final double? amount;
  final bool receiveLure;
  final bool highValue;
  const PaymentDetails({
    required this.vpa,
    required this.name,
    required this.note,
    required this.currency,
    this.amount,
    required this.receiveLure,
    required this.highValue,
  });

  factory PaymentDetails.parse(String raw) {
    try {
      return PaymentDetails._parse(raw);
    } on FormatException catch (e) {
      if (e.message.startsWith('payment_')) rethrow;
      throw const FormatException('payment_invalid');
    } on ArgumentError {
      throw const FormatException('payment_invalid');
    }
  }

  static PaymentDetails _parse(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null ||
        uri.scheme.toLowerCase() != 'upi' ||
        uri.host.toLowerCase() != 'pay' ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.hasPort ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const FormatException('payment_invalid');
    }
    final all = uri.queryParametersAll;
    if ([
      'pa',
      'pn',
      'am',
      'cu',
      'tn',
    ].any((key) => (all[key]?.length ?? 0) > 1)) {
      throw const FormatException('payment_invalid');
    }
    final p = uri.queryParameters; // Already percent-decoded exactly once.
    final vpa = (p['pa'] ?? '').trim();
    if (!RegExp(
      r'^[A-Za-z0-9][A-Za-z0-9._-]{1,255}@[A-Za-z][A-Za-z0-9.-]{1,63}$',
    ).hasMatch(vpa)) {
      throw const FormatException('payment_invalid');
    }
    final currency = (p['cu'] ?? 'INR').toUpperCase();
    if (currency != 'INR') throw const FormatException('payment_currency');
    final amount = p.containsKey('am') ? double.tryParse(p['am']!) : null;
    if (p.containsKey('am') &&
        (amount == null ||
            !amount.isFinite ||
            amount <= 0 ||
            amount > 10000000 ||
            !RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(p['am']!))) {
      throw const FormatException('payment_amount');
    }
    final name = p['pn'] ?? vpa;
    final note = p['tn'] ?? '';
    final lure = RegExp(
      r'receive|refund|cashback|reward|prize|claim|कैशबैक|इनाम|बक्षीस|परतावा|पैसे मिळवा',
      caseSensitive: false,
    ).hasMatch('$name $note');
    return PaymentDetails(
      vpa: vpa,
      name: name,
      note: note,
      currency: currency,
      amount: amount,
      receiveLure: lure,
      highValue: amount != null && amount >= 10000,
    );
  }
}

String prettyJson(Object value) =>
    const JsonEncoder.withIndent('  ').convert(value);
