/// Model representing a permission item analyzed by AI or local rules.
class AnalyzedPermission {
  final String permission; // e.g. 'android.permission.CAMERA'
  final String status; // 'required', 'recommended', 'conditional', 'needs_review', 'not_required'
  final double confidence; // 0.0 to 1.0
  final String reason;
  final List<String> evidenceFiles;
  final bool runtimeRequest;
  final int minAndroidApi;
  final bool isApproved;
  final int? sourceLine;
  final String? apiEvidence;

  const AnalyzedPermission({
    required this.permission,
    required this.status,
    required this.confidence,
    required this.reason,
    this.evidenceFiles = const [],
    this.runtimeRequest = true,
    this.minAndroidApi = 21,
    this.isApproved = false,
    this.sourceLine,
    this.apiEvidence,
  });

  AnalyzedPermission copyWith({
    String? permission,
    String? status,
    double? confidence,
    String? reason,
    List<String>? evidenceFiles,
    bool? runtimeRequest,
    int? minAndroidApi,
    bool? isApproved,
    int? sourceLine,
    String? apiEvidence,
  }) {
    return AnalyzedPermission(
      permission: permission ?? this.permission,
      status: status ?? this.status,
      confidence: confidence ?? this.confidence,
      reason: reason ?? this.reason,
      evidenceFiles: evidenceFiles ?? this.evidenceFiles,
      runtimeRequest: runtimeRequest ?? this.runtimeRequest,
      minAndroidApi: minAndroidApi ?? this.minAndroidApi,
      isApproved: isApproved ?? this.isApproved,
      sourceLine: sourceLine ?? this.sourceLine,
      apiEvidence: apiEvidence ?? this.apiEvidence,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'permission': permission,
      'status': status,
      'confidence': confidence,
      'reason': reason,
      'evidence_files': evidenceFiles,
      'runtime_request': runtimeRequest,
      'min_android_api': minAndroidApi,
      'is_approved': isApproved,
      'source_line': sourceLine,
      'api_evidence': apiEvidence,
    };
  }

  factory AnalyzedPermission.fromMap(Map<String, dynamic> map) {
    return AnalyzedPermission(
      permission: (map['permission'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'recommended',
      confidence: ((map['confidence'] as num?) ?? 1.0).toDouble(),
      reason: (map['reason'] as String?) ?? '',
      evidenceFiles: (map['evidence_files'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      runtimeRequest: (map['runtime_request'] as bool?) ?? true,
      minAndroidApi: (map['min_android_api'] as int?) ?? 21,
      isApproved: (map['is_approved'] as bool?) ?? false,
      sourceLine: map['source_line'] as int?,
      apiEvidence: map['api_evidence'] as String?,
    );
  }
}

/// Represents an application feature detected by AI analysis.
class DetectedFeature {
  final String feature;
  final String description;
  final List<FeatureEvidence> evidence;

  const DetectedFeature({
    required this.feature,
    required this.description,
    this.evidence = const [],
  });

  factory DetectedFeature.fromMap(Map<String, dynamic> map) {
    return DetectedFeature(
      feature: (map['feature'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      evidence: (map['evidence'] as List<dynamic>?)
              ?.map((e) => FeatureEvidence.fromMap(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

class FeatureEvidence {
  final String file;
  final int line;
  final String api;

  const FeatureEvidence({
    required this.file,
    required this.line,
    required this.api,
  });

  factory FeatureEvidence.fromMap(Map<String, dynamic> map) {
    return FeatureEvidence(
      file: (map['file'] as String?) ?? '',
      line: (map['line'] as int?) ?? 1,
      api: (map['api'] as String?) ?? '',
    );
  }
}

