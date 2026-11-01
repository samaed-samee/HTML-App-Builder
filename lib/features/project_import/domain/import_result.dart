import '../../../models/project.dart';
import '../../../models/project_configuration.dart';
import '../../../models/project_file.dart';

/// Summary of detected project structure and libraries upon import.
class ProjectMetadata {
  final bool hasPackageJson;
  final String? detectedFramework; // React, Vue, Svelte, Vite, Angular, Vanilla
  final List<String> detectedLibraries;
  final List<String> detectedScripts;
  final List<String> detectedStylesheets;
  final String indexHtmlPath;

  const ProjectMetadata({
    required this.hasPackageJson,
    this.detectedFramework,
    this.detectedLibraries = const [],
    this.detectedScripts = const [],
    this.detectedStylesheets = const [],
    required this.indexHtmlPath,
  });
}

/// The result returned after successfully importing a web project.
class ImportResult {
  final Project project;
  final List<ProjectFile> files;
  final ProjectConfiguration configuration;
  final ProjectMetadata metadata;
  final List<String> warnings;

  const ImportResult({
    required this.project,
    required this.files,
    required this.configuration,
    required this.metadata,
    this.warnings = const [],
  });
}

