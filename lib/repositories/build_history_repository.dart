import '../core/database/app_database.dart';
import '../core/database/tables.dart';
import '../models/build_record.dart';

class BuildHistoryRepository {
  final AppDatabase _appDatabase;

  BuildHistoryRepository({AppDatabase? appDatabase})
      : _appDatabase = appDatabase ?? AppDatabase();

  Future<List<BuildRecord>> getAllBuilds({int limit = 50}) async {
    final db = await _appDatabase.database;
    final maps = await db.query(
      DatabaseTables.tableBuildHistory,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return maps.map((m) => BuildRecord.fromMap(m)).toList();
  }

  Future<List<BuildRecord>> getBuildsForProject(String projectId) async {
    final db = await _appDatabase.database;
    final maps = await db.query(
      DatabaseTables.tableBuildHistory,
      where: 'project_id = ?',
      whereArgs: [projectId],
      orderBy: 'created_at DESC',
    );
    return maps.map((m) => BuildRecord.fromMap(m)).toList();
  }

  Future<BuildRecord?> getLastBuild() async {
    final db = await _appDatabase.database;
    final maps = await db.query(
      DatabaseTables.tableBuildHistory,
      orderBy: 'created_at DESC',
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return BuildRecord.fromMap(maps.first);
  }

  Future<void> insertBuild(BuildRecord build) async {
    final db = await _appDatabase.database;
    await db.insert(
      DatabaseTables.tableBuildHistory,
      build.toMap(),
    );
  }

  Future<void> deleteBuild(String id) async {
    final db = await _appDatabase.database;
    await db.delete(
      DatabaseTables.tableBuildHistory,
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}

