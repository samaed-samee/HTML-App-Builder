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

  /// Imports a web application from a live website URL.
  Future<ImportResult> importWebsiteUrl({
    required String url,
    String? customName,
    String? customPackageId,
  }) async {
    final projectId = DateTime.now().millisecondsSinceEpoch.toString();
    final sourceDir = await _fileStorageService.getProjectSourceDir(projectId);

    // Sanitize URL
    String cleanUrl = url.trim();
    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      cleanUrl = 'https://$cleanUrl';
    }

    Uri? uri;
    try {
      uri = Uri.parse(cleanUrl);
    } catch (_) {}

    // Derive app name from domain if not provided
    String derivedName = customName?.trim() ?? '';
    if (derivedName.isEmpty) {
      if (uri != null && uri.host.isNotEmpty) {
        final hostParts = uri.host.split('.');
        if (hostParts.length >= 2) {
          final domainName = hostParts.length > 2 && hostParts.first == 'www'
              ? hostParts[1]
              : hostParts[0];
          derivedName = domainName
              .split(RegExp(r'[-_]'))
              .map((w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '')
              .join(' ');
        } else {
          derivedName = uri.host;
        }
      }
      if (derivedName.isEmpty) {
        derivedName = 'Web App';
      }
    }

    // Derive package ID from domain if not provided
    String? packageId = customPackageId?.trim();
    if (packageId == null || packageId.isEmpty) {
      if (uri != null && uri.host.isNotEmpty) {
        final parts = uri.host
            .split('.')
            .where((p) => p != 'www' && p.isNotEmpty)
            .map((p) => p.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase())
            .where((p) => p.isNotEmpty)
            .toList();
        if (parts.length >= 2) {
          packageId = 'com.${parts.first}.app';
        } else if (parts.isNotEmpty) {
          packageId = 'com.${parts.first}.app';
        }
      }
      packageId ??= 'com.localbuilder.webapp';
    }

    // Generate responsive index.html with native offline fallback & back navigation
    final indexFile = File(p.join(sourceDir.path, 'index.html'));
    await indexFile.parent.create(recursive: true);
    await indexFile.writeAsString('''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no, viewport-fit=cover">
  <title>$derivedName</title>
  <style>
    * {
      box-sizing: border-box;
      margin: 0;
      padding: 0;
      -webkit-tap-highlight-color: transparent;
    }
    html, body {
      width: 100%;
      height: 100%;
      overflow: hidden;
      background-color: #0f172a;
      color: #f8fafc;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
    }
    #splash-container {
      position: fixed;
      inset: 0;
      display: flex;
      flex-direction: column;
      align-items: center;
      justify-content: center;
      background: #0f172a;
      z-index: 9999;
      transition: opacity 0.3s ease-out;
      padding: 24px;
      text-align: center;
    }
    .app-icon {
      width: 80px;
      height: 80px;
      border-radius: 20px;
      background: linear-gradient(135deg, #0284c7, #38bdf8);
      display: flex;
      align-items: center;
      justify-content: center;
      box-shadow: 0 10px 25px -5px rgba(56, 189, 248, 0.4);
      margin-bottom: 24px;
    }
    .app-icon svg {
      width: 44px;
      height: 44px;
      fill: #ffffff;
    }
    .app-title {
      font-size: 22px;
      font-weight: 700;
      color: #ffffff;
      margin-bottom: 8px;
    }
    .app-url {
      font-size: 13px;
      color: #94a3b8;
      max-width: 280px;
      overflow: hidden;
      text-overflow: ellipsis;
      white-space: nowrap;
      margin-bottom: 32px;
    }
    .loader-bar {
      width: 160px;
      height: 4px;
      background: #334155;
      border-radius: 999px;
      overflow: hidden;
      position: relative;
    }
    .loader-bar::after {
      content: '';
      position: absolute;
      top: 0;
      left: 0;
      height: 100%;
      width: 40%;
      background: linear-gradient(90deg, #38bdf8, #818cf8);
      border-radius: 999px;
      animation: indeterminate 1.5s infinite ease-in-out;
    }
    @keyframes indeterminate {
      0% { left: -40%; }
      50% { left: 40%; width: 50%; }
      100% { left: 100%; width: 30%; }
    }
    #error-container {
      display: none;
      flex-direction: column;
      align-items: center;
      justify-content: center;
      position: fixed;
      inset: 0;
      background: #0f172a;
      padding: 32px 24px;
      text-align: center;
      z-index: 10000;
    }
    .error-icon {
      width: 68px;
      height: 68px;
      border-radius: 50%;
      background: rgba(239, 68, 68, 0.15);
      border: 1px solid rgba(239, 68, 68, 0.3);
      display: flex;
      align-items: center;
      justify-content: center;
      margin-bottom: 20px;
    }
    .error-title {
      font-size: 19px;
      font-weight: 700;
      color: #ffffff;
      margin-bottom: 8px;
    }
    .error-desc {
      font-size: 14px;
      color: #94a3b8;
      line-height: 1.5;
      max-width: 300px;
      margin-bottom: 24px;
    }
    .retry-btn {
      background: #38bdf8;
      color: #0f172a;
      font-size: 14px;
      font-weight: 700;
      border: none;
      border-radius: 10px;
      padding: 12px 28px;
      cursor: pointer;
      box-shadow: 0 4px 14px rgba(56, 189, 248, 0.35);
    }
    .retry-btn:active {
      transform: scale(0.97);
    }
  </style>
</head>
<body>
  <div id="splash-container">
    <div class="app-icon">
      <svg viewBox="0 0 24 24"><path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm-1 17.93c-3.95-.49-7-3.85-7-7.93 0-.62.08-1.21.21-1.79L9 15v1c0 1.1.9 2 2 2v1.93zm6.9-2.54c-.26-.81-1-1.39-1.9-1.39h-1v-3c0-.55-.45-1-1-1H8v-2h2c.55 0 1-.45 1-1V7h2c1.1 0 2-.9 2-2v-.41c2.93 1.19 5 4.06 5 7.41 0 2.08-.8 3.97-2.1 5.39z"/></svg>
    </div>
    <div class="app-title">$derivedName</div>
    <div class="app-url">$cleanUrl</div>
    <div class="loader-bar"></div>
  </div>

  <div id="error-container">
    <div class="error-icon">
      <svg width="34" height="34" viewBox="0 0 24 24" fill="none" stroke="#ef4444" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
        <line x1="1" y1="1" x2="23" y2="23"></line>
        <path d="M16.72 11.06A10.94 10.94 0 0 1 19 12.55"></path>
        <path d="M5 12.55a10.94 10.94 0 0 1 5.17-2.39"></path>
        <path d="M10.71 5.05A16 16 0 0 1 22.58 9"></path>
        <path d="M1.42 9a15.91 15.91 0 0 1 4.7-2.88"></path>
        <path d="M8.53 16.11a6 6 0 0 1 6.95 0"></path>
        <line x1="12" y1="20" x2="12.01" y2="20"></line>
      </svg>
    </div>
    <div class="error-title">No Internet Connection</div>
    <div class="error-desc">Unable to reach the website. Please check your Wi-Fi or mobile data and try again.</div>
    <button class="retry-btn" onclick="retryConnection()">Retry Connection</button>
  </div>

  <script>
    const targetUrl = "$cleanUrl";

    function showOfflineError() {
      var splash = document.getElementById('splash-container');
      if (splash) splash.style.display = 'none';
      var err = document.getElementById('error-container');
      if (err) err.style.display = 'flex';
    }

    function retryConnection() {
      var err = document.getElementById('error-container');
      if (err) err.style.display = 'none';
      var splash = document.getElementById('splash-container');
      if (splash) splash.style.display = 'flex';
      setTimeout(connectToWebsite, 300);
    }

    function connectToWebsite() {
      if (!navigator.onLine) {
        showOfflineError();
        return;
      }
      try {
        window.location.replace(targetUrl);
      } catch (e) {
        window.location.href = targetUrl;
      }
    }

    window.addEventListener('offline', showOfflineError);
    window.addEventListener('online', function() {
      var err = document.getElementById('error-container');
      if (err && err.style.display === 'flex') {
        retryConnection();
      }
    });

    setTimeout(connectToWebsite, 150);
  </script>
</body>
</html>''');

    // Also write a config descriptor in sourceDir
    final websiteMetaFile = File(p.join(sourceDir.path, 'website_config.json'));
    await websiteMetaFile.writeAsString(jsonEncode({
      'url': cleanUrl,
      'name': derivedName,
      'packageId': packageId,
      'importedAt': DateTime.now().toIso8601String(),
    }));

    return await _processExtractedProject(
      projectId: projectId,
      sourceDir: sourceDir,
      defaultName: derivedName,
      customPackageId: packageId,
      webUrl: cleanUrl,
      customDescription: 'Native Web App for $cleanUrl',
    );
  }

  /// Scans the imported directory, detects index.html, metadata, libraries,
  /// constructs models, and registers in the database.
  Future<ImportResult> _processExtractedProject({
    required String projectId,
    required Directory sourceDir,
    required String defaultName,
    String? customPackageId,
    String? webUrl,
    String? customDescription,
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
      description: customDescription ?? 'Imported web application with ${projectFiles.length} files.',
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
      webUrl: webUrl,
      orientation: webUrl != null && webUrl.isNotEmpty ? 'auto' : 'unspecified',
      requestPermissionsAtStartup: webUrl != null && webUrl.isNotEmpty,
      approvedPermissions: webUrl != null && webUrl.isNotEmpty
          ? const [
              'android.permission.INTERNET',
              'android.permission.ACCESS_NETWORK_STATE',
              'android.permission.RECORD_AUDIO',
              'android.permission.MODIFY_AUDIO_SETTINGS',
              'android.permission.CAMERA',
              'android.permission.ACCESS_FINE_LOCATION',
              'android.permission.ACCESS_COARSE_LOCATION',
              'android.permission.POST_NOTIFICATIONS',
              'android.permission.WAKE_LOCK',
              'android.permission.VIBRATE',
            ]
          : const [
              'android.permission.INTERNET',
              'android.permission.ACCESS_NETWORK_STATE',
            ],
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

