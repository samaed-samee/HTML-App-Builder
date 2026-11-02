import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import '../../../core/filesystem/file_storage_service.dart';
import '../../../models/project.dart';
import '../domain/native_conversion_plan.dart';
import '../domain/native_feature_analyzer.dart';

/// Manages generation and persistence of native conversion plans using offline AST analysis.
class NativeConversionRepository {
  final FileStorageService _storageService;

  NativeConversionRepository({
    FileStorageService? storageService,
  }) : _storageService = storageService ?? FileStorageService();

  /// Loads saved conversion plan for a project if available.
  Future<NativeConversionPlan?> getConversionPlan(String projectId) async {
    try {
      final projDir = await _storageService.getProjectDirectory(projectId);
      final planFile = File(p.join(projDir.path, 'native_conversion_plan.json'));
      if (await planFile.exists()) {
        final content = await planFile.readAsString();
        final map = jsonDecode(content) as Map<String, dynamic>;
        return NativeConversionPlan.fromMap(map);
      }
    } catch (_) {}
    return null;
  }

  /// Persists a conversion plan for a project.
  Future<void> saveConversionPlan(NativeConversionPlan plan) async {
    try {
      final projDir = await _storageService.getProjectDirectory(plan.projectId);
      final planFile = File(p.join(projDir.path, 'native_conversion_plan.json'));
      final jsonStr = const JsonEncoder.withIndent('  ').convert(plan.toMap());
      await planFile.writeAsString(jsonStr, flush: true);
    } catch (_) {}
  }

  /// Analyzes a project, generates the conversion plan via 100% offline static analyzer,
  /// and saves the plan.
  Future<NativeConversionPlan> analyzeAndGeneratePlan({
    required Project project,
    bool forceRefresh = false,
    bool useAi = false,
  }) async {
    if (!forceRefresh) {
      final existing = await getConversionPlan(project.id);
      if (existing != null && existing.findings.isNotEmpty) {
        return existing;
      }
    }

    final sourceDir = Directory(project.sourcePath);
    // Run deterministic static AST & regex analysis
    final plan = await NativeFeatureAnalyzer.analyzeProject(
      sourceDir: sourceDir,
      project: project,
    );

    await saveConversionPlan(plan);
    return plan;
  }
}
