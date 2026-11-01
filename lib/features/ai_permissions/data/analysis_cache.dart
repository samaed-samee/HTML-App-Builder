import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/tables.dart';
import '../domain/permission_analysis.dart';

/// Manages caching of AI and deterministic permission analyses in SQLite.
class AnalysisCache {
  final AppDatabase _appDatabase;
  static const String currentAnalyzerVersion = 'nemotron-3-550b-v1';

  AnalysisCache({AppDatabase? appDatabase})
      : _appDatabase = appDatabase ?? AppDatabase();

  /// Retrieves cached analysis report if it exists for this project hash.
  Future<PermissionAnalysisReport?> getCachedAnalysis(String projectHash) async {
    final db = await _appDatabase.database;
    final maps = await db.query(
      DatabaseTables.tableAnalysisCache,
      where: 'project_hash = ? AND analyzer_version = ?',
      whereArgs: [projectHash, currentAnalyzerVersion],
      limit: 1,
    );

    if (maps.isEmpty) return null;

    try {
      final jsonStr = maps.first['analysis_json'] as String;
      final jsonMap = jsonDecode(jsonStr) as Map<String, dynamic>;
      return PermissionAnalysisReport.fromJson(
        jsonMap,
        isFromAi: true,
        projectHash: projectHash,
      );
    } catch (_) {
      return null;
    }
  }

  /// Saves an analysis report in SQLite cache.
  Future<void> saveAnalysis({
    required String projectHash,
    required Map<String, dynamic> rawJson,
  }) async {
    final db = await _appDatabase.database;
    await db.insert(
      DatabaseTables.tableAnalysisCache,
      {
        'id': 'cache_$projectHash',
        'project_hash': projectHash,
        'analyzer_version': currentAnalyzerVersion,
        'analysis_json': jsonEncode(rawJson),
        'created_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Clears cache for a specific project hash.
  Future<void> invalidate(String projectHash) async {
    final db = await _appDatabase.database;
    await db.delete(
      DatabaseTables.tableAnalysisCache,
      where: 'project_hash = ?',
      whereArgs: [projectHash],
    );
  }
}
