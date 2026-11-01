import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_web_apkbuilder/core/filesystem/file_storage_service.dart';
import 'package:local_web_apkbuilder/features/capacitor_generator/domain/capacitor_project_generator.dart';
import 'package:local_web_apkbuilder/features/plugin_manager/domain/builtin_plugins.dart';
import 'package:local_web_apkbuilder/models/project.dart';
import 'package:local_web_apkbuilder/models/project_configuration.dart';

void main() {
  group('Capacitor 8 Project Generator Tests', () {
    late Directory tempDir;
    late FileStorageService storageService;
    late CapacitorProjectGenerator generator;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('cap_gen_test_');
      storageService = FileStorageService(baseDir: tempDir);
      generator = CapacitorProjectGenerator(fileStorageService: storageService);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Generates full Capacitor 8 project structure with manifest and config', () async {
      final now = DateTime.now();
      final projectDir = Directory('${tempDir.path}/sample_project');
      await projectDir.create(recursive: true);

      final indexFile = File('${projectDir.path}/index.html');
      await indexFile.writeAsString('<html><body>App Test</body></html>');

      final project = Project(
        id: 'cap_test_1',
        name: 'My Camera App',
        createdAt: now,
        updatedAt: now,
        sourcePath: projectDir.path,
        webRootPath: '',
        packageId: 'com.test.cameraapp',
        versionName: '1.2.0',
        versionCode: 2,
      );

      final config = ProjectConfiguration(
        id: 'cfg_1',
        projectId: 'cap_test_1',
        appName: 'My Camera App',
        packageId: 'com.test.cameraapp',
        versionName: '1.2.0',
        versionCode: 2,
        orientation: 'portrait',
      );

      final result = await generator.generateProject(
        project: project,
        configuration: config,
        approvedPermissions: [
          'android.permission.CAMERA',
          'android.permission.ACCESS_FINE_LOCATION',
        ],
        activePlugins: BuiltinPlugins.list,
      );

      expect(await result.capacitorConfigFile.exists(), isTrue);
      final capConfigContent = await result.capacitorConfigFile.readAsString();
      expect(capConfigContent, contains("appId: 'com.test.cameraapp'"));
      expect(capConfigContent, contains("appName: 'My Camera App'"));

      // Check Manifest
      expect(await result.manifestFile.exists(), isTrue);
      final manifestContent = await result.manifestFile.readAsString();
      expect(manifestContent, contains('android.permission.CAMERA'));
      expect(manifestContent, contains('android.permission.ACCESS_FINE_LOCATION'));
      expect(manifestContent, contains('android:screenOrientation="portrait"'));

      // Check copied www/ assets
      final destIndex = File('${result.wwwDir.path}/index.html');
      expect(await destIndex.exists(), isTrue);
      expect(await destIndex.readAsString(), contains('App Test'));

      // Check package.json dependencies
      final packageJsonFile = File('${result.projectDir.path}/package.json');
      expect(await packageJsonFile.exists(), isTrue);
      final packageJsonContent = await packageJsonFile.readAsString();
      expect(packageJsonContent, contains('@capacitor/core'));
      expect(packageJsonContent, contains('@capacitor/camera'));
    });
  });
}

