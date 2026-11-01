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
import 'package:local_web_apkbuilder/features/code_analyzer/parsers/javascript_code_analyzer.dart';
import 'package:local_web_apkbuilder/features/native_conversion/domain/native_bridge_script.dart';
import 'package:local_web_apkbuilder/features/native_conversion/domain/native_feature_analyzer.dart';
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

  group('Native Permissions, Camera, Microphone & Back Navigation Integration Suite', () {
    late Directory tempDir;
    late FileStorageService storageService;
    late AppDatabase appDb;
    late ProjectRepository projectRepo;
    late BuildHistoryRepository buildRepo;
    late LocalBuildEngine engine;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('native_perm_integration_test_');
      storageService = FileStorageService(baseDir: tempDir);
      appDb = AppDatabase(fileStorageService: storageService);
      projectRepo = ProjectRepository(appDatabase: appDb, fileStorageService: storageService);
      buildRepo = BuildHistoryRepository(appDatabase: appDb);
      engine = LocalBuildEngine(
        fileStorageService: storageService,
        generator: CapacitorProjectGenerator(fileStorageService: storageService),
        keystoreService: KeystoreService(fileStorageService: storageService),
        buildHistoryRepository: buildRepo,
      );
    });

    tearDown(() async {
      await appDb.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Verifies clean 2-page HTML project with Mic, Camera Preview, Take Photo, Gallery, and Custom Exit Dialog', () async {
      final sourceDir = Directory('${tempDir.path}/media_rich_web_app');
      await sourceDir.create(recursive: true);

      // Create rich index.html covering all required capabilities (Page 1)
      final indexHtml = File('${sourceDir.path}/index.html');
      await indexHtml.writeAsString('''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>Media & Permissions Pro Test App</title>
</head>
<body>
  <h1>Media & Permissions App - Page 1</h1>

  <!-- Navigation to Page 2 -->
  <a id="navPage2Link" href="page2.html">Go to Page 2</a>

  <!-- 1. Live Camera Preview (WebRTC getUserMedia) -->
  <video id="cameraPreview" autoplay playsinline style="width: 300px; height: 200px;"></video>
  <button id="startCameraBtn" onclick="startCamera()">Start Live Camera</button>

  <!-- 2. Live Microphone Audio Recording (Web Audio API Analysis) -->
  <button id="startMicBtn" onclick="startMicrophone()">Start Microphone</button>
  <p id="micStatus">Mic idle</p>
  <div id="audioMeter">Level: 0%</div>

  <!-- 3. Take Photo (Direct Camera Intent MediaStore.ACTION_IMAGE_CAPTURE) -->
  <label for="takePhotoInput">Take Photo:</label>
  <input type="file" id="takePhotoInput" accept="image/*" capture="camera" />

  <!-- 4. Select Existing Image (Gallery / Photo Picker) -->
  <label for="galleryInput">Select Image from Gallery:</label>
  <input type="file" id="galleryInput" accept="image/*" />

  <!-- 5. Custom HTML Exit Confirmation Dialog (Cancel and Exit buttons) -->
  <div id="exit-dialog" class="exit-modal" style="display: none;">
    <div class="dialog-card">
      <p>Do you want to exit the application?</p>
      <button id="cancelExitBtn" class="cancel" onclick="dismissExitDialog()">Cancel</button>
      <button id="confirmExitBtn" class="exit" onclick="confirmExitApp()">Exit</button>
    </div>
  </div>

  <script>
    let activeStream = null;

    async function startCamera() {
      try {
        const stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'user' } });
        document.getElementById('cameraPreview').srcObject = stream;
      } catch (err) {
        console.warn('Camera error:', err);
      }
    }

    async function startMicrophone() {
      try {
        const stream = await navigator.mediaDevices.getUserMedia({ audio: true });
        activeStream = stream;
        document.getElementById('micStatus').innerText = 'Recording voice...';
        
        // Web Audio API Verification
        const audioCtx = new (window.AudioContext || window.webkitAudioContext)();
        const source = audioCtx.createMediaStreamSource(stream);
        const analyser = audioCtx.createAnalyser();
        analyser.fftSize = 256;
        source.connect(analyser);
        document.getElementById('audioMeter').innerText = 'Level: active';
      } catch (err) {
        document.getElementById('micStatus').innerText = 'Mic denied: ' + err.name;
      }
    }

    function dismissExitDialog() {
      if (window.NativeApp && typeof window.NativeApp.cancelExit === 'function') {
        window.NativeApp.cancelExit();
      } else {
        document.getElementById('exit-dialog').style.display = 'none';
      }
    }

    function confirmExitApp() {
      if (window.NativeApp && typeof window.NativeApp.confirmExit === 'function') {
        window.NativeApp.confirmExit();
      } else {
        window.close();
      }
    }

    // Register back button listener to trigger custom HTML exit confirmation
    document.addEventListener('backbutton', function(e) {
      e.preventDefault();
      document.getElementById('exit-dialog').style.display = 'block';
    });
  </script>
</body>
</html>''');

      // Create Page 2 for History Navigation testing
      final page2Html = File('${sourceDir.path}/page2.html');
      await page2Html.writeAsString('''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>Page 2 - Details</title>
</head>
<body>
  <h1>Page 2 Content</h1>
  <a id="backHomeLink" href="index.html">Back to Home</a>
</body>
</html>''');

      final project = Project(
        id: 'proj_media_rich_1',
        name: 'Media Rich App',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        sourcePath: sourceDir.path,
        webRootPath: '',
        packageId: 'com.localbuilder.mediarich',
        versionName: '1.2.0',
        versionCode: 12,
      );

      final config = ProjectConfiguration(
        id: 'cfg_media_rich_1',
        projectId: project.id,
        appName: project.name,
        packageId: project.packageId,
        versionName: project.versionName,
        versionCode: project.versionCode,
        approvedPermissions: [
          'android.permission.INTERNET',
          'android.permission.RECORD_AUDIO',
          'android.permission.CAMERA',
        ],
        useNativeExitDialog: false,
        preserveHtmlExitDialog: true,
        enableHistoryNavigation: true,
      );

      await projectRepo.insertProject(project, [], config);

      // 1. Analyze Project Features
      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: sourceDir,
        project: project,
      );

      // Verify Take Photo detected as Camera Capture
      final photoCaptures = plan.findings.where((f) => f.featureName.contains('Camera Photo Capture')).toList();
      expect(photoCaptures.isNotEmpty, isTrue);
      expect(photoCaptures.first.requiredPermissions.contains('android.permission.CAMERA'), isTrue);

      // Verify Gallery Picker detected separately
      final galleryPickers = plan.findings.where((f) => f.featureName.contains('Native File Chooser & Photo Picker')).toList();
      expect(galleryPickers.isNotEmpty, isTrue);

      // Verify Live Camera Preview detected as Camera stream
      final cameraStreams = plan.findings.where((f) => f.featureName.contains('Camera') && !f.featureName.contains('Photo Capture')).toList();
      expect(cameraStreams.isNotEmpty, isTrue);

      // Verify Microphone stream detected
      final micStreams = plan.findings.where((f) => f.featureName.contains('Microphone')).toList();
      expect(micStreams.isNotEmpty, isTrue);
      expect(micStreams.first.requiredPermissions.contains('android.permission.RECORD_AUDIO'), isTrue);

      // 2. Build APK via LocalBuildEngine
      final events = await engine.build(
        project: project,
        configuration: config,
        approvedPermissions: config.approvedPermissions,
        activePlugins: BuiltinPlugins.list,
        buildType: BuildType.debugApk,
      ).toList();

      if (events.last.stage != 'Completed') {
        fail('Build failed: ${events.map((e) => e.toString()).join("\n")} | Validation errors: ${events.last.validationReport?.errors}');
      }
      expect(events.last.artifactPath, isNotNull);

      final outputApk = File(events.last.artifactPath!);
      expect(await outputApk.exists(), isTrue);

      // 3. Inspect generated APK archive contents
      final apkBytes = await outputApk.readAsBytes();
      final archive = ZipDecoder().decodeBytes(apkBytes);

      // Verify AndroidManifest.xml has RECORD_AUDIO and CAMERA permissions
      final manifestEntry = archive.findFile('AndroidManifest.xml')!;
      final manifestMeta = AxmlModifier.readManifestMetadata(Uint8List.fromList(manifestEntry.content as List<int>));
      expect(manifestMeta.permissions.contains('android.permission.RECORD_AUDIO'), isTrue);
      expect(manifestMeta.permissions.contains('android.permission.CAMERA'), isTrue);

      // Verify app_permissions_config.json is packaged into assets/public/
      final permConfigEntry = archive.findFile('assets/public/app_permissions_config.json');
      expect(permConfigEntry, isNotNull);
      final permConfigJson = jsonDecode(utf8.decode(permConfigEntry!.content as List<int>)) as Map<String, dynamic>;
      expect(permConfigJson['requiresOnboarding'], isFalse);
      expect(permConfigJson['requestPermissionsAtStartup'], isFalse);
      expect(permConfigJson['requestPermissionsOnFeature'], isTrue);
      expect((permConfigJson['approvedPermissions'] as List).contains('android.permission.RECORD_AUDIO'), isTrue);
      expect((permConfigJson['approvedPermissions'] as List).contains('android.permission.CAMERA'), isTrue);

      // Verify app_display_config.json has exit & back behavior settings
      final displayEntry = archive.findFile('assets/public/app_display_config.json');
      expect(displayEntry, isNotNull);
      final displayJson = jsonDecode(utf8.decode(displayEntry!.content as List<int>)) as Map<String, dynamic>;
      expect(displayJson['useNativeExitDialog'], isFalse); // Native exit dialog OFF by default
      expect(displayJson['preserveHtmlExitDialog'], isTrue); // HTML exit dialog ON by default
      expect(displayJson['enableHistoryNavigation'], isTrue); // History navigation ON by default

      // Verify native_feature_bridge.js is bundled with Back Navigation, getUserMedia wrapper & Diagnostics
      final bridgeEntry = archive.findFile('assets/public/native_feature_bridge.js');
      expect(bridgeEntry, isNotNull);
      final bridgeJs = utf8.decode(bridgeEntry!.content as List<int>);
      expect(bridgeJs.contains('handleBackPress'), isTrue);
      expect(bridgeJs.contains('CustomEvent(\'appexitrequest\''), isTrue);
      expect(bridgeJs.contains('CustomEvent(\'backbutton\''), isTrue);
      expect(bridgeJs.contains('cancelExit'), isTrue);
      expect(bridgeJs.contains('confirmExit'), isTrue);
      expect(bridgeJs.contains('diagState'), isTrue);
      expect(bridgeJs.contains('app-exit-modal'), isTrue);
      expect(bridgeJs.contains('fallbackConstraints = { audio: true }'), isTrue);
    });

    test('TEST A & TEST C: WebRTC Microphone Stream & Fallback Sanitization', () {
      final bridgeScript = NativeBridgeScript.generate();
      expect(bridgeScript.contains('navigator.mediaDevices.getUserMedia = async function'), isTrue);
      expect(bridgeScript.contains('diagState.mic.streamResult'), isTrue);
      expect(bridgeScript.contains('fallbackConstraints = { audio: true }'), isTrue);
      expect(bridgeScript.contains('window.handleHardwareBackButton'), isTrue);
    });

    test('TEST B: Denied Microphone triggers permission retry flow without silent failure', () {
      final bridgeScript = NativeBridgeScript.generate();
      expect(bridgeScript.contains('handlePermissionDenied'), isTrue);
      expect(bridgeScript.contains('window.AndroidBridge.handlePermissionDenied'), isTrue);
      expect(bridgeScript.contains('NotAllowedError'), isTrue);
    });

    test('TEST D & TEST E: Distinguish Live Camera (WebRTC) vs Take Photo vs Gallery', () {
      final bridgeScript = NativeBridgeScript.generate();
      expect(bridgeScript.contains('setCaptureMode'), isTrue);
      expect(bridgeScript.contains('source-camera-btn'), isTrue);
      expect(bridgeScript.contains('camera-capture-input'), isTrue);
      // Ensures getUserMedia does NOT redirect to file chooser
      expect(bridgeScript.contains('_origGetUserMedia(sanitized)'), isTrue);
    });

    test('TEST F & TEST G: Controlled Asynchronous Exit Handshake (Cancel vs Confirm)', () {
      final bridgeScript = NativeBridgeScript.generate();
      // Handshake methods exist
      expect(bridgeScript.contains('cancelExit()'), isTrue);
      expect(bridgeScript.contains('confirmExit()'), isTrue);
      expect(bridgeScript.contains('onHtmlExitHandshakeStarted'), isTrue);
      // Handshake events dispatched
      expect(bridgeScript.contains('appexitcancelled'), isTrue);
      expect(bridgeScript.contains('HANDSHAKE_STARTED'), isTrue);
    });

    test('TEST H & TEST I: History Navigation and Native Exit Dialog Options', () {
      // Configuration with History Navigation and no Native Dialog
      final config = ProjectConfiguration(
        id: 'cfg_history',
        projectId: 'p_history',
        appName: 'History App',
        packageId: 'com.history.app',
        versionName: '1.0.0',
        versionCode: 1,
        enableHistoryNavigation: true,
        useNativeExitDialog: false,
        preserveHtmlExitDialog: true,
      );

      final displayJson = config.toDisplayConfigJson();
      expect(displayJson['enableHistoryNavigation'], isTrue);
      expect(displayJson['useNativeExitDialog'], isFalse);
      expect(displayJson['preserveHtmlExitDialog'], isTrue);
    });

    test('TEST J: Multiline getUserMedia with audio options detects RECORD_AUDIO and MODIFY_AUDIO_SETTINGS', () {
      const multilineJs = '''
      async function toggleMyMicrophone() {
        localAudioStream = await navigator.mediaDevices.getUserMedia({
          audio: {
            echoCancellation: true,
            noiseSuppression: true,
            autoGainControl: true
          },
          video: false
        });
      }
      ''';

      final findings = JavaScriptCodeAnalyzer.analyze(
        'app.js',
        multilineJs,
      );

      final audioFindings = findings.where((f) => f.suggestedPermission == 'android.permission.RECORD_AUDIO').toList();
      expect(audioFindings.isNotEmpty, isTrue);
      final audioRouting = findings.where((f) => f.suggestedPermission == 'android.permission.MODIFY_AUDIO_SETTINGS').toList();
      expect(audioRouting.isNotEmpty, isTrue);
    });

    test('TEST K: NativeBridgeScript provides ensurePermission and proactive permission checks', () {
      final bridgeScript = NativeBridgeScript.generate();
      expect(bridgeScript.contains('window.NativeApp.ensurePermission'), isTrue);
      expect(bridgeScript.contains('window.NativeApp.onPermissionChanged'), isTrue);
      expect(bridgeScript.contains("ensurePermission('microphone')"), isTrue);
    });
  });
}
