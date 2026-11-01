import 'detected_api_finding.dart';

/// Aggregated result of static code analysis for an entire project.
class CodeAnalyzerResult {
  final List<DetectedApiFinding> findings;
  final List<String> detectedPlugins;
  final List<String> detectedPermissions;
  final Map<String, int> fileStats; // html: 2, js: 5, etc.
  final String projectHash;

  const CodeAnalyzerResult({
    required this.findings,
    required this.detectedPlugins,
    required this.detectedPermissions,
    required this.fileStats,
    required this.projectHash,
  });

  bool get hasFindings => findings.isNotEmpty;

  List<DetectedApiFinding> findingsForFeature(String feature) {
    return findings.where((f) => f.featureName.toLowerCase() == feature.toLowerCase()).toList();
  }
}

