import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Manages application-private file system sandboxing and directory structures.
class FileStorageService {
  Directory? _baseDir;

  FileStorageService({Directory? baseDir}) : _baseDir = baseDir;

  /// Returns the base directory for app data.
  Future<Directory> getBaseDir() async {
    if (_baseDir != null) return _baseDir!;
    final appDocDir = await getApplicationDocumentsDirectory();
    _baseDir = Directory(p.join(appDocDir.path, 'local_app_builder'));
    if (!await _baseDir!.exists()) {
      await _baseDir!.create(recursive: true);
    }
    return _baseDir!;
  }

  /// Returns the root projects directory.
  Future<Directory> getProjectsDir() async {
    final base = await getBaseDir();
    final dir = Directory(p.join(base.path, 'projects'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Returns a specific project's storage directory.
  Future<Directory> getProjectDirectory(String projectId) async {
    final projectsDir = await getProjectsDir();
    final dir = Directory(p.join(projectsDir.path, projectId));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Returns the project's source web assets directory (where HTML/JS/CSS live).
  Future<Directory> getProjectSourceDir(String projectId) async {
    final projDir = await getProjectDirectory(projectId);
    final srcDir = Directory(p.join(projDir.path, 'source'));
    if (!await srcDir.exists()) await srcDir.create(recursive: true);
    return srcDir;
  }

  /// Returns the directory where native Capacitor projects are generated.
  Future<Directory> getProjectCapacitorDir(String projectId) async {
    final projDir = await getProjectDirectory(projectId);
    final capDir = Directory(p.join(projDir.path, 'capacitor_android'));
    if (!await capDir.exists()) await capDir.create(recursive: true);
    return capDir;
  }

  /// Returns the output directory for generated APKs and AABs.
  Future<Directory> getBuildsDir(String projectId) async {
    final projDir = await getProjectDirectory(projectId);
    final buildsDir = Directory(p.join(projDir.path, 'builds'));
    if (!await buildsDir.exists()) await buildsDir.create(recursive: true);
    return buildsDir;
  }

  /// Returns the directory for storing signing keystores.
  Future<Directory> getKeystoresDir() async {
    final base = await getBaseDir();
    final dir = Directory(p.join(base.path, 'keystores'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Returns a temporary working directory.
  Future<Directory> getTempDir() async {
    final base = await getBaseDir();
    final tempDir = Directory(p.join(base.path, 'temp', DateTime.now().millisecondsSinceEpoch.toString()));
    if (!await tempDir.exists()) await tempDir.create(recursive: true);
    return tempDir;
  }

  /// Calculates total size of a directory in bytes.
  Future<int> getDirectorySizeBytes(Directory dir) async {
    if (!await dir.exists()) return 0;
    int total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
  }

  /// Clears temporary compile and build cache directories.
  Future<int> clearBuildCache() async {
    final base = await getBaseDir();
    final tempParent = Directory(p.join(base.path, 'temp'));
    int bytesFreed = 0;
    if (await tempParent.exists()) {
      bytesFreed = await getDirectorySizeBytes(tempParent);
      try {
        await tempParent.delete(recursive: true);
      } catch (_) {}
      await tempParent.create(recursive: true);
    }
    return bytesFreed;
  }
}

