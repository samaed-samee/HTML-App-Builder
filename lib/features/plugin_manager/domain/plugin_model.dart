/// Representation of a Capacitor 8 plugin (built-in or custom).
class CapacitorPluginModel {
  final String id;
  final String name;
  final String packageName;
  final String version;
  final String description;
  final List<String> requiredPermissions;
  final List<String> manifestTags; // XML tags required in AndroidManifest.xml
  final bool isBuiltin;
  final bool isEnabled;
  final int minAndroidApi;

  const CapacitorPluginModel({
    required this.id,
    required this.name,
    required this.packageName,
    required this.version,
    required this.description,
    this.requiredPermissions = const [],
    this.manifestTags = const [],
    this.isBuiltin = true,
    this.isEnabled = true,
    this.minAndroidApi = 21,
  });

  CapacitorPluginModel copyWith({
    String? id,
    String? name,
    String? packageName,
    String? version,
    String? description,
    List<String>? requiredPermissions,
    List<String>? manifestTags,
    bool? isBuiltin,
    bool? isEnabled,
    int? minAndroidApi,
  }) {
    return CapacitorPluginModel(
      id: id ?? this.id,
      name: name ?? this.name,
      packageName: packageName ?? this.packageName,
      version: version ?? this.version,
      description: description ?? this.description,
      requiredPermissions: requiredPermissions ?? this.requiredPermissions,
      manifestTags: manifestTags ?? this.manifestTags,
      isBuiltin: isBuiltin ?? this.isBuiltin,
      isEnabled: isEnabled ?? this.isEnabled,
      minAndroidApi: minAndroidApi ?? this.minAndroidApi,
    );
  }
}

