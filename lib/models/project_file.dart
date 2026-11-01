/// Represents an individual file within an imported web project.
class ProjectFile {
  final String id;
  final String projectId;
  final String relativePath;
  final String fileType; // html, js, css, asset, package_json, etc.
  final int sizeBytes;
  final DateTime lastModified;

  const ProjectFile({
    required this.id,
    required this.projectId,
    required this.relativePath,
    required this.fileType,
    required this.sizeBytes,
    required this.lastModified,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'project_id': projectId,
      'relative_path': relativePath,
      'file_type': fileType,
      'size_bytes': sizeBytes,
      'last_modified': lastModified.millisecondsSinceEpoch,
    };
  }

  factory ProjectFile.fromMap(Map<String, dynamic> map) {
    return ProjectFile(
      id: map['id'] as String,
      projectId: map['project_id'] as String,
      relativePath: map['relative_path'] as String,
      fileType: map['file_type'] as String,
      sizeBytes: map['size_bytes'] as int,
      lastModified: DateTime.fromMillisecondsSinceEpoch(map['last_modified'] as int),
    );
  }
}

