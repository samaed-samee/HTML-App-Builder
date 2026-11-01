import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../filesystem/file_storage_service.dart';
import 'tables.dart';

/// Database management service handling SQLite connections, table migrations,
/// and transactions across mobile and desktop test runtimes.
class AppDatabase {
  static Database? _instance;
  static const String dbName = 'local_app_builder.db';
  static const int dbVersion = 2;

  final FileStorageService _fileStorageService;

  AppDatabase({FileStorageService? fileStorageService})
      : _fileStorageService = fileStorageService ?? FileStorageService();

  /// Returns the singleton database connection.
  Future<Database> get database async {
    if (_instance != null && _instance!.isOpen) {
      return _instance!;
    }
    _instance = await _initDatabase();
    return _instance!;
  }

  Future<Database> _initDatabase() async {
    // Automatically configure sqflite_common_ffi when running in desktop test environments
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final baseDir = await _fileStorageService.getBaseDir();
    final dbPath = p.join(baseDir.path, dbName);

    return await openDatabase(
      dbPath,
      version: dbVersion,
      onConfigure: (db) async {
        // Enforce foreign key constraints
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        final batch = db.batch();
        batch.execute(DatabaseTables.createProjectsTable);
        batch.execute(DatabaseTables.createProjectFilesTable);
        batch.execute(DatabaseTables.createPermissionsTable);
        batch.execute(DatabaseTables.createPluginsTable);
        batch.execute(DatabaseTables.createConfigurationsTable);
        batch.execute(DatabaseTables.createBuildHistoryTable);
        batch.execute(DatabaseTables.createAnalysisCacheTable);
        batch.execute(DatabaseTables.createSigningProfilesTable);
        await batch.commit(noResult: true);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          try {
            await db.execute('ALTER TABLE ${DatabaseTables.tableConfigurations} ADD COLUMN app_icon_path TEXT');
          } catch (_) {}
        }
      },
    );
  }

  /// Closes the database connection.
  Future<void> close() async {
    if (_instance != null && _instance!.isOpen) {
      await _instance!.close();
      _instance = null;
    }
  }
}

