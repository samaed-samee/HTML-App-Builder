import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';
import '../core/database/tables.dart';
import '../core/filesystem/file_storage_service.dart';
import '../models/project.dart';
import '../models/project_configuration.dart';
import '../models/project_file.dart';

class ProjectRepository {
  final AppDatabase _appDatabase;
  final FileStorageService _fileStorageService;

  ProjectRepository({
    AppDatabase? appDatabase,
    FileStorageService? fileStorageService,
  }) : _appDatabase = appDatabase ?? AppDatabase(),
       _fileStorageService = fileStorageService ?? FileStorageService();

  Future<List<Project>> getAllProjects() async {
    final db = await _appDatabase.database;
    final maps = await db.query(
      DatabaseTables.tableProjects,
      orderBy: 'updated_at DESC',
    );
    return maps.map((m) => Project.fromMap(m)).toList();
  }

  Future<List<Project>> getRecentProjects({int limit = 5}) async {
    final db = await _appDatabase.database;
    final maps = await db.query(
      DatabaseTables.tableProjects,
      orderBy: 'updated_at DESC',
      limit: limit,
    );
    return maps.map((m) => Project.fromMap(m)).toList();
  }

  Future<int> getTotalProjectCount() async {
    final db = await _appDatabase.database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM ${DatabaseTables.tableProjects}',
    );
    return (result.first['count'] as int?) ?? 0;
  }

  Future<Project?> getProjectById(String id) async {
    final db = await _appDatabase.database;
    final maps = await db.query(
      DatabaseTables.tableProjects,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return Project.fromMap(maps.first);
  }

  Future<void> insertProject(
    Project project,
    List<ProjectFile> files,
    ProjectConfiguration config,
  ) async {
    final db = await _appDatabase.database;
    await db.transaction((txn) async {
      await txn.insert(DatabaseTables.tableProjects, project.toMap());

      for (final file in files) {
        await txn.insert(DatabaseTables.tableProjectFiles, file.toMap());
      }

      await txn.insert(DatabaseTables.tableConfigurations, config.toMap());
    });
  }

  Future<void> updateProject(Project project) async {
    final db = await _appDatabase.database;
    await db.update(
      DatabaseTables.tableProjects,
      project.toMap(),
      where: 'id = ?',
      whereArgs: [project.id],
    );
  }

  Future<void> deleteProject(String id) async {
    final db = await _appDatabase.database;
    await db.delete(
      DatabaseTables.tableProjects,
      where: 'id = ?',
      whereArgs: [id],
    );

    // Clean up project disk storage
    try {
      final dir = await _fileStorageService.getProjectDirectory(id);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }

  Future<List<ProjectFile>> getProjectFiles(String projectId) async {
    final db = await _appDatabase.database;
    final maps = await db.query(
      DatabaseTables.tableProjectFiles,
      where: 'project_id = ?',
      whereArgs: [projectId],
      orderBy: 'relative_path ASC',
    );
    return maps.map((m) => ProjectFile.fromMap(m)).toList();
  }

  Future<ProjectConfiguration?> getConfiguration(String projectId) async {
    final db = await _appDatabase.database;
    final maps = await db.query(
      DatabaseTables.tableConfigurations,
      where: 'project_id = ?',
      whereArgs: [projectId],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return ProjectConfiguration.fromMap(maps.first);
  }

  Future<void> updateConfiguration(ProjectConfiguration config) async {
    final db = await _appDatabase.database;
    await db.insert(
      DatabaseTables.tableConfigurations,
      config.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<String>> getApprovedPermissions(String projectId) async {
    final config = await getConfiguration(projectId);
    if (config != null && config.approvedPermissions.isNotEmpty) {
      return config.approvedPermissions;
    }

    final db = await _appDatabase.database;
    final rows = await db.query(
      DatabaseTables.tablePermissions,
      where: 'project_id = ? AND is_approved = 1',
      whereArgs: [projectId],
    );

    if (rows.isNotEmpty) {
      return rows.map((r) => r['permission_name'] as String).toList();
    }

    return const [
      'android.permission.INTERNET',
      'android.permission.ACCESS_NETWORK_STATE',
    ];
  }

  Future<void> saveApprovedPermissions(String projectId, List<String> permissions) async {
    final db = await _appDatabase.database;

    await db.transaction((txn) async {
      // 1. Mark existing as not approved
      await txn.update(
        DatabaseTables.tablePermissions,
        {'is_approved': 0},
        where: 'project_id = ?',
        whereArgs: [projectId],
      );

      // 2. Mark approved or insert
      for (final perm in permissions) {
        final existing = await txn.query(
          DatabaseTables.tablePermissions,
          where: 'project_id = ? AND permission_name = ?',
          whereArgs: [projectId, perm],
          limit: 1,
        );

        if (existing.isNotEmpty) {
          await txn.update(
            DatabaseTables.tablePermissions,
            {'is_approved': 1},
            where: 'id = ?',
            whereArgs: [existing.first['id']],
          );
        } else {
          await txn.insert(
            DatabaseTables.tablePermissions,
            {
              'id': 'perm_${projectId}_${perm.hashCode.abs()}',
              'project_id': projectId,
              'permission_name': perm,
              'status': 'required',
              'source_file': 'manifest_config',
              'line_number': 0,
              'api_evidence': 'User configuration',
              'explanation': 'Added to project configuration',
              'confidence': 1.0,
              'is_approved': 1,
            },
          );
        }
      }
    });

    // 3. Also update ProjectConfiguration
    final config = await getConfiguration(projectId);
    if (config != null) {
      await updateConfiguration(config.copyWith(approvedPermissions: permissions));
    }
  }
}
