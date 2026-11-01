/// Represents a deterministic finding discovered during static source code analysis.
class DetectedApiFinding {
  final String featureName; // e.g., 'Camera', 'Geolocation', 'Microphone'
  final String suggestedPermission; // e.g., 'android.permission.CAMERA'
  final String sourceFile; // relative path e.g., 'script.js'
  final int lineNumber;
  final String apiEvidence; // e.g., 'navigator.mediaDevices.getUserMedia'
  final String codeSnippet; // exact line content
  final String explanation;
  final double confidence; // 0.0 to 1.0
  final bool isRuntimePermission;
  final int minAndroidApi;

  const DetectedApiFinding({
    required this.featureName,
    required this.suggestedPermission,
    required this.sourceFile,
    required this.lineNumber,
    required this.apiEvidence,
    required this.codeSnippet,
    required this.explanation,
    this.confidence = 0.95,
    this.isRuntimePermission = true,
    this.minAndroidApi = 21,
  });

  Map<String, dynamic> toMap() {
    return {
      'feature': featureName,
      'permission': suggestedPermission,
      'file': sourceFile,
      'line': lineNumber,
      'api': apiEvidence,
      'snippet': codeSnippet,
      'explanation': explanation,
      'confidence': confidence,
      'runtime': isRuntimePermission,
      'min_api': minAndroidApi,
    };
  }
}

