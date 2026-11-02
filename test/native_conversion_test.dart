import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_web_apkbuilder/models/project.dart';
import 'package:local_web_apkbuilder/features/native_conversion/domain/native_bridge_script.dart';
import 'package:local_web_apkbuilder/features/native_conversion/domain/native_code_transformer.dart';
import 'package:local_web_apkbuilder/features/native_conversion/domain/native_feature_analyzer.dart';
import 'package:local_web_apkbuilder/features/native_conversion/domain/native_feature_category.dart';

void main() {
  group('AI-Powered Native Conversion Engine Tests', () {
    late Directory tempDir;
    late Project dummyProject;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('native_conversion_test_');
      dummyProject = Project(
        id: 'test_project_native_1',
        name: 'Native Test App',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        sourcePath: tempDir.path,
        webRootPath: '',
        packageId: 'com.example.nativetest',
        versionName: '1.0.0',
        versionCode: 1,
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('1. Detects JavaScript Dialogs (alert, confirm, prompt)', () async {
      final jsFile = File('${tempDir.path}/dialogs.js');
      await jsFile.writeAsString('''
        function showNotice() {
          alert("Welcome to the app!");
        }
        function askConfirmation() {
          const proceed = confirm("Do you want to delete this item?");
        }
        function askInput() {
          const name = prompt("Enter your name:", "Guest");
        }
      ''');

      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: tempDir,
        project: dummyProject,
      );

      final dialogFindings = plan.findings.where((f) => f.category == NativeFeatureCategory.dialogs).toList();
      expect(dialogFindings.length, equals(3));
      expect(dialogFindings.any((f) => f.featureName == 'JavaScript Alert Dialog'), isTrue);
      expect(dialogFindings.any((f) => f.featureName == 'JavaScript Confirm Dialog'), isTrue);
      expect(dialogFindings.any((f) => f.featureName == 'JavaScript Input Prompt'), isTrue);
    });

    test('2. Detects Email Integration (mailto: links and JS open)', () async {
      final htmlFile = File('${tempDir.path}/contact.html');
      await htmlFile.writeAsString('''
        <!DOCTYPE html>
        <html>
          <body>
            <a href="mailto:support@example.com?subject=Help">Email Support</a>
          </body>
        </html>
      ''');

      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: tempDir,
        project: dummyProject,
      );

      final emailFindings = plan.findings.where((f) => f.category == NativeFeatureCategory.email).toList();
      expect(emailFindings.isNotEmpty, isTrue);
      expect(emailFindings.first.featureName, equals('Email Intent Integration'));
      expect(emailFindings.first.codeSnippet, contains('mailto:'));
      expect(emailFindings.first.recommendedNativeImplementation, contains('ACTION_SENDTO'));
    });

    test('3. Detects App Lifecycle & Back Navigation (window.close, exit buttons)', () async {
      final jsFile = File('${tempDir.path}/app_exit.js');
      await jsFile.writeAsString('''
        document.getElementById('quit-btn').addEventListener('click', () => {
          window.close();
        });
      ''');

      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: tempDir,
        project: dummyProject,
      );

      final lifecycleFindings = plan.findings.where((f) => f.category == NativeFeatureCategory.appLifecycle).toList();
      expect(lifecycleFindings.isNotEmpty, isTrue);
      expect(lifecycleFindings.any((f) => f.featureName == 'Application Exit & Lifecycle'), isTrue);
    });

    test('4. Detects External App & Link Integration (tel:, sms:, geo:)', () async {
      final htmlFile = File('${tempDir.path}/links.html');
      await htmlFile.writeAsString('''
        <div>
          <a href="tel:+1234567890">Call Us</a>
          <a href="sms:+1234567890?body=Hello">Send SMS</a>
          <a href="geo:37.7749,-122.4194">View Map</a>
        </div>
      ''');

      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: tempDir,
        project: dummyProject,
      );

      final linkFindings = plan.findings.where((f) => f.category == NativeFeatureCategory.externalLinks).toList();
      expect(linkFindings.length, greaterThanOrEqualTo(3));
      expect(linkFindings.any((f) => f.featureName == 'Phone Dialer Intent'), isTrue);
      expect(linkFindings.any((f) => f.featureName == 'SMS Messenger Intent'), isTrue);
      expect(linkFindings.any((f) => f.featureName == 'Map & Navigation Intent'), isTrue);
    });

    test('5. Detects File & Download Integration (input file, blob downloads)', () async {
      final htmlFile = File('${tempDir.path}/files.html');
      await htmlFile.writeAsString('''
        <input type="file" id="docPicker" accept="application/pdf" />
        <a href="blob:https://example.com/1234" download="report.pdf">Download Report</a>
      ''');

      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: tempDir,
        project: dummyProject,
      );

      final fileFindings = plan.findings.where((f) => f.category == NativeFeatureCategory.filesAndDownloads).toList();
      expect(fileFindings.isNotEmpty, isTrue);
      expect(fileFindings.any((f) => f.featureName == 'Native File Chooser & Photo Picker'), isTrue);
      expect(fileFindings.any((f) => f.featureName == 'Native File Download & Storage'), isTrue);
    });

    test('6. Detects Clipboard Integration (navigator.clipboard.writeText / readText)', () async {
      final jsFile = File('${tempDir.path}/clipboard.js');
      await jsFile.writeAsString('''
        async function copyCode(text) {
          await navigator.clipboard.writeText(text);
          const pasted = await navigator.clipboard.readText();
        }
      ''');

      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: tempDir,
        project: dummyProject,
      );

      final clipFindings = plan.findings.where((f) => f.category == NativeFeatureCategory.clipboard).toList();
      expect(clipFindings.length, equals(2));
      expect(clipFindings.any((f) => f.featureName == 'Native Clipboard Copy'), isTrue);
      expect(clipFindings.any((f) => f.featureName == 'Native Clipboard Paste'), isTrue);
    });

    test('7. Detects Web Share API (navigator.share)', () async {
      final jsFile = File('${tempDir.path}/share.js');
      await jsFile.writeAsString('''
        async function sharePost(title, url) {
          if (navigator.share) {
            await navigator.share({ title: title, url: url });
          }
        }
      ''');

      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: tempDir,
        project: dummyProject,
      );

      final shareFindings = plan.findings.where((f) => f.category == NativeFeatureCategory.share).toList();
      expect(shareFindings.isNotEmpty, isTrue);
      expect(shareFindings.first.featureName, equals('Android Native Share Sheet'));
      expect(shareFindings.first.recommendedNativeImplementation, contains('ACTION_SEND'));
    });

    test('8. Detects Camera & Media Integration (getUserMedia, recording, capture)', () async {
      final jsFile = File('${tempDir.path}/media.js');
      await jsFile.writeAsString('''
        async function startCapture() {
          const stream = await navigator.mediaDevices.getUserMedia({ video: true, audio: true });
          const recorder = new MediaRecorder(stream);
        }
      ''');

      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: tempDir,
        project: dummyProject,
      );

      final mediaFindings = plan.findings.where((f) => f.category == NativeFeatureCategory.cameraAndMedia).toList();
      expect(mediaFindings.isNotEmpty, isTrue);
      expect(mediaFindings.any((f) => f.featureName == 'Camera & Media Capture'), isTrue);
      expect(plan.requiredPermissions.contains('android.permission.CAMERA'), isTrue);
      expect(plan.requiredPermissions.contains('android.permission.RECORD_AUDIO'), isTrue);
    });

    test('9. Detects Device & Network Integration (vibrate, geolocation, orientation, wakelock)', () async {
      final jsFile = File('${tempDir.path}/sensors.js');
      await jsFile.writeAsString('''
        function triggerHaptic() {
          navigator.vibrate(200);
        }
        function locateUser() {
          navigator.geolocation.getCurrentPosition((pos) => {});
        }
        async function lockScreen() {
          const wakeLock = await navigator.wakeLock.request('screen');
        }
      ''');

      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: tempDir,
        project: dummyProject,
      );

      final deviceFindings = plan.findings.where((f) => f.category == NativeFeatureCategory.deviceAndNetwork).toList();
      expect(deviceFindings.length, greaterThanOrEqualTo(3));
      expect(deviceFindings.any((f) => f.featureName == 'Haptic Feedback & Vibration'), isTrue);
      expect(deviceFindings.any((f) => f.featureName == 'GPS & Geolocation'), isTrue);
      expect(deviceFindings.any((f) => f.featureName == 'Screen Wake Lock & Keep-Awake'), isTrue);
      expect(plan.requiredPermissions.contains('android.permission.VIBRATE'), isTrue);
      expect(plan.requiredPermissions.contains('android.permission.ACCESS_FINE_LOCATION'), isTrue);
      expect(plan.requiredPermissions.contains('android.permission.WAKE_LOCK'), isTrue);
    });

    test('10. Detects Online/Offline Network Status Listeners', () async {
      final jsFile = File('${tempDir.path}/network.js');
      await jsFile.writeAsString('''
        window.addEventListener('online', () => console.log('online'));
        window.addEventListener('offline', () => console.log('offline'));
      ''');

      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: tempDir,
        project: dummyProject,
      );

      final netFindings = plan.findings.where((f) => f.featureName == 'Network Status & Connectivity').toList();
      expect(netFindings.isNotEmpty, isTrue);
      expect(plan.requiredPermissions.contains('android.permission.ACCESS_NETWORK_STATE'), isTrue);
    });

    test('11. NativeCodeTransformer injects native_feature_bridge.js into target directory safely', () async {
      final wwwDir = Directory('${tempDir.path}/www');
      await wwwDir.create(recursive: true);

      final htmlFile = File('${wwwDir.path}/index.html');
      await htmlFile.writeAsString('''<!DOCTYPE html>
<html>
  <head>
    <title>My Web App</title>
  </head>
  <body>
    <h1>Hello World</h1>
  </body>
</html>''');

      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: wwwDir,
        project: dummyProject,
      );

      final result = await NativeCodeTransformer.transformDirectory(
        targetWwwDir: wwwDir,
        plan: plan,
      );

      expect(result.bridgeScriptInjected, isTrue);
      expect(result.filesModified, greaterThanOrEqualTo(1));

      // Verify native_feature_bridge.js was generated in target www
      final bridgeFile = File('${wwwDir.path}/${NativeBridgeScript.bridgeFileName}');
      expect(await bridgeFile.exists(), isTrue);

      final bridgeContent = await bridgeFile.readAsString();
      expect(bridgeContent.contains('AndroidBridge'), isTrue);
      expect(bridgeContent.contains('NativeApp'), isTrue);
      expect(bridgeContent.contains('navigator.clipboard.writeText'), isTrue);

      // Verify HTML file was updated with script tag in <head>
      final updatedHtml = await htmlFile.readAsString();
      expect(updatedHtml.contains('<script src="native_feature_bridge.js"></script>'), isTrue);

      // Verify script tag is placed after <head>
      expect(updatedHtml.indexOf('<head>') < updatedHtml.indexOf('<script src="native_feature_bridge.js"></script>'), isTrue);
    });

    test('12. Differentiates Camera Photo Capture vs Gallery Picker vs Live Camera Preview', () async {
      final htmlFile = File('${tempDir.path}/camera_test.html');
      await htmlFile.writeAsString('''
        <div>
          <!-- Take photo via camera capture -->
          <input type="file" id="cameraInput" accept="image/*" capture="camera" />
          <!-- Choose image from device gallery -->
          <input type="file" id="galleryInput" accept="image/*" />
        </div>
      ''');

      final jsFile = File('${tempDir.path}/stream_test.js');
      await jsFile.writeAsString('''
        // Live camera preview stream
        navigator.mediaDevices.getUserMedia({ video: true });
        // Live microphone audio recording
        navigator.mediaDevices.getUserMedia({ audio: true });
      ''');

      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: tempDir,
        project: dummyProject,
      );

      // Verify Camera Capture input
      final cameraCapture = plan.findings.where((f) => f.featureName.contains('Camera Photo Capture')).toList();
      expect(cameraCapture.isNotEmpty, isTrue);
      expect(cameraCapture.first.requiredPermissions.contains('android.permission.CAMERA'), isTrue);

      // Verify Gallery Picker input
      final galleryPicker = plan.findings.where((f) => f.featureName.contains('Native File Chooser & Photo Picker')).toList();
      expect(galleryPicker.isNotEmpty, isTrue);
      expect(galleryPicker.first.requiredPermissions.contains('android.permission.READ_MEDIA_IMAGES'), isTrue);

      // Verify Audio and Live Camera stream
      final audioStreams = plan.findings.where((f) => f.featureName.contains('Microphone')).toList();
      expect(audioStreams.isNotEmpty, isTrue);
      expect(audioStreams.first.requiredPermissions.contains('android.permission.RECORD_AUDIO'), isTrue);
    });

    test('13. NativeBridgeScript includes Back Button Dispatcher and getUserMedia Permission Wrapper', () {
      final script = NativeBridgeScript.generate();

      // Back navigation handling
      expect(script.contains('handleBackPress'), isTrue);
      expect(script.contains('CustomEvent(\'backbutton\''), isTrue);
      expect(script.contains('#exit-dialog'), isTrue);
      expect(script.contains('dialog[open]'), isTrue);

      // WebRTC getUserMedia permission retry wrapper
      expect(script.contains('handlePermissionDenied'), isTrue);
      expect(script.contains('NotAllowedError'), isTrue);

      // Centralized permission API
      expect(script.contains('checkPermission: function'), isTrue);
      expect(script.contains('requestPermission: function'), isTrue);
      expect(script.contains('onPermissionChanged: function'), isTrue);

      // WebAuthn, Notification, Screen Share, and File System polyfills
      expect(script.contains('PublicKeyCredential'), isTrue);
      expect(script.contains('Notification'), isTrue);
      expect(script.contains('getDisplayMedia'), isTrue);
      expect(script.contains('showOpenFilePicker'), isTrue);
    });

    test('14. Detects Biometrics and Push Notifications with complete Android permission sets', () async {
      final jsFile = File('${tempDir.path}/features.js');
      await jsFile.writeAsString('''
        // Biometric login
        async function loginWithBiometrics() {
          const auth = await BiometricAuth.verify({ reason: "Verify ID" });
        }

        // Push messaging
        async function setupPush() {
          await PushNotifications.requestPermissions();
          await PushNotifications.register();
        }
      ''');

      final plan = await NativeFeatureAnalyzer.analyzeProject(
        sourceDir: tempDir,
        project: dummyProject,
      );

      final bioFinding = plan.findings.firstWhere((f) => f.featureName.contains('Biometric'));
      expect(bioFinding.requiredPermissions.contains('android.permission.USE_BIOMETRIC'), isTrue);
      expect(bioFinding.requiredPermissions.contains('android.permission.USE_FINGERPRINT'), isTrue);
      expect(bioFinding.requiredPlugin, equals('@aparajita/capacitor-biometric-auth'));

      final pushFinding = plan.findings.firstWhere((f) => f.featureName.contains('Push & System Notifications'));
      expect(pushFinding.requiredPermissions.contains('android.permission.POST_NOTIFICATIONS'), isTrue);
      expect(pushFinding.requiredPermissions.contains('android.permission.WAKE_LOCK'), isTrue);
      expect(pushFinding.requiredPermissions.contains('android.permission.VIBRATE'), isTrue);
      expect(pushFinding.requiredPlugin, equals('@capacitor/push-notifications'));
    });
  });
}
