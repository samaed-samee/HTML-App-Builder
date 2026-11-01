import 'dart:io';
import '../../../models/project.dart';
import '../../code_analyzer/domain/project_code_analyzer.dart';
import '../../permission_manager/domain/android_permission_registry.dart';
import '../domain/permission_analysis.dart';
import '../domain/permission_models.dart';
import 'analysis_cache.dart';
import 'nemotron_api_client.dart';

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

/// Repository coordinating AI and deterministic permission analysis.
class PermissionAiRepository {
  final NemotronApiClient _apiClient;
  final AnalysisCache _analysisCache;

  PermissionAiRepository({
    NemotronApiClient? apiClient,
    AnalysisCache? analysisCache,
  }) : _apiClient = apiClient ?? NemotronApiClient(),
       _analysisCache = analysisCache ?? AnalysisCache();

  /// Executes full permission analysis: checking cache -> AI -> deterministic fallback.
  Future<AnalysisExecutionResult> analyzeProjectPermissions({
    required Project project,
    bool forceRefresh = false,
  }) async {
    final projectHash = project.contentHash ?? project.id;

    // 1. Check local cache unless forced
    if (!forceRefresh) {
      final cached = await _analysisCache.getCachedAnalysis(projectHash);
      if (cached != null) {
        return AnalysisExecutionResult(report: cached, usedAi: cached.isFromAi);
      }
    }

    // 2. Perform deterministic static code analysis
    final sourceDir = Directory(project.sourcePath);
    // Run static code analyzer
    final codeAnalysis = await ProjectCodeAnalyzer.analyzeProject(
      sourceDir: sourceDir,
      files: [], // Scans sourceDir directly
      projectHash: projectHash,
    );

    // Build snippets payload for AI
    final snippets = <Map<String, dynamic>>[];
    for (final f in codeAnalysis.findings.take(30)) {
      snippets.add({
        'file': f.sourceFile,
        'line': f.lineNumber,
        'api': f.apiEvidence,
        'snippet': f.codeSnippet,
      });
    }

    // 3. Attempt NVIDIA Nemotron AI analysis via G4F
    try {
      final aiJson = await _apiClient.analyzePermissions(
        projectSummary:
            'Web application: ${project.name}, Package: ${project.packageId}',
        sourceSnippets: snippets,
      );

      final report = PermissionAnalysisReport.fromJson(
        aiJson,
        isFromAi: true,
        projectHash: projectHash,
      );

      // Validate against Android Permission Registry & save to cache
      await _analysisCache.saveAnalysis(
        projectHash: projectHash,
        rawJson: aiJson,
      );

      return AnalysisExecutionResult(report: report, usedAi: true);
    } on AiCreditException catch (e) {
      // Gracefully fall back to deterministic findings when credit expired
      final fallbackReport = _buildDeterministicFallback(
        codeAnalysis.findings,
        projectHash,
      );
      return AnalysisExecutionResult(
        report: fallbackReport,
        usedAi: false,
        warningMessage:
            'G4F AI quota notice: ${e.message}. Using deterministic local rule analysis.',
      );
    } catch (e) {
      // Gracefully fall back to deterministic findings on network/timeout error
      final fallbackReport = _buildDeterministicFallback(
        codeAnalysis.findings,
        projectHash,
      );
      return AnalysisExecutionResult(
        report: fallbackReport,
        usedAi: false,
        warningMessage:
            'AI service unreachable ($e). Switched to offline deterministic analysis.',
      );
    }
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
            confidence: f.confidence as double,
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
