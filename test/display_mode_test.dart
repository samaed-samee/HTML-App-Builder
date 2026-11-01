import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_web_apkbuilder/core/database/app_database.dart';
import 'package:local_web_apkbuilder/core/filesystem/file_storage_service.dart';
import 'package:local_web_apkbuilder/features/build_engine/domain/local_build_engine.dart';
import 'package:local_web_apkbuilder/features/capacitor_generator/domain/capacitor_project_generator.dart';
import 'package:local_web_apkbuilder/features/customization/presentation/widgets/device_preview_mockup.dart';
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

  group('Display Mode & System Bars - Model & Serialization Tests', () {
    test('Default ProjectConfiguration sets default display mode and grey system bars', () {
      final config = ProjectConfiguration(
        id: 'cfg_1',
        projectId: 'p_1',
        appName: 'Test App',
        packageId: 'com.example.test',
        versionName: '1.0.0',
        versionCode: 1,
      );

      expect(config.displayMode, equals('default'));
      expect(config.showStatusBar, isTrue);
      expect(config.statusBarColor, equals('#212121'));
      expect(config.statusBarIconColor, equals('auto'));
      expect(config.showNavigationBar, isTrue);
      expect(config.navigationBarColor, equals('#212121'));
      expect(config.navigationBarIconColor, equals('auto'));
    });

    test('ProjectConfiguration serializes and restores custom display configuration', () {
      final config = ProjectConfiguration(
        id: 'cfg_2',
        projectId: 'p_2',
        appName: 'Custom App',
        packageId: 'com.example.custom',
        versionName: '2.1.0',
        versionCode: 4,
        displayMode: 'custom',
        showStatusBar: false,
        statusBarColor: '#000000',
        statusBarIconColor: 'light',
        showNavigationBar: true,
        navigationBarColor: '#0284C7',
        navigationBarIconColor: 'dark',
      );

      final map = config.toMap();
      expect(map['webview_settings_json'], isNotNull);

      final restored = ProjectConfiguration.fromMap(map);
      expect(restored.displayMode, equals('custom'));
      expect(restored.showStatusBar, isFalse);
      expect(restored.statusBarColor, equals('#000000'));
      expect(restored.statusBarIconColor, equals('light'));
      expect(restored.showNavigationBar, isTrue);
      expect(restored.navigationBarColor, equals('#0284C7'));
      expect(restored.navigationBarIconColor, equals('dark'));
    });

    test('ProjectConfiguration toDisplayConfigJson produces valid JSON map', () {
      final config = ProjectConfiguration(
        id: 'cfg_3',
        projectId: 'p_3',
        appName: 'Fullscreen App',
        packageId: 'com.example.fullscreen',
        versionName: '1.0.0',
        versionCode: 1,
        displayMode: 'fullscreen',
        statusBarColor: 'transparent',
      );

      final jsonMap = config.toDisplayConfigJson();
      expect(jsonMap['displayMode'], equals('fullscreen'));
      expect(jsonMap['statusBarColor'], equals('transparent'));
      expect(jsonMap['showStatusBar'], isTrue);
      expect(jsonMap['showNavigationBar'], isTrue);
    });
  });

  group('Capacitor Generator & Native Build Pipeline Tests', () {
    late Directory tempDir;
    AppDatabase? currentAppDb;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('display_mode_test_');
    });

    tearDown(() async {
      if (currentAppDb != null) {
        await currentAppDb!.close();
        currentAppDb = null;
      }
      try {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      } catch (_) {}
    });

    test('CapacitorProjectGenerator outputs app_display_config.json and native MainActivity', () async {
      final fileService = FileStorageService(baseDir: tempDir);
      final generator = CapacitorProjectGenerator(fileStorageService: fileService);

      final projectSourceDir = Directory('${tempDir.path}/web_src');
      await projectSourceDir.create(recursive: true);
      final indexHtml = File('${projectSourceDir.path}/index.html');
      await indexHtml.writeAsString('<!DOCTYPE html><html><body>Test</body></html>');

      final project = Project(
        id: 'proj_display',
        name: 'Display Project',
        description: 'Test display configuration generation',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        sourcePath: projectSourceDir.path,
        webRootPath: '',
        packageId: 'com.display.test',
        versionName: '1.0.0',
        versionCode: 1,
      );

      final config = ProjectConfiguration(
        id: 'cfg_proj_display',
        projectId: project.id,
        appName: project.name,
        packageId: project.packageId,
        versionName: project.versionName,
        versionCode: project.versionCode,
        displayMode: 'fullscreen',
        statusBarColor: '#808080',
        navigationBarColor: '#808080',
      );

      final result = await generator.generateProject(
        project: project,
        configuration: config,
        approvedPermissions: [],
        activePlugins: [],
      );

      // Verify app_display_config.json in www/
      final wwwConfig = File('${result.wwwDir.path}/app_display_config.json');
      expect(await wwwConfig.exists(), isTrue);
      final wwwJson = jsonDecode(await wwwConfig.readAsString()) as Map<String, dynamic>;
      expect(wwwJson['displayMode'], equals('fullscreen'));

      // Verify app_permissions_config.json in www/
      final wwwPermConfig = File('${result.wwwDir.path}/app_permissions_config.json');
      expect(await wwwPermConfig.exists(), isTrue);
      final wwwPermJson = jsonDecode(await wwwPermConfig.readAsString()) as Map<String, dynamic>;
      expect(wwwPermJson.containsKey('approvedPermissions'), isTrue);
      expect(wwwPermJson.containsKey('explanations'), isTrue);

      // Verify app_display_config.json in android/app/src/main/assets/public/
      final androidConfig = File('${result.androidDir.path}/app/src/main/assets/public/app_display_config.json');
      expect(await androidConfig.exists(), isTrue);
      final androidJson = jsonDecode(await androidConfig.readAsString()) as Map<String, dynamic>;
      expect(androidJson['displayMode'], equals('fullscreen'));

      // Verify MainActivity.java contains native system bar handler
      final mainActivity = File('${result.androidDir.path}/app/src/main/java/com/display/test/MainActivity.java');
      expect(await mainActivity.exists(), isTrue);
      final mainActivityCode = await mainActivity.readAsString();
      expect(mainActivityCode.contains('applyDisplaySettings'), isTrue);
      expect(mainActivityCode.contains('WindowInsetsControllerCompat'), isTrue);
      expect(mainActivityCode.contains('WindowCompat.setDecorFitsSystemWindows'), isTrue);
      expect(mainActivityCode.contains('BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE'), isTrue);
    });

    test('LocalBuildEngine embeds app_display_config.json into assembled APK archive', () async {
      final fileService = FileStorageService(baseDir: tempDir);
      final appDb = AppDatabase(fileStorageService: fileService);
      currentAppDb = appDb;
      final buildRepo = BuildHistoryRepository(appDatabase: appDb);
      final keystore = KeystoreService(
        fileStorageService: fileService,
        appDatabase: appDb,
      );
      final generator = CapacitorProjectGenerator(fileStorageService: fileService);
      final engine = LocalBuildEngine(
        fileStorageService: fileService,
        generator: generator,
        keystoreService: keystore,
        buildHistoryRepository: buildRepo,
      );

      final projectSourceDir = Directory('${tempDir.path}/web_src2');
      await projectSourceDir.create(recursive: true);
      final indexHtml = File('${projectSourceDir.path}/index.html');
      await indexHtml.writeAsString('<!DOCTYPE html><html><body><h1>Hello Display</h1></body></html>');

      final project = Project(
        id: 'proj_embed',
        name: 'Embed Project',
        description: 'Test apk embed config',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        sourcePath: projectSourceDir.path,
        webRootPath: '',
        packageId: 'com.embed.test',
        versionName: '1.0.0',
        versionCode: 1,
      );

      final config = ProjectConfiguration(
        id: 'cfg_proj_embed',
        projectId: project.id,
        appName: project.name,
        packageId: project.packageId,
        versionName: project.versionName,
        versionCode: project.versionCode,
        displayMode: 'custom',
        showStatusBar: false,
        showNavigationBar: true,
        statusBarColor: '#808080',
        navigationBarColor: '#0284C7',
      );

      final projectRepo = ProjectRepository(appDatabase: appDb);
      await projectRepo.insertProject(project, [], config);

      String? finalApkPath;
      await for (final event in engine.build(
        project: project,
        configuration: config,
        approvedPermissions: [],
        activePlugins: [],
        buildType: BuildType.debugApk,
      )) {
        if (event.artifactPath != null) {
          finalApkPath = event.artifactPath;
        }
      }

      expect(finalApkPath, isNotNull);
      final apkFile = File(finalApkPath!);
      expect(await apkFile.exists(), isTrue);

      // Inspect APK archive for assets/public/app_display_config.json
      final apkBytes = await apkFile.readAsBytes();
      final archive = ZipDecoder().decodeBytes(apkBytes);

      ArchiveFile? displayFile;
      for (final file in archive) {
        if (file.name == 'assets/public/app_display_config.json') {
          displayFile = file;
          break;
        }
      }

      expect(displayFile, isNotNull, reason: 'assets/public/app_display_config.json must be present in APK');
      final jsonContent = utf8.decode(displayFile!.content as List<int>);
      final parsed = jsonDecode(jsonContent) as Map<String, dynamic>;
      expect(parsed['displayMode'], equals('custom'));
      expect(parsed['showStatusBar'], isFalse);
      expect(parsed['showNavigationBar'], isTrue);
      expect(parsed['navigationBarColor'], equals('#0284C7'));
    });
  });

  group('Device Preview Mockup Widget Tests', () {
    testWidgets('DevicePreviewMockup renders in Default Mode with system bars and time', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DevicePreviewMockup(
              appName: 'Test App',
              displayMode: 'default',
              showStatusBar: true,
              statusBarColor: '#212121',
              statusBarIconColor: 'auto',
              showNavigationBar: true,
              navigationBarColor: '#212121',
              navigationBarIconColor: 'auto',
            ),
          ),
        ),
      );

      expect(find.text('Live Device Preview (DEFAULT)'), findsOneWidget);
      expect(find.text('09:41'), findsOneWidget);
      expect(find.byIcon(Icons.wifi), findsOneWidget);
      expect(find.byIcon(Icons.battery_full), findsOneWidget);
      expect(find.text('Default Mode'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back_ios_new), findsOneWidget);
    });

    testWidgets('DevicePreviewMockup renders in Fullscreen Mode without status or nav bars', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DevicePreviewMockup(
              appName: 'Fullscreen App',
              displayMode: 'fullscreen',
              showStatusBar: true,
              statusBarColor: '#212121',
              statusBarIconColor: 'auto',
              showNavigationBar: true,
              navigationBarColor: '#212121',
              navigationBarIconColor: 'auto',
            ),
          ),
        ),
      );

      expect(find.text('Live Device Preview (FULLSCREEN)'), findsOneWidget);
      expect(find.text('09:41'), findsNothing);
      expect(find.byIcon(Icons.arrow_back_ios_new), findsNothing);
      expect(find.text('Fullscreen Mode'), findsOneWidget);
      expect(find.text('Swipe edge for transient bars'), findsOneWidget);
      expect(find.text('Immersive Sticky Fullscreen (Zero Insets)'), findsOneWidget);
    });

    testWidgets('DevicePreviewMockup renders in Custom Mode with independent bars', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DevicePreviewMockup(
              appName: 'Custom App',
              displayMode: 'custom',
              showStatusBar: true,
              statusBarColor: '#0284C7',
              statusBarIconColor: 'light',
              showNavigationBar: false,
              navigationBarColor: '#808080',
              navigationBarIconColor: 'auto',
            ),
          ),
        ),
      );

      expect(find.text('Live Device Preview (CUSTOM)'), findsOneWidget);
      expect(find.text('09:41'), findsOneWidget); // Status bar is ON
      expect(find.byIcon(Icons.arrow_back_ios_new), findsNothing); // Nav bar is OFF
      expect(find.text('Status: ON\nNav: OFF'), findsOneWidget);
    });
  });
}
