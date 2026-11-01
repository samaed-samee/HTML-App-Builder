import 'native_feature_category.dart';
import 'native_feature_finding.dart';

/// Complete conversion plan generated for an imported web project.
class NativeConversionPlan {
  final String projectId;
  final List<NativeFeatureFinding> findings;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isApplied;

  const NativeConversionPlan({
    required this.projectId,
    required this.findings,
    required this.createdAt,
    required this.updatedAt,
    this.isApplied = false,
  });

  int get totalCount => findings.length;

  int get compatibleCount => findings.where((f) => f.isCompatible).length;

  int get approvedCount => findings.where((f) => f.isApproved && f.isCompatible).length;

  int get convertedCount => findings.where((f) => f.conversionStatus == 'converted').length;

  Set<String> get requiredPlugins {
    final set = <String>{};
    for (final f in findings) {
      if (f.isApproved && f.isCompatible && f.requiredPlugin.isNotEmpty && f.requiredPlugin != 'None') {
        set.add(f.requiredPlugin);
      }
    }
    return set;
  }

  Set<String> get requiredPermissions {
    final set = <String>{};
    for (final f in findings) {
      if (f.isApproved && f.isCompatible) {
        set.addAll(f.requiredPermissions);
      }
    }
    return set;
  }

  Map<NativeFeatureCategory, List<NativeFeatureFinding>> get byCategory {
    final map = <NativeFeatureCategory, List<NativeFeatureFinding>>{};
    for (final cat in NativeFeatureCategory.values) {
      final list = findings.where((f) => f.category == cat).toList();
      if (list.isNotEmpty) {
        map[cat] = list;
      }
    }
    return map;
  }

  NativeConversionPlan copyWith({
    String? projectId,
    List<NativeFeatureFinding>? findings,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isApplied,
  }) {
    return NativeConversionPlan(
      projectId: projectId ?? this.projectId,
      findings: findings ?? this.findings,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isApplied: isApplied ?? this.isApplied,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'project_id': projectId,
      'findings': findings.map((f) => f.toMap()).toList(),
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
      'is_applied': isApplied ? 1 : 0,
    };
  }

  factory NativeConversionPlan.fromMap(Map<String, dynamic> map) {
    return NativeConversionPlan(
      projectId: map['project_id'] as String,
      findings: (map['findings'] as List<dynamic>?)
              ?.map((f) => NativeFeatureFinding.fromMap(f as Map<String, dynamic>))
              .toList() ??
          [],
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int? ?? 0),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int? ?? 0),
      isApplied: map['is_applied'] == 1 || map['is_applied'] == true,
    );
  }
}

