import 'dart:io';
import '../../../models/project.dart';
import '../../code_analyzer/domain/project_code_analyzer.dart';
import '../../permission_manager/domain/android_permission_registry.dart';
import '../domain/permission_analysis.dart';
import '../domain/permission_models.dart';
import 'analysis_cache.dart';

/// Result of permission analysis with status whether it used AI or deterministic fallback.
class AnalysisExecutionResult {
  final PermissionAnalysisReport report;
  final bool usedAi;
  final String? warningMessage;

  const AnalysisExecutionResult({
    required this.report,
    required this.usedAi,
    this.warningMessage,
  });
}

/// Offline Repository performing 100% on-device deterministic AST and regex permission analysis.
class PermissionAiRepository {
  final AnalysisCache _analysisCache;

  PermissionAiRepository({
    dynamic apiClient,
    AnalysisCache? analysisCache,
  }) : _analysisCache = analysisCache ?? AnalysisCache();

  /// Executes offline permission analysis via deterministic static code analyzer.
  Future<AnalysisExecutionResult> analyzeProjectPermissions({
    required Project project,
    bool forceRefresh = false,
  }) async {
    final projectHash = project.contentHash ?? project.id;

    // 1. Check local cache unless forced
    if (!forceRefresh) {
      final cached = await _analysisCache.getCachedAnalysis(projectHash);
      if (cached != null) {
        return AnalysisExecutionResult(report: cached, usedAi: false);
      }
    }

    // 2. Perform deterministic static code analysis
    final sourceDir = Directory(project.sourcePath);
    final codeAnalysis = await ProjectCodeAnalyzer.analyzeProject(
      sourceDir: sourceDir,
      files: [],
      projectHash: projectHash,
    );

    // 3. Build deterministic report from detected AST findings
    final report = _buildDeterministicFallback(
      codeAnalysis.findings,
      projectHash,
    );

    await _analysisCache.saveAnalysis(
      projectHash: projectHash,
      rawJson: report.toJson(),
    );

    return AnalysisExecutionResult(
      report: report,
      usedAi: false,
    );
  }

  PermissionAnalysisReport _buildDeterministicFallback(
    List<dynamic> findings,
    String projectHash,
  ) {
    final permissions = <AnalyzedPermission>[];
    final seen = <String>{};

    for (final f in findings) {
      final perm = f.suggestedPermission as String;
      if (!seen.contains(perm)) {
        seen.add(perm);
        final regInfo = AndroidPermissionRegistry.getPermissionInfo(perm);
        permissions.add(
          AnalyzedPermission(
            permission: perm,
            status: 'recommended',
            confidence: (f.confidence as num).toDouble(),
            reason: f.explanation as String,
            evidenceFiles: [f.sourceFile as String],
            runtimeRequest: regInfo?.isDangerous ?? true,
            minAndroidApi: regInfo?.minSdk ?? 21,
            sourceLine: f.lineNumber as int,
            apiEvidence: f.apiEvidence as String,
          ),
        );
      }
    }

    return PermissionAnalysisReport(
      isFromAi: false,
      detectedFeatures: [],
      permissions: permissions,
      projectHash: projectHash,
      warnings: ['Generated via offline deterministic static analysis engine.'],
    );
  }
}
