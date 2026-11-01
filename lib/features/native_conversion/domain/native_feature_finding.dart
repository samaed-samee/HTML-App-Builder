import 'native_feature_category.dart';

/// Represents a detected browser feature and its recommended native Android mapping.
class NativeFeatureFinding {
  final String id;
  final String featureName;
  final NativeFeatureCategory category;
  final String sourceFile;
  final int lineNumber;
  final String codeSnippet;
  final String existingWebImplementation;
  final String recommendedNativeImplementation;
  final String requiredPlugin;
  final List<String> requiredPermissions;
  final double confidence;
  final bool requiresUserApproval;
  final bool isCompatible;
  final bool isApproved;
  final String conversionStatus; // 'detected', 'approved', 'converted', 'ignored'
  final String? explanation;

  const NativeFeatureFinding({
    required this.id,
    required this.featureName,
    required this.category,
    required this.sourceFile,
    required this.lineNumber,
    required this.codeSnippet,
    required this.existingWebImplementation,
    required this.recommendedNativeImplementation,
    required this.requiredPlugin,
    this.requiredPermissions = const [],
    this.confidence = 0.95,
    this.requiresUserApproval = false,
    this.isCompatible = true,
    this.isApproved = true,
    this.conversionStatus = 'detected',
    this.explanation,
  });

  NativeFeatureFinding copyWith({
    String? id,
    String? featureName,
    NativeFeatureCategory? category,
    String? sourceFile,
    int? lineNumber,
    String? codeSnippet,
    String? existingWebImplementation,
    String? recommendedNativeImplementation,
    String? requiredPlugin,
    List<String>? requiredPermissions,
    double? confidence,
    bool? requiresUserApproval,
    bool? isCompatible,
    bool? isApproved,
    String? conversionStatus,
    String? explanation,
  }) {
    return NativeFeatureFinding(
      id: id ?? this.id,
      featureName: featureName ?? this.featureName,
      category: category ?? this.category,
      sourceFile: sourceFile ?? this.sourceFile,
      lineNumber: lineNumber ?? this.lineNumber,
      codeSnippet: codeSnippet ?? this.codeSnippet,
      existingWebImplementation: existingWebImplementation ?? this.existingWebImplementation,
      recommendedNativeImplementation: recommendedNativeImplementation ?? this.recommendedNativeImplementation,
      requiredPlugin: requiredPlugin ?? this.requiredPlugin,
      requiredPermissions: requiredPermissions ?? this.requiredPermissions,
      confidence: confidence ?? this.confidence,
      requiresUserApproval: requiresUserApproval ?? this.requiresUserApproval,
      isCompatible: isCompatible ?? this.isCompatible,
      isApproved: isApproved ?? this.isApproved,
      conversionStatus: conversionStatus ?? this.conversionStatus,
      explanation: explanation ?? this.explanation,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'feature_name': featureName,
      'category': category.name,
      'source_file': sourceFile,
      'line_number': lineNumber,
      'code_snippet': codeSnippet,
      'existing_web_impl': existingWebImplementation,
      'recommended_native_impl': recommendedNativeImplementation,
      'required_plugin': requiredPlugin,
      'required_permissions': requiredPermissions,
      'confidence': confidence,
      'requires_user_approval': requiresUserApproval ? 1 : 0,
      'is_compatible': isCompatible ? 1 : 0,
      'is_approved': isApproved ? 1 : 0,
      'conversion_status': conversionStatus,
      'explanation': explanation,
    };
  }

  factory NativeFeatureFinding.fromMap(Map<String, dynamic> map) {
    return NativeFeatureFinding(
      id: map['id'] as String,
      featureName: map['feature_name'] as String,
      category: NativeFeatureCategory.values.firstWhere(
        (c) => c.name == (map['category'] as String),
        orElse: () => NativeFeatureCategory.other,
      ),
      sourceFile: map['source_file'] as String,
      lineNumber: map['line_number'] as int? ?? 1,
      codeSnippet: map['code_snippet'] as String? ?? '',
      existingWebImplementation: map['existing_web_impl'] as String? ?? '',
      recommendedNativeImplementation: map['recommended_native_impl'] as String? ?? '',
      requiredPlugin: map['required_plugin'] as String? ?? 'Capacitor Bridge',
      requiredPermissions: (map['required_permissions'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      confidence: (map['confidence'] as num?)?.toDouble() ?? 0.9,
      requiresUserApproval: map['requires_user_approval'] == 1 || map['requires_user_approval'] == true,
      isCompatible: map['is_compatible'] == 1 || map['is_compatible'] == true,
      isApproved: map['is_approved'] == 1 || map['is_approved'] == true,
      conversionStatus: map['conversion_status'] as String? ?? 'detected',
      explanation: map['explanation'] as String?,
    );
  }
}

