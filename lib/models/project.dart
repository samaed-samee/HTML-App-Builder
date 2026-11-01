/// Represents an imported web project managed by Local App Builder.
class Project {
  final String id;
  final String name;
  final String? description;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String sourcePath;
  final String webRootPath;
  final String? contentHash;
  final String packageId;
  final String versionName;
  final int versionCode;

  const Project({
    required this.id,
    required this.name,
    this.description,
    required this.createdAt,
    required this.updatedAt,
    required this.sourcePath,
    required this.webRootPath,
    this.contentHash,
    required this.packageId,
    required this.versionName,
    required this.versionCode,
  });

  Project copyWith({
    String? id,
    String? name,
    String? description,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? sourcePath,
    String? webRootPath,
    String? contentHash,
    String? packageId,
    String? versionName,
    int? versionCode,
  }) {
    return Project(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      sourcePath: sourcePath ?? this.sourcePath,
      webRootPath: webRootPath ?? this.webRootPath,
      contentHash: contentHash ?? this.contentHash,
      packageId: packageId ?? this.packageId,
      versionName: versionName ?? this.versionName,
      versionCode: versionCode ?? this.versionCode,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
      'source_path': sourcePath,
      'web_root_path': webRootPath,
      'content_hash': contentHash,
      'package_id': packageId,
      'version_name': versionName,
      'version_code': versionCode,
    };
  }

  factory Project.fromMap(Map<String, dynamic> map) {
    return Project(
      id: map['id'] as String,
      name: map['name'] as String,
      description: map['description'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
      sourcePath: map['source_path'] as String,
      webRootPath: map['web_root_path'] as String,
      contentHash: map['content_hash'] as String?,
      packageId: map['package_id'] as String,
      versionName: map['version_name'] as String,
      versionCode: map['version_code'] as int,
    );
  }
}

