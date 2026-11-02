import 'package:flutter_test/flutter_test.dart';
import 'package:local_web_apkbuilder/features/code_analyzer/parsers/html_code_analyzer.dart';
import 'package:local_web_apkbuilder/features/code_analyzer/parsers/javascript_code_analyzer.dart';

void main() {
  group('Deterministic Code Analyzer Tests', () {
    test('JavaScript analyzer distinguishes camera from microphone', () {
      final lines = [
        '// Setup media streams',
        'async function startCamera() {',
        '  const videoStream = await navigator.mediaDevices.getUserMedia({ video: true });',
        '}',
        'async function startMic() {',
        '  const audioStream = await navigator.mediaDevices.getUserMedia({ audio: true });',
        '  const recorder = new MediaRecorder(audioStream);',
        '}',
      ];
      final jsCode = lines.join('\n');

      final findings = JavaScriptCodeAnalyzer.analyze('app.js', jsCode);
      final cameraFindings = findings.where((f) => f.suggestedPermission == 'android.permission.CAMERA').toList();
      final micFindings = findings.where((f) => f.suggestedPermission == 'android.permission.RECORD_AUDIO').toList();

      expect(cameraFindings.isNotEmpty, isTrue);
      expect(cameraFindings.first.lineNumber, equals(3));

      expect(micFindings.isNotEmpty, isTrue);
      expect(micFindings.first.lineNumber, equals(6));
    });

    test('JavaScript analyzer detects Geolocation and LocalNotifications with line evidence', () {
      final lines = [
        '// Setup',
        'function findUser() {',
        '  navigator.geolocation.getCurrentPosition((pos) => {',
        '    console.log(pos.coords.latitude);',
        '  });',
        '}',
        'function notifyUser() {',
        '  Notification.requestPermission();',
        '}',
      ];
      final jsCode = lines.join('\n');

      final findings = JavaScriptCodeAnalyzer.analyze('main.js', jsCode);

      final geoFindings = findings.where((f) => f.featureName == 'Geolocation').toList();
      expect(geoFindings.isNotEmpty, isTrue);
      expect(geoFindings.first.lineNumber, equals(3));
      expect(geoFindings.any((f) => f.suggestedPermission == 'android.permission.ACCESS_FINE_LOCATION'), isTrue);

      final notifFindings = findings.where((f) => f.featureName == 'Notifications').toList();
      expect(notifFindings.isNotEmpty, isTrue);
      expect(notifFindings.first.suggestedPermission, equals('android.permission.POST_NOTIFICATIONS'));
      expect(notifFindings.first.lineNumber, equals(8));
    });

    test('HTML analyzer detects direct camera capture input', () {
      final lines = [
        '<!DOCTYPE html>',
        '<html>',
        '<body>',
        '  <input type="file" accept="image/*" capture="camera">',
        '</body>',
        '</html>',
      ];
      final htmlCode = lines.join('\n');

      final findings = HtmlCodeAnalyzer.analyze('index.html', htmlCode);
      expect(findings.length, equals(1));
      expect(findings.first.suggestedPermission, equals('android.permission.CAMERA'));
      expect(findings.first.lineNumber, equals(4));
    });

    test('Code analyzer ignores commented-out APIs', () {
      const jsCode = '''
        // navigator.geolocation.getCurrentPosition();
        /* navigator.mediaDevices.getUserMedia({ video: true }); */
      ''';

      final findings = JavaScriptCodeAnalyzer.analyze('commented.js', jsCode);
      expect(findings.isEmpty, isTrue);
    });

    test('JavaScript analyzer detects Biometrics and Fingerprint with dual permissions', () {
      const jsCode = '''
        async function authenticate() {
          const result = await BiometricAuth.verify({ reason: "Confirm payment" });
          console.log(result);
        }
      ''';

      final findings = JavaScriptCodeAnalyzer.analyze('auth.js', jsCode);
      expect(findings.any((f) => f.suggestedPermission == 'android.permission.USE_BIOMETRIC'), isTrue);
      expect(findings.any((f) => f.suggestedPermission == 'android.permission.USE_FINGERPRINT'), isTrue);
    });

    test('JavaScript analyzer detects Push Notifications and Wake Lock', () {
      const jsCode = '''
        PushNotifications.requestPermissions().then(result => {
          PushNotifications.register();
        });
      ''';

      final findings = JavaScriptCodeAnalyzer.analyze('push.js', jsCode);
      expect(findings.any((f) => f.suggestedPermission == 'android.permission.POST_NOTIFICATIONS'), isTrue);
      expect(findings.any((f) => f.suggestedPermission == 'android.permission.WAKE_LOCK'), isTrue);
    });
  });
}
