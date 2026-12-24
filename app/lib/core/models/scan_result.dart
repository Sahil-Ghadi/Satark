enum Verdict {
  safe,
  suspicious,
  dangerous;

  static Verdict fromString(String value) {
    switch (value.toLowerCase()) {
      case 'safe':
        return Verdict.safe;
      case 'suspicious':
        return Verdict.suspicious;
      case 'dangerous':
      default:
        return Verdict.dangerous;
    }
  }

  String get displayName {
    switch (this) {
      case Verdict.safe:
        return "SAFE";
      case Verdict.suspicious:
        return "SUSPICIOUS";
      case Verdict.dangerous:
        return "DANGEROUS";
    }
  }
}

class SignalModel {
  final String name;
  final double weight;
  final String detail;

  const SignalModel({
    required this.name,
    required this.weight,
    required this.detail,
  });

  factory SignalModel.fromJson(Map<String, dynamic> json) {
    return SignalModel(
      name: json['name'] as String? ?? '',
      weight: (json['weight'] as num?)?.toDouble() ?? 0.0,
      detail: json['detail'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'weight': weight,
        'detail': detail,
      };
}

class HighlightModel {
  final int start;
  final int end;
  final String reason;

  const HighlightModel({
    required this.start,
    required this.end,
    required this.reason,
  });

  factory HighlightModel.fromJson(Map<String, dynamic> json) {
    return HighlightModel(
      start: json['start'] as int? ?? 0,
      end: json['end'] as int? ?? 0,
      reason: json['reason'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'start': start,
        'end': end,
        'reason': reason,
      };
}

class ScanResult {
  final String scanId;
  final Verdict verdict;
  final double riskScore;
  final double confidence;
  final String category;
  final List<SignalModel> signals;
  final List<HighlightModel> highlights;
  final String explanation;
  final List<String> advice;
  final List<String> redirectChain;
  final String? brandImpersonated;
  final bool deepScanAvailable;
  final String target;
  final DateTime timestamp;

  const ScanResult({
    required this.scanId,
    required this.verdict,
    required this.riskScore,
    required this.confidence,
    required this.category,
    required this.signals,
    required this.highlights,
    required this.explanation,
    required this.advice,
    required this.redirectChain,
    this.brandImpersonated,
    required this.deepScanAvailable,
    required this.target,
    required this.timestamp,
  });

  factory ScanResult.fromJson(Map<String, dynamic> json, {String target = ''}) {
    return ScanResult(
      scanId: json['scan_id'] as String? ?? 'unknown',
      verdict: Verdict.fromString(json['verdict'] as String? ?? 'dangerous'),
      riskScore: (json['risk_score'] as num?)?.toDouble() ?? 0.0,
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      category: json['category'] as String? ?? 'other',
      signals: (json['signals'] as List<dynamic>?)
              ?.map((e) => SignalModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      highlights: (json['highlights'] as List<dynamic>?)
              ?.map((e) => HighlightModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      explanation: json['explanation'] as String? ?? '',
      advice: (json['advice'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      redirectChain: (json['redirect_chain'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      brandImpersonated: json['brand_impersonated'] as String?,
      deepScanAvailable: json['deep_scan_available'] as bool? ?? false,
      target: target,
      timestamp: DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'scan_id': scanId,
        'verdict': verdict.name,
        'risk_score': riskScore,
        'confidence': confidence,
        'category': category,
        'signals': signals.map((e) => e.toJson()).toList(),
        'highlights': highlights.map((e) => e.toJson()).toList(),
        'explanation': explanation,
        'advice': advice,
        'redirect_chain': redirectChain,
        'brand_impersonated': brandImpersonated,
        'deep_scan_available': deepScanAvailable,
        'target': target,
        'timestamp': timestamp.toIso8601String(),
      };
}
