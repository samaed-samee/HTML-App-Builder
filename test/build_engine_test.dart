import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:local_web_apkbuilder/core/database/app_database.dart';
import 'package:local_web_apkbuilder/core/filesystem/file_storage_service.dart';
import 'package:local_web_apkbuilder/features/build_engine/domain/apk_validator.dart';
import 'package:local_web_apkbuilder/features/build_engine/domain/axml_modifier.dart';
import 'package:local_web_apkbuilder/features/build_engine/domain/local_build_engine.dart';
import 'package:local_web_apkbuilder/features/capacitor_generator/domain/capacitor_project_generator.dart';
import 'package:local_web_apkbuilder/features/plugin_manager/domain/builtin_plugins.dart';
import 'package:local_web_apkbuilder/features/signing_manager/domain/apk_signer.dart';
import 'package:local_web_apkbuilder/features/signing_manager/domain/keystore_service.dart';
import 'package:local_web_apkbuilder/models/project.dart';
import 'package:local_web_apkbuilder/models/project_configuration.dart';
import 'package:local_web_apkbuilder/repositories/build_history_repository.dart';
import 'package:local_web_apkbuilder/repositories/project_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('Local Build Engine & APK Validation Tests', () {
    late Directory tempDir;
    late FileStorageService storageService;
    late AppDatabase appDb;
    late BuildHistoryRepository buildRepo;
    late LocalBuildEngine engine;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('build_engine_test_');
      storageService = FileStorageService(baseDir: tempDir);
      appDb = AppDatabase(fileStorageService: storageService);
      buildRepo = BuildHistoryRepository(appDatabase: appDb);
      final gen = CapacitorProjectGenerator(fileStorageService: storageService);
      final keystore = KeystoreService(
        fileStorageService: storageService,
        appDatabase: appDb,
      );
      engine = LocalBuildEngine(
        fileStorageService: storageService,
        generator: gen,
        keystoreService: keystore,
        buildHistoryRepository: buildRepo,
      );
    });

    tearDown(() async {
      await appDb.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Compiles, signs, and deep validates Signed Release APK with real runtime template', () async {
      final now = DateTime.now();
      final sourceDir = Directory('${tempDir.path}/test_app_source');
      await sourceDir.create(recursive: true);

      final indexFile = File('${sourceDir.path}/index.html');
      await indexFile.writeAsString(
        '<!DOCTYPE html><html><head><title>App</title></head><body><h1>Hello World</h1></body></html>',
      );

      final project = Project(
        id: 'build_proj_1',
        name: 'Build Test App',
        createdAt: now,
        updatedAt: now,
        sourcePath: sourceDir.path,
        webRootPath: '',
        packageId: 'com.localbuilder.buildtest',
        versionName: '1.0.0',
        versionCode: 1,
      );

      final config = ProjectConfiguration(
        id: 'cfg_build_proj_1',
        projectId: 'build_proj_1',
        appName: 'Build Test App',
        packageId: 'com.localbuilder.buildtest',
        versionName: '1.0.0',
        versionCode: 1,
      );

      final projectRepo = ProjectRepository(
        appDatabase: appDb,
        fileStorageService: storageService,
      );
      await projectRepo.insertProject(project, [], config);

      final events = await engine
          .build(
            project: project,
            configuration: config,
            approvedPermissions: [
              'android.permission.INTERNET',
              'android.permission.CAMERA',
            ],
            activePlugins: BuiltinPlugins.list,
            buildType: BuildType.signedApk,
          )
          .toList();

      expect(events.isNotEmpty, isTrue);
      if (events.last.stage == 'Failed') {
        fail('Build failed with: ${events.last.message}');
      }
      expect(events.last.stage, equals('Completed'));
      expect(events.last.progress, equals(1.0));
      expect(events.last.artifactPath, isNotNull);

      // Verify the generated APK file on disk
      final outputApk = File(events.last.artifactPath!);
      expect(await outputApk.exists(), isTrue);

      // Verify APK passes deep APK validation
      final report = await ApkValidator.validateApk(outputApk);
      expect(report.isValid, isTrue, reason: 'Errors: ${report.errors.join(", ")}');
      expect(report.checks.length, greaterThanOrEqualTo(7));

      // Verify each individual integrity check
      for (final check in report.checks) {
        expect(check.isPassed, isTrue, reason: 'Failed check: ${check.title} - ${check.detail}');
      }

      // Verify cryptographic signature of the output APK
      final verification = await ApkSigner.verifyApk(outputApk);
      expect(verification.isValid, isTrue);
      expect(verification.sha256Fingerprint, isNotNull);

      // Verify build record in SQLite
      final history = await buildRepo.getAllBuilds();
      expect(history.length, equals(1));
      expect(history.first.status, equals('success'));
      expect(history.first.buildType, equals('signedApk'));
    });

    test('Injects custom launcher icon across Android mipmaps into output APK', () async {
      final now = DateTime.now();
      final sourceDir = Directory('${tempDir.path}/test_custom_icon_app');
      await sourceDir.create(recursive: true);

      final indexFile = File('${sourceDir.path}/index.html');
      await indexFile.writeAsString('<!DOCTYPE html><html><body><h1>Icon Test</h1></body></html>');

      // Create a test 512x512 PNG icon
      final testIconFile = File('${tempDir.path}/custom_icon.png');
      final testImg = img.Image(width: 512, height: 512);
      img.fill(testImg, color: img.ColorRgba8(2, 132, 199, 255)); // Primary sky color
      await testIconFile.writeAsBytes(img.encodePng(testImg));

      final project = Project(
        id: 'icon_proj_1',
        name: 'Icon Test App',
        createdAt: now,
        updatedAt: now,
        sourcePath: sourceDir.path,
        webRootPath: '',
        packageId: 'com.localbuilder.icontest',
        versionName: '1.0.0',
        versionCode: 1,
      );

      final config = ProjectConfiguration(
        id: 'cfg_icon_proj_1',
        projectId: 'icon_proj_1',
        appName: 'Icon Test App',
        packageId: 'com.localbuilder.icontest',
        versionName: '1.0.0',
        versionCode: 1,
        appIconPath: testIconFile.path,
      );

      final projectRepo = ProjectRepository(
        appDatabase: appDb,
        fileStorageService: storageService,
      );
      await projectRepo.insertProject(project, [], config);

      final events = await engine
          .build(
            project: project,
            configuration: config,
            approvedPermissions: ['android.permission.INTERNET'],
            activePlugins: BuiltinPlugins.list,
            buildType: BuildType.signedApk,
          )
          .toList();

      expect(events.last.stage, equals('Completed'));
      final outputApk = File(events.last.artifactPath!);
      expect(await outputApk.exists(), isTrue);

      // Verify that the output APK contains the custom launcher icons
      final apkBytes = await outputApk.readAsBytes();
      final archive = ZipDecoder().decodeBytes(apkBytes);

      final mdpiIcon = archive.findFile('res/mipmap-mdpi-v4/ic_launcher.png');
      expect(mdpiIcon, isNotNull);

      // Verify that the icon is valid PNG
      final iconBytes = mdpiIcon!.content as List<int>;
      expect(iconBytes.length, greaterThan(50));
      expect(iconBytes[0], equals(0x89));
      expect(iconBytes[1], equals(0x50)); // 'P'
      expect(iconBytes[2], equals(0x4E)); // 'N'
      expect(iconBytes[3], equals(0x47)); // 'G'
    });

    test('Builds APK with customized App Name, Package ID, Version Code, Version Name, and Approved Permissions', () async {
      final now = DateTime.now();
      final sourceDir = Directory('${tempDir.path}/test_custom_app');
      await sourceDir.create(recursive: true);

      final indexFile = File('${sourceDir.path}/index.html');
      await indexFile.writeAsString('<!DOCTYPE html><html><body><h1>Customized Shopping App</h1></body></html>');

      final project = Project(
        id: 'custom_proj_101',
        name: 'Super Store App',
        createdAt: now,
        updatedAt: now,
        sourcePath: sourceDir.path,
        webRootPath: '',
        packageId: 'com.abdul.superstore',
        versionName: '4.2.0',
        versionCode: 105,
      );

      final config = ProjectConfiguration(
        id: 'cfg_custom_proj_101',
        projectId: 'custom_proj_101',
        appName: 'Super Store App',
        packageId: 'com.abdul.superstore',
        versionName: '4.2.0',
        versionCode: 105,
        approvedPermissions: [
          'android.permission.INTERNET',
          'android.permission.CAMERA',
          'android.permission.ACCESS_FINE_LOCATION',
          'android.permission.POST_NOTIFICATIONS',
        ],
      );

      final projectRepo = ProjectRepository(
        appDatabase: appDb,
        fileStorageService: storageService,
      );
      await projectRepo.insertProject(project, [], config);
      await projectRepo.saveApprovedPermissions(project.id, config.approvedPermissions);

      final events = await engine
          .build(
            project: project,
            configuration: config,
            approvedPermissions: config.approvedPermissions,
            activePlugins: BuiltinPlugins.list,
            buildType: BuildType.signedApk,
          )
          .toList();

      expect(events.last.stage, equals('Completed'));
      expect(events.last.artifactPath, isNotNull);

      final outputApk = File(events.last.artifactPath!);
      expect(await outputApk.exists(), isTrue);

      // 1. Verify deep APK validation passes
      final report = await ApkValidator.validateApk(outputApk);
      expect(report.isValid, isTrue, reason: 'Validation errors: ${report.errors.join(", ")}');

      // 2. Extract and inspect binary AndroidManifest.xml from output APK
      final apkBytes = await outputApk.readAsBytes();
      final archive = ZipDecoder().decodeBytes(apkBytes);
      final manifestEntry = archive.findFile('AndroidManifest.xml')!;
      final manifestBytes = Uint8List.fromList(manifestEntry.content as List<int>);

      final meta = AxmlModifier.readManifestMetadata(manifestBytes);

      // Verify custom App Name
      expect(meta.appName, equals('Super Store App'));

      // Verify custom Package ID
      expect(meta.packageId, equals('com.abdul.superstore'));

      // Verify custom Version Name & Code
      expect(meta.versionName, equals('4.2.0'));
      expect(meta.versionCode, equals(105));

      // Verify Approved Permissions injected as <uses-permission> tags
      expect(meta.permissions.contains('android.permission.INTERNET'), isTrue);
      expect(meta.permissions.contains('android.permission.CAMERA'), isTrue);
      expect(meta.permissions.contains('android.permission.ACCESS_FINE_LOCATION'), isTrue);
      expect(meta.permissions.contains('android.permission.POST_NOTIFICATIONS'), isTrue);
      expect(meta.permissions.contains('android.permission.WAKE_LOCK'), isTrue);
      expect(meta.permissions.contains('android.permission.VIBRATE'), isTrue);
      expect(meta.permissions.contains('com.abdul.superstore.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'), isTrue);
      expect(meta.permissions.length, equals(7));

      // 3. Verify signing
      final verification = await ApkSigner.verifyApk(outputApk);
      expect(verification.isValid, isTrue);
    });

    test('Auto-merges permissions detected in HTML and JS code into output APK', () async {
      final now = DateTime.now();
      final sourceDir = Directory('${tempDir.path}/web_with_media');
      await sourceDir.create(recursive: true);

      // Create an index.html with mic and gallery file input
      final indexFile = File('${sourceDir.path}/index.html');
      await indexFile.writeAsString('''
<!DOCTYPE html>
<html>
<head><title>Media App</title></head>
<body>
  <h1>Voice and Photo App</h1>
  <button id="mic" onclick="recordAudio()">Speak</button>
  <input type="file" accept="image/*" id="galleryInput">
  <button id="camera">Snap Photo</button>
  <script src="app.js"></script>
</body>
</html>
''');

      // Create app.js with getUserMedia
      final jsFile = File('${sourceDir.path}/app.js');
      await jsFile.writeAsString('''
function recordAudio() {
  navigator.mediaDevices.getUserMedia({ audio: true }).then(stream => {
    console.log("Audio recording started");
  });
}
function takePhoto() {
  navigator.mediaDevices.getUserMedia({ video: true }).then(stream => {
    console.log("Camera started");
  });
}
''');

      final project = Project(
        id: 'media_proj_1',
        name: 'Media Test App',
        createdAt: now,
        updatedAt: now,
        sourcePath: sourceDir.path,
        webRootPath: '',
        packageId: 'com.test.mediaapp',
        versionName: '1.0.0',
        versionCode: 1,
      );

      final config = ProjectConfiguration(
        id: 'cfg_media_proj_1',
        projectId: 'media_proj_1',
        appName: 'Media Test App',
        packageId: 'com.test.mediaapp',
        versionName: '1.0.0',
        versionCode: 1,
        // Only default internet permission approved by default
        approvedPermissions: ['android.permission.INTERNET'],
      );

      final projectRepo = ProjectRepository(
        appDatabase: appDb,
        fileStorageService: storageService,
      );
      await projectRepo.insertProject(project, [], config);

      final events = await engine
          .build(
            project: project,
            configuration: config,
            approvedPermissions: config.approvedPermissions,
            activePlugins: BuiltinPlugins.list,
            buildType: BuildType.signedApk,
          )
          .toList();

      expect(events.last.stage, equals('Completed'));
      expect(events.last.artifactPath, isNotNull);

      final outputApk = File(events.last.artifactPath!);
      expect(await outputApk.exists(), isTrue);

      final apkBytes = await outputApk.readAsBytes();
      final archive = ZipDecoder().decodeBytes(apkBytes);
      final manifestEntry = archive.findFile('AndroidManifest.xml')!;
      final manifestBytes = Uint8List.fromList(manifestEntry.content as List<int>);

      final meta = AxmlModifier.readManifestMetadata(manifestBytes);

      // Verify that RECORD_AUDIO, CAMERA, and READ_MEDIA_IMAGES were auto-merged!
      expect(meta.permissions, contains('android.permission.INTERNET'));
      expect(meta.permissions, contains('android.permission.RECORD_AUDIO'));
      expect(meta.permissions, contains('android.permission.CAMERA'));
      expect(meta.permissions, contains('android.permission.READ_MEDIA_IMAGES'));
    });
  });
}
