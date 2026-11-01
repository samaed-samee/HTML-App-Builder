import 'dart:io';
import 'package:path/path.dart' as p;
import '../../../models/project_file.dart';
import '../parsers/dependency_analyzer.dart';
import '../parsers/html_code_analyzer.dart';
import '../parsers/javascript_code_analyzer.dart';
import 'code_analyzer_result.dart';
import 'detected_api_finding.dart';

/// Orchestrates static code analysis across all source files of a web project.
class ProjectCodeAnalyzer {
  static Future<CodeAnalyzerResult> analyzeProject({
    required Directory sourceDir,
    required List<ProjectFile> files,
    required String projectHash,
  }) async {
    final allFindings = <DetectedApiFinding>[];
    final detectedPlugins = <String>{};
    final detectedPermissions = <String>{};
    final fileStats = <String, int>{
      'html': 0,
      'js': 0,
      'css': 0,
      'asset': 0,
    };

    final targetFiles = <ProjectFile>[...files];
    if (targetFiles.isEmpty && await sourceDir.exists()) {
      await for (final entity in sourceDir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          final rel = p.relative(entity.path, from: sourceDir.path).replaceAll('\\', '/');
          final ext = p.extension(entity.path).toLowerCase();
          final baseName = p.basename(entity.path).toLowerCase();
          if (baseName == 'native_feature_bridge.js') {
            continue; // Skip generated bridge script during analysis
          }
          String type = 'asset';
          if (baseName == 'package.json') {
            type = 'package_json';
          } else if (ext == '.html' || ext == '.htm') {
            type = 'html';
          } else if (ext == '.js' || ext == '.ts' || ext == '.mjs') {
            type = 'js';
          } else if (ext == '.css') {
            type = 'css';
          }
          targetFiles.add(
            ProjectFile(
              id: rel,
              projectId: '',
              relativePath: rel,
              fileType: type,
              sizeBytes: await entity.length(),
              lastModified: await entity.lastModified(),
            ),
          );
        }
      }
    }

    for (final file in targetFiles) {
      if (file.relativePath.contains('native_feature_bridge.js')) continue;
      final diskFile = File(p.join(sourceDir.path, file.relativePath));
      if (!await diskFile.exists()) continue;

      fileStats[file.fileType] = (fileStats[file.fileType] ?? 0) + 1;

      if (file.fileType == 'html') {
        try {
          final content = await diskFile.readAsString();
          final findings = HtmlCodeAnalyzer.analyze(file.relativePath, content);
          allFindings.addAll(findings);
        } catch (_) {}
      } else if (file.fileType == 'js') {
        try {
          final content = await diskFile.readAsString();
          final findings = JavaScriptCodeAnalyzer.analyze(file.relativePath, content);
          allFindings.addAll(findings);
        } catch (_) {}
      } else if (file.fileType == 'package_json') {
        try {
          final content = await diskFile.readAsString();
          final findings = DependencyAnalyzer.analyzePackageJson(file.relativePath, content);
          allFindings.addAll(findings);
        } catch (_) {}
      }
    }

    for (final f in allFindings) {
      detectedPermissions.add(f.suggestedPermission);
      detectedPlugins.add(f.featureName);
    }

    return CodeAnalyzerResult(
      findings: allFindings,
      detectedPlugins: detectedPlugins.toList(),
      detectedPermissions: detectedPermissions.toList(),
      fileStats: fileStats,
      projectHash: projectHash,
    );
  }
}

