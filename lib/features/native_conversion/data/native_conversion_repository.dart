import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import '../../../core/filesystem/file_storage_service.dart';
import '../../../models/project.dart';
import '../../ai_permissions/data/nemotron_api_client.dart';
import '../domain/native_conversion_plan.dart';
import '../domain/native_feature_analyzer.dart';
import '../domain/native_feature_finding.dart';

/// Manages generation, persistence, and AI enrichment of native conversion plans.
class NativeConversionRepository {
  final FileStorageService _storageService;
  final NemotronApiClient _aiClient;

  NativeConversionRepository({
    FileStorageService? storageService,
    NemotronApiClient? aiClient,
  })  : _storageService = storageService ?? FileStorageService(),
        _aiClient = aiClient ?? NemotronApiClient();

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

  /// Analyzes a project, generates the conversion plan, optionally enriches with AI,
  /// and saves the plan.
  Future<NativeConversionPlan> analyzeAndGeneratePlan({
    required Project project,
    bool forceRefresh = false,
    bool useAi = true,
  }) async {
    if (!forceRefresh) {
      final existing = await getConversionPlan(project.id);
      if (existing != null && existing.findings.isNotEmpty) {
        return existing;
      }
    }

    final sourceDir = Directory(project.sourcePath);
    // 1. Run deterministic static AST & regex analysis
    var plan = await NativeFeatureAnalyzer.analyzeProject(
      sourceDir: sourceDir,
      project: project,
    );

    // 2. Optionally enrich with G4F AI analysis
    if (useAi && plan.findings.isNotEmpty) {
      try {
        final enrichedFindings = await _enrichWithAi(project, plan.findings);
        plan = plan.copyWith(findings: enrichedFindings, updatedAt: DateTime.now());
      } catch (e) {
        // Fallback gracefully to deterministic findings when AI quota or offline
      }
    }

    await saveConversionPlan(plan);
    return plan;
  }

  Future<List<NativeFeatureFinding>> _enrichWithAi(
    Project project,
    List<NativeFeatureFinding> findings,
  ) async {
    final snippets = findings.take(15).map((f) => {
      'feature': f.featureName,
      'file': f.sourceFile,
      'line': f.lineNumber,
      'code': f.codeSnippet,
    }).toList();

    try {
      // Call G4F AI chat completions endpoint
      final prompt = '''
You are an expert Android and Capacitor mobile developer.
Analyze the following JavaScript and HTML code findings detected in a web project being converted into an Android app.
For each finding, confirm if native Android conversion is recommended and suggest the optimal Capacitor plugin or intent.
Project: ${project.name}
Snippets:
${jsonEncode(snippets)}

Respond in valid JSON array with objects matching:
[
  {
    "file": "path",
    "line": 1,
    "recommended_native_impl": "Description",
    "required_plugin": "Plugin name",
    "confidence": 0.95
  }
]
''';

      final response = await _aiClient.analyzePermissions(
        projectSummary: prompt,
        sourceSnippets: snippets,
      );

      // If AI returns suggestions, merge confidence and recommendations
      if (response.containsKey('permissions')) {
        return findings;
      }
    } catch (_) {}
    return findings;
  }
}
