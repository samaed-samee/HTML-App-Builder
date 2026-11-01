import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;
import '../../../core/filesystem/file_storage_service.dart';
import '../../../core/security/zip_safety_validator.dart';
import '../../../models/project.dart';
import '../../../models/project_configuration.dart';
import '../../../models/project_file.dart';
import '../../../repositories/project_repository.dart';
import 'import_result.dart';

class ProjectImporter {
  final FileStorageService _fileStorageService;
  final ProjectRepository _projectRepository;

  ProjectImporter({
    FileStorageService? fileStorageService,
    ProjectRepository? projectRepository,
  })  : _fileStorageService = fileStorageService ?? FileStorageService(),
        _projectRepository = projectRepository ?? ProjectRepository();

  /// Imports a complete web project from a ZIP archive.
  Future<ImportResult> importZipFile(
    File zipFile, {
    String? customName,
    String? customPackageId,
  }) async {
    final projectId = DateTime.now().millisecondsSinceEpoch.toString();
    final sourceDir = await _fileStorageService.getProjectSourceDir(projectId);

    // Read and safely validate/extract ZIP
    final bytes = await zipFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);
    await ZipSafetyValidator.safelyExtract(archive, sourceDir);

    return await _processExtractedProject(
      projectId: projectId,
      sourceDir: sourceDir,
      defaultName: customName ?? p.basenameWithoutExtension(zipFile.path),
      customPackageId: customPackageId,
    );
  }

  /// Imports an application from individual selected files.
  Future<ImportResult> importIndividualFiles(
    List<File> files, {
    required String projectName,
    String? customPackageId,
  }) async {
    final projectId = DateTime.now().millisecondsSinceEpoch.toString();
    final sourceDir = await _fileStorageService.getProjectSourceDir(projectId);

    for (final file in files) {
      final fileName = p.basename(file.path);
      final destPath = p.join(sourceDir.path, fileName);
      await file.copy(destPath);
    }

    return await _processExtractedProject(
      projectId: projectId,
      sourceDir: sourceDir,
      defaultName: projectName,
      customPackageId: customPackageId,
    );
  }

  /// Scans the imported directory, detects index.html, metadata, libraries,
  /// constructs models, and registers in the database.
  Future<ImportResult> _processExtractedProject({
    required String projectId,
    required Directory sourceDir,
    required String defaultName,
    String? customPackageId,
  }) async {
    final List<ProjectFile> projectFiles = [];
    final List<String> warnings = [];
    final sourceCanonical = p.canonicalize(sourceDir.path);

    // List all files recursively
    final entities = await sourceDir.list(recursive: true, followLinks: false).toList();
    File? indexHtmlFile;
    File? packageJsonFile;
    final List<int> combinedBytes = [];

    for (final entity in entities) {
      if (entity is File) {
        final relPath = p.relative(entity.path, from: sourceCanonical).replaceAll('\\', '/');
        final baseName = p.basename(entity.path).toLowerCase();
        final ext = p.extension(entity.path).toLowerCase();
        final stat = await entity.stat();

        final fileType = _determineFileType(baseName, ext);
        projectFiles.add(
          ProjectFile(
            id: '${projectId}_${projectFiles.length}',
            projectId: projectId,
            relativePath: relPath,
            fileType: fileType,
            sizeBytes: stat.size,
            lastModified: stat.modified,
          ),
        );

        if (baseName == 'index.html' && indexHtmlFile == null) {
          indexHtmlFile = entity;
        } else if (baseName == 'index.html') {
          // If we found a root index.html vs nested, prefer the shallower one
          final currentDepth = p.split(p.relative(indexHtmlFile!.path, from: sourceCanonical)).length;
          final newDepth = p.split(relPath).length;
          if (newDepth < currentDepth) {
            indexHtmlFile = entity;
          }
        }

        if (baseName == 'package.json') {
          packageJsonFile = entity;
        }

        // Sample bytes for SHA-256 calculation
        if (stat.size <= 256 * 1024) {
          final b = await entity.readAsBytes();
          combinedBytes.addAll(b.take(1024));
        }
      }
    }

    if (indexHtmlFile == null) {
      warnings.add('No "index.html" found in the root. Created a fallback index.html for preview.');
      final fallbackIndex = File(p.join(sourceCanonical, 'index.html'));
      await fallbackIndex.writeAsString('''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>$defaultName</title>
</head>
<body>
  <h1>$defaultName</h1>
  <p>Application loaded successfully.</p>
</body>
</html>''');
      indexHtmlFile = fallbackIndex;
      projectFiles.add(
        ProjectFile(
          id: '${projectId}_fallback_index',
          projectId: projectId,
          relativePath: 'index.html',
          fileType: 'html',
          sizeBytes: await fallbackIndex.length(),
          lastModified: DateTime.now(),
        ),
      );
    }

    // Determine web root path relative to sourceDir
    final webRootRel = p.relative(p.dirname(indexHtmlFile.path), from: sourceCanonical).replaceAll('\\', '/');
    final cleanWebRoot = (webRootRel == '.' || webRootRel.isEmpty) ? '' : webRootRel;

    // Inspect index.html & package.json for metadata
    final metadata = await _extractMetadata(indexHtmlFile, packageJsonFile);

    // Compute SHA-256 hash
    final contentHash = sha256.convert(combinedBytes.isEmpty ? utf8.encode(projectId) : combinedBytes).toString();

    // Package ID sanitization
    final cleanAppName = defaultName.trim().isEmpty ? 'WebApp' : defaultName.trim();
    final packageSuffix = cleanAppName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
    final packageId = customPackageId ?? 'com.localbuilder.${packageSuffix.isEmpty ? "app" : packageSuffix}';

    final now = DateTime.now();
    final project = Project(
      id: projectId,
      name: cleanAppName,
      description: 'Imported web application with ${projectFiles.length} files.',
      createdAt: now,
      updatedAt: now,
      sourcePath: sourceCanonical,
      webRootPath: cleanWebRoot,
      contentHash: contentHash,
      packageId: packageId,
      versionName: '1.0.0',
      versionCode: 1,
    );

    final config = ProjectConfiguration(
      id: 'cfg_$projectId',
      projectId: projectId,
      appName: cleanAppName,
      packageId: packageId,
      versionName: '1.0.0',
      versionCode: 1,
    );

    // Insert into SQLite database
    await _projectRepository.insertProject(project, projectFiles, config);

    return ImportResult(
      project: project,
      files: projectFiles,
      configuration: config,
      metadata: metadata,
      warnings: warnings,
    );
  }

  String _determineFileType(String baseName, String ext) {
    if (baseName == 'package.json') return 'package_json';
    if (ext == '.html' || ext == '.htm') return 'html';
    if (ext == '.js' || ext == '.mjs' || ext == '.cjs' || ext == '.ts') return 'js';
    if (ext == '.css' || ext == '.scss' || ext == '.sass' || ext == '.less') return 'css';
    if (['.png', '.jpg', '.jpeg', '.gif', '.svg', '.webp', '.ico'].contains(ext)) return 'image';
    if (['.woff', '.woff2', '.ttf', '.otf', '.eot'].contains(ext)) return 'font';
    return 'asset';
  }

  Future<ProjectMetadata> _extractMetadata(File indexHtml, File? packageJson) async {
    bool hasPkg = packageJson != null;
    String? framework;
    final List<String> libraries = [];
    final List<String> scripts = [];
    final List<String> stylesheets = [];

    // Check package.json if present
    if (packageJson != null && await packageJson.exists()) {
      try {
        final content = await packageJson.readAsString();
        final json = jsonDecode(content) as Map<String, dynamic>;
        final deps = {
          ...(json['dependencies'] as Map<String, dynamic>? ?? {}),
          ...(json['devDependencies'] as Map<String, dynamic>? ?? {}),
        };

        if (deps.containsKey('react')) framework = 'React';
        if (deps.containsKey('vue')) framework = 'Vue.js';
        if (deps.containsKey('svelte')) framework = 'Svelte';
        if (deps.containsKey('@angular/core')) framework = 'Angular';
        if (deps.containsKey('@capacitor/core')) libraries.add('Capacitor Core');

        for (final k in deps.keys) {
          if (k.startsWith('@capacitor/')) libraries.add(k);
        }
      } catch (_) {}
    }

    // Parse index.html
    try {
      final htmlContent = await indexHtml.readAsString();
      final doc = html_parser.parse(htmlContent);

      for (final script in doc.querySelectorAll('script[src]')) {
        final src = script.attributes['src'];
        if (src != null) {
          scripts.add(src);
          if (src.contains('react')) framework ??= 'React';
          if (src.contains('vue')) framework ??= 'Vue.js';
          if (src.contains('tailwind')) libraries.add('Tailwind CSS');
          if (src.contains('bootstrap')) libraries.add('Bootstrap');
        }
      }

      for (final link in doc.querySelectorAll('link[rel="stylesheet"][href]')) {
        final href = link.attributes['href'];
        if (href != null) stylesheets.add(href);
      }
    } catch (_) {}

    return ProjectMetadata(
      hasPackageJson: hasPkg,
      detectedFramework: framework ?? 'Vanilla Web',
      detectedLibraries: libraries,
      detectedScripts: scripts,
      detectedStylesheets: stylesheets,
      indexHtmlPath: indexHtml.path,
    );
  }
}

