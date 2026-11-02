import 'permission_models.dart';

/// Complete permission analysis report returned by the NVIDIA Nemotron AI engine
/// or the deterministic local fallback engine.
class PermissionAnalysisReport {
  final String schemaVersion;
  final String analysisStatus;
  final bool isFromAi;
  final List<DetectedFeature> detectedFeatures;
  final List<AnalyzedPermission> permissions;
  final List<String> pluginFindings;
  final List<String> warnings;
  final String projectHash;

  const PermissionAnalysisReport({
    this.schemaVersion = '1.0',
    this.analysisStatus = 'completed',
    required this.isFromAi,
    required this.detectedFeatures,
    required this.permissions,
    this.pluginFindings = const [],
    this.warnings = const [],
    required this.projectHash,
  });

  PermissionAnalysisReport copyWith({
    String? schemaVersion,
    String? analysisStatus,
    bool? isFromAi,
    List<DetectedFeature>? detectedFeatures,
    List<AnalyzedPermission>? permissions,
    List<String>? pluginFindings,
    List<String>? warnings,
    String? projectHash,
  }) {
    return PermissionAnalysisReport(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      analysisStatus: analysisStatus ?? this.analysisStatus,
      isFromAi: isFromAi ?? this.isFromAi,
      detectedFeatures: detectedFeatures ?? this.detectedFeatures,
      permissions: permissions ?? this.permissions,
      pluginFindings: pluginFindings ?? this.pluginFindings,
      warnings: warnings ?? this.warnings,
      projectHash: projectHash ?? this.projectHash,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'schema_version': schemaVersion,
      'analysis_status': analysisStatus,
      'is_from_ai': isFromAi,
      'detected_features': detectedFeatures.map((f) => {
        'feature': f.feature,
        'description': f.description,
        'evidence': f.evidence.map((e) => {
          'file': e.file,
          'line': e.line,
          'api': e.api,
        }).toList(),
      }).toList(),
      'permissions': permissions.map((p) => p.toMap()).toList(),
      'plugin_findings': pluginFindings,
      'warnings': warnings,
      'project_hash': projectHash,
    };
  }

  factory PermissionAnalysisReport.fromJson(Map<String, dynamic> json, {required bool isFromAi, required String projectHash}) {
    return PermissionAnalysisReport(
      schemaVersion: (json['schema_version'] as String?) ?? '1.0',
      analysisStatus: (json['analysis_status'] as String?) ?? 'completed',
      isFromAi: isFromAi,
      detectedFeatures: (json['detected_features'] as List<dynamic>?)
              ?.map((e) => DetectedFeature.fromMap(e as Map<String, dynamic>))
              .toList() ??
          [],
      permissions: (json['permissions'] as List<dynamic>?)
              ?.map((e) => AnalyzedPermission.fromMap(e as Map<String, dynamic>))
              .toList() ??
          [],
      pluginFindings: (json['plugin_findings'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      warnings: (json['warnings'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      projectHash: projectHash,
    );
  }
}

