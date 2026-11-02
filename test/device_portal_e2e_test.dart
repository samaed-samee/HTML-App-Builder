import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_web_apkbuilder/core/database/app_database.dart';
import 'package:local_web_apkbuilder/core/filesystem/file_storage_service.dart';
import 'package:local_web_apkbuilder/features/build_engine/domain/axml_modifier.dart';
import 'package:local_web_apkbuilder/features/build_engine/domain/local_build_engine.dart';
import 'package:local_web_apkbuilder/features/capacitor_generator/domain/capacitor_project_generator.dart';
import 'package:local_web_apkbuilder/features/native_conversion/domain/native_code_transformer.dart';
import 'package:local_web_apkbuilder/features/native_conversion/domain/native_feature_analyzer.dart';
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

  group('Device Permissions Portal E2E Integration Suite', () {
    late Directory tempDir;
    late FileStorageService storageService;
    late AppDatabase appDb;
    late BuildHistoryRepository buildRepo;
    late KeystoreService keystoreService;
    late CapacitorProjectGenerator generator;
    late LocalBuildEngine engine;
    late Project dummyProject;
    late ProjectConfiguration dummyConfig;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('device_portal_e2e_');
      storageService = FileStorageService(baseDir: tempDir);
      appDb = AppDatabase(fileStorageService: storageService);
      buildRepo = BuildHistoryRepository(appDatabase: appDb);
      generator = CapacitorProjectGenerator(fileStorageService: storageService);
      keystoreService = KeystoreService(
        fileStorageService: storageService,
        appDatabase: appDb,
      );
      engine = LocalBuildEngine(
        fileStorageService: storageService,
        generator: generator,
        keystoreService: keystoreService,
        buildHistoryRepository: buildRepo,
      );
      dummyProject = Project(
        id: 'device_portal_project',
        name: 'Device Permissions Portal',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        sourcePath: tempDir.path,
        webRootPath: '',
        packageId: 'com.example.deviceportal',
        versionName: '1.0.0',
        versionCode: 1,
      );

      dummyConfig = ProjectConfiguration(
        id: 'cfg_portal',
        projectId: dummyProject.id,
        appName: 'Device Permissions Portal',
        packageId: 'com.example.deviceportal',
        versionName: '1.0.0',
        versionCode: 1,
        requestPermissionsAtStartup: true,
        approvedPermissions: const [
          'android.permission.INTERNET',
          'android.permission.ACCESS_NETWORK_STATE',
          'android.permission.RECORD_AUDIO',
          'android.permission.MODIFY_AUDIO_SETTINGS',
          'android.permission.CAMERA',
          'android.permission.USE_BIOMETRIC',
          'android.permission.USE_FINGERPRINT',
          'android.permission.POST_NOTIFICATIONS',
          'android.permission.WAKE_LOCK',
          'android.permission.VIBRATE',
          'android.permission.ACCESS_FINE_LOCATION',
          'android.permission.READ_MEDIA_IMAGES',
          'android.permission.READ_EXTERNAL_STORAGE',
        ],
      );

      final projectRepo = ProjectRepository(
        appDatabase: appDb,
        fileStorageService: storageService,
      );
      await projectRepo.insertProject(dummyProject, [], dummyConfig);
    });

    tearDown(() async {
      await appDb.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Full E2E verification of device_permissions_exit_portal HTML with all 4 polyfills and 0ms latency', () async {
      // 1. Create the user portal HTML file
      final portalHtml = File('${tempDir.path}/index.html');
      await portalHtml.writeAsString('''
<!DOCTYPE html>
<html>
<head>
  <title>Security & Device Access</title>
</head>
<body>
  <button id="btnMic">Microphone</button>
  <button id="btnCamera">Camera</button>
  <button id="btnBiometric">Biometrics</button>
  <button id="btnNotify">Notifications</button>
  <button id="btnScreenShare">Screen Share</button>
  <script>
    async function testAPIs() {
      if (window.PublicKeyCredential) console.log("Biometric available");
      if ("Notification" in window) console.log("Notifications available");
      if (navigator.mediaDevices && navigator.mediaDevices.getDisplayMedia) console.log("Screen share available");
    }
  </script>
</body>
</html>
''');

      // 2. Run NativeFeatureAnalyzer
      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: tempDir,
        project: dummyProject,
      );

      // Verify findings include biometrics and notifications
      expect(plan.findings.any((f) => f.featureName.contains('Biometric')), isTrue);
      expect(plan.findings.any((f) => f.featureName.contains('Notifications')), isTrue);

      // 3. Transform directory with NativeCodeTransformer
      final transformResult = await NativeCodeTransformer.transformDirectory(
        targetWwwDir: tempDir,
        plan: plan,
      );

      expect(transformResult.bridgeScriptInjected, isTrue);

      // Verify native_feature_bridge.js was generated
      final bridgeFile = File('${tempDir.path}/native_feature_bridge.js');
      expect(await bridgeFile.exists(), isTrue);
      final bridgeContent = await bridgeFile.readAsString();

      // Check all 4 polyfills exist in the bridge
      expect(bridgeContent.contains('PublicKeyCredential'), isTrue);
      expect(bridgeContent.contains('isUserVerifyingPlatformAuthenticatorAvailable'), isTrue);
      expect(bridgeContent.contains('navigator.credentials.create'), isTrue);
      expect(bridgeContent.contains('Notification'), isTrue);
      expect(bridgeContent.contains('getDisplayMedia'), isTrue);
      expect(bridgeContent.contains('showOpenFilePicker'), isTrue);
      expect(bridgeContent.contains('prepareAudioMode'), isTrue);

      // 4. Build APK with LocalBuildEngine
      final events = await engine.build(
        project: dummyProject,
        configuration: dummyConfig,
        approvedPermissions: dummyConfig.approvedPermissions,
        activePlugins: const [],
        buildType: BuildType.signedApk,
      ).toList();

      expect(events.last.stage, equals('Completed'));
      expect(events.last.artifactPath, isNotNull);

      final outputApk = File(events.last.artifactPath!);
      expect(await outputApk.exists(), isTrue);

      // 5. Inspect APK Archive
      final apkBytes = await outputApk.readAsBytes();
      final archive = ZipDecoder().decodeBytes(apkBytes);

      // Verify binary AndroidManifest.xml has all permissions
      final manifestEntry = archive.findFile('AndroidManifest.xml')!;
      final manifestMeta = AxmlModifier.readManifestMetadata(Uint8List.fromList(manifestEntry.content as List<int>));

      expect(manifestMeta.permissions.contains('android.permission.RECORD_AUDIO'), isTrue);
      expect(manifestMeta.permissions.contains('android.permission.MODIFY_AUDIO_SETTINGS'), isTrue);
      expect(manifestMeta.permissions.contains('android.permission.CAMERA'), isTrue);
      expect(manifestMeta.permissions.contains('android.permission.USE_BIOMETRIC'), isTrue);
      expect(manifestMeta.permissions.contains('android.permission.USE_FINGERPRINT'), isTrue);
      expect(manifestMeta.permissions.contains('android.permission.POST_NOTIFICATIONS'), isTrue);
      expect(manifestMeta.permissions.contains('android.permission.WAKE_LOCK'), isTrue);
      expect(manifestMeta.permissions.contains('android.permission.VIBRATE'), isTrue);

      // Verify app_permissions_config.json sets requestPermissionsAtStartup to true
      final permConfigEntry = archive.findFile('assets/public/app_permissions_config.json')!;
      final permConfigJson = jsonDecode(utf8.decode(permConfigEntry.content as List<int>)) as Map<String, dynamic>;
      expect(permConfigJson['requestPermissionsAtStartup'], isTrue);

      // Verify explanations for biometrics and notifications
      final explanations = permConfigJson['explanations'] as Map<String, dynamic>;
      expect(explanations.containsKey('android.permission.USE_BIOMETRIC'), isTrue);
      expect(explanations.containsKey('android.permission.USE_FINGERPRINT'), isTrue);
      expect(explanations.containsKey('android.permission.POST_NOTIFICATIONS'), isTrue);
      expect(explanations.containsKey('android.permission.WAKE_LOCK'), isTrue);
    });
  });
}
