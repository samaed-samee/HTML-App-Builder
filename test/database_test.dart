import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_web_apkbuilder/core/database/app_database.dart';
import 'package:local_web_apkbuilder/core/filesystem/file_storage_service.dart';
import 'package:local_web_apkbuilder/models/project.dart';
import 'package:local_web_apkbuilder/models/project_configuration.dart';
import 'package:local_web_apkbuilder/models/project_file.dart';
import 'package:local_web_apkbuilder/repositories/project_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory tempDir;
  late FileStorageService storageService;
  late AppDatabase appDb;
  late ProjectRepository projectRepo;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('db_test_');
    storageService = FileStorageService(baseDir: tempDir);
    appDb = AppDatabase(fileStorageService: storageService);
    projectRepo = ProjectRepository(appDatabase: appDb, fileStorageService: storageService);
  });

  tearDown(() async {
    await appDb.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('Database initializes and stores projects cleanly', () async {
    final now = DateTime.now();
    final project = Project(
      id: 'test_p1',
      name: 'Test Project',
      description: 'A test project',
      createdAt: now,
      updatedAt: now,
      sourcePath: '${tempDir.path}/test_p1/source',
      webRootPath: '',
      packageId: 'com.test.app',
      versionName: '1.0.0',
      versionCode: 1,
    );

    final config = ProjectConfiguration(
      id: 'cfg_test_p1',
      projectId: 'test_p1',
      appName: 'Test Project',
      packageId: 'com.test.app',
      versionName: '1.0.0',
      versionCode: 1,
    );

    final files = [
      ProjectFile(
        id: 'f1',
        projectId: 'test_p1',
        relativePath: 'index.html',
        fileType: 'html',
        sizeBytes: 120,
        lastModified: now,
      ),
    ];

    await projectRepo.insertProject(project, files, config);

    final projects = await projectRepo.getAllProjects();
    expect(projects.length, equals(1));
    expect(projects.first.name, equals('Test Project'));

    final projectFiles = await projectRepo.getProjectFiles('test_p1');
    expect(projectFiles.length, equals(1));
    expect(projectFiles.first.relativePath, equals('index.html'));

    final retrievedConfig = await projectRepo.getConfiguration('test_p1');
    expect(retrievedConfig, isNotNull);
    expect(retrievedConfig!.appName, equals('Test Project'));

    // Count test
    final count = await projectRepo.getTotalProjectCount();
    expect(count, equals(1));

    // Delete test
    await projectRepo.deleteProject('test_p1');
    final afterDelete = await projectRepo.getAllProjects();
    expect(afterDelete.isEmpty, isTrue);
  });
}

