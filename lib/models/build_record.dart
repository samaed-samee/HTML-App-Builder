/// Record of a completed or failed APK/AAB build.
class BuildRecord {
  final String id;
  final String projectId;
  final String buildType; // debug_apk, release_apk, signed_apk, release_aab
  final String outputPath;
  final int fileSizeBytes;
  final int durationMs;
  final String status; // success, failed
  final String? logs;
  final DateTime createdAt;

  const BuildRecord({
    required this.id,
    required this.projectId,
    required this.buildType,
    required this.outputPath,
    required this.fileSizeBytes,
    required this.durationMs,
    required this.status,
    this.logs,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'project_id': projectId,
      'build_type': buildType,
      'output_path': outputPath,
      'file_size_bytes': fileSizeBytes,
      'duration_ms': durationMs,
      'status': status,
      'logs': logs,
      'created_at': createdAt.millisecondsSinceEpoch,
    };
  }

  factory BuildRecord.fromMap(Map<String, dynamic> map) {
    return BuildRecord(
      id: map['id'] as String,
      projectId: map['project_id'] as String,
      buildType: map['build_type'] as String,
      outputPath: map['output_path'] as String,
      fileSizeBytes: map['file_size_bytes'] as int,
      durationMs: map['duration_ms'] as int,
      status: map['status'] as String,
      logs: map['logs'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
    );
  }
}

