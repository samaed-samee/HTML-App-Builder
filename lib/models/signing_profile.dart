/// Android Keystore signing profile details.
class SigningProfile {
  final String id;
  final String profileName;
  final String keystorePath;
  final String keyAlias;
  final bool isDefault;
  final DateTime createdAt;

  const SigningProfile({
    required this.id,
    required this.profileName,
    required this.keystorePath,
    required this.keyAlias,
    this.isDefault = false,
    required this.createdAt,
  });

  /// Checks if this profile is the built-in system default key.
  bool get isBuiltInDefault =>
      isDefault ||
      id == 'profile_builtin_default' ||
      profileName.toLowerCase().contains('standard release') ||
      keystorePath.contains('standard_release.keystore');

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'profile_name': profileName,
      'keystore_path': keystorePath,
      'key_alias': keyAlias,
      'is_default': isDefault ? 1 : 0,
      'created_at': createdAt.millisecondsSinceEpoch,
    };
  }

  factory SigningProfile.fromMap(Map<String, dynamic> map) {
    return SigningProfile(
      id: map['id'] as String,
      profileName: map['profile_name'] as String,
      keystorePath: map['keystore_path'] as String,
      keyAlias: map['key_alias'] as String,
      isDefault: (map['is_default'] as int) == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
    );
  }
}

