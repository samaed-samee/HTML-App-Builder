import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:local_web_apkbuilder/core/database/app_database.dart';
import 'package:local_web_apkbuilder/core/filesystem/file_storage_service.dart';
import 'package:local_web_apkbuilder/features/build_engine/domain/local_build_engine.dart';
import 'package:local_web_apkbuilder/features/capacitor_generator/domain/capacitor_project_generator.dart';
import 'package:local_web_apkbuilder/features/plugin_manager/domain/builtin_plugins.dart';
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

  test('LocalBuildEngine generates APK with valid binary AXML and custom icon PNGs', () async {
    final tempDir = await Directory.systemTemp.createTemp('icon_apk_test_');

    // Create a 512x512 custom test icon
    final testIconFile = File('${tempDir.path}/user_custom_icon.png');
    final testImg = img.Image(width: 512, height: 512);
    img.fill(testImg, color: img.ColorRgba8(255, 100, 0, 255)); // Bright Orange
    await testIconFile.writeAsBytes(img.encodePng(testImg));

    final sourceDir = Directory('${tempDir.path}/web');
    await sourceDir.create(recursive: true);
    await File('${sourceDir.path}/index.html').writeAsString('<h1>Custom Icon App</h1>');

    final project = Project(
      id: 'icon_test_101',
      name: 'Custom Icon Test App',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      sourcePath: sourceDir.path,
      webRootPath: '',
      packageId: 'com.test.customicon',
      versionName: '1.0.0',
      versionCode: 1,
    );

    final config = ProjectConfiguration(
      id: 'cfg_icon_test_101',
      projectId: 'icon_test_101',
      appName: 'Custom Icon Test App',
      packageId: 'com.test.customicon',
      versionName: '1.0.0',
      versionCode: 1,
      appIconPath: testIconFile.path,
    );

    final storageService = FileStorageService(baseDir: tempDir);
    final appDb = AppDatabase(fileStorageService: storageService);
    final projectRepo = ProjectRepository(appDatabase: appDb, fileStorageService: storageService);
    await projectRepo.insertProject(project, [], config);

    final engine = LocalBuildEngine(
      generator: CapacitorProjectGenerator(fileStorageService: storageService),
      keystoreService: KeystoreService(
        fileStorageService: storageService,
        appDatabase: appDb,
      ),
      buildHistoryRepository: BuildHistoryRepository(appDatabase: appDb),
      fileStorageService: storageService,
    );

    final events = await engine.build(
      project: project,
      configuration: config,
      approvedPermissions: ['android.permission.INTERNET'],
      activePlugins: BuiltinPlugins.list,
      buildType: BuildType.signedApk,
    ).toList();

    expect(events.last.stage, equals('Completed'));
    final apkPath = events.last.artifactPath!;
    final apkBytes = await File(apkPath).readAsBytes();
    final archive = ZipDecoder().decodeBytes(apkBytes);

    // 1. Check adaptive launcher XMLs in output APK
    final anyDpiXml = archive.findFile('res/mipmap-anydpi-v26/ic_launcher.xml');
    expect(anyDpiXml, isNotNull, reason: 'res/mipmap-anydpi-v26/ic_launcher.xml must exist');
    final xmlContent = anyDpiXml!.content as List<int>;
    final isBinaryXml = xmlContent.length >= 2 && xmlContent[0] == 0x03 && xmlContent[1] == 0x00;
    expect(isBinaryXml, isTrue, reason: 'ic_launcher.xml in APK MUST be compiled binary AXML, not plain text!');

    final roundXml = archive.findFile('res/mipmap-anydpi-v26/ic_launcher_round.xml');
    expect(roundXml, isNotNull, reason: 'res/mipmap-anydpi-v26/ic_launcher_round.xml must exist');
    final roundXmlContent = roundXml!.content as List<int>;
    final isRoundBinaryXml = roundXmlContent.length >= 2 && roundXmlContent[0] == 0x03 && roundXmlContent[1] == 0x00;
    expect(isRoundBinaryXml, isTrue, reason: 'ic_launcher_round.xml in APK MUST be compiled binary AXML!');

    // 2. Check foreground icon
    final fgEntry = archive.findFile('res/mipmap-xxhdpi-v4/ic_launcher_foreground.png');
    expect(fgEntry, isNotNull, reason: 'ic_launcher_foreground.png must exist in xxhdpi');
    final fgBytes = Uint8List.fromList(fgEntry!.content as List<int>);
    final decodedFg = img.decodePng(fgBytes)!;
    expect(decodedFg.width, equals(324));
    // Verify that custom orange color is in the center
    final centerPixel = decodedFg.getPixel(162, 162);
    expect(centerPixel.r, equals(255));
    expect(centerPixel.g, equals(100));

    // 3. Check background icon
    final bgEntry = archive.findFile('res/mipmap-xxhdpi-v4/ic_launcher_background.png');
    expect(bgEntry, isNotNull, reason: 'ic_launcher_background.png must exist in xxhdpi');
    final bgBytes = Uint8List.fromList(bgEntry!.content as List<int>);
    final decodedBg = img.decodePng(bgBytes)!;
    expect(decodedBg.width, equals(324));

    // 4. Check legacy square & round icons
    final legacyEntry = archive.findFile('res/mipmap-xxhdpi-v4/ic_launcher.png');
    expect(legacyEntry, isNotNull);
    final legacyBytes = Uint8List.fromList(legacyEntry!.content as List<int>);
    final decodedLegacy = img.decodePng(legacyBytes)!;
    expect(decodedLegacy.width, equals(144));

    final legacyRoundEntry = archive.findFile('res/mipmap-xxhdpi-v4/ic_launcher_round.png');
    expect(legacyRoundEntry, isNotNull);
    final legacyRoundBytes = Uint8List.fromList(legacyRoundEntry!.content as List<int>);
    final decodedLegacyRound = img.decodePng(legacyRoundBytes)!;
    expect(decodedLegacyRound.width, equals(144));
  });
}
