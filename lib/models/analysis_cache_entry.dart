/// Cached AI permission detection results keyed by SHA-256 hash.
class AnalysisCacheEntry {
  final String id;
  final String projectHash;
  final String analyzerVersion;
  final String analysisJson;
  final DateTime createdAt;

  const AnalysisCacheEntry({
    required this.id,
    required this.projectHash,
    required this.analyzerVersion,
    required this.analysisJson,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'project_hash': projectHash,
      'analyzer_version': analyzerVersion,
      'analysis_json': analysisJson,
      'created_at': createdAt.millisecondsSinceEpoch,
    };
  }

  factory AnalysisCacheEntry.fromMap(Map<String, dynamic> map) {
    return AnalysisCacheEntry(
      id: map['id'] as String,
      projectHash: map['project_hash'] as String,
      analyzerVersion: map['analyzer_version'] as String,
      analysisJson: map['analysis_json'] as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
    );
  }
}

