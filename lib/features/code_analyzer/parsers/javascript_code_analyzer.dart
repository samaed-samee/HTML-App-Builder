import '../domain/detected_api_finding.dart';

/// Deterministic parser and static code scanner for JavaScript and TypeScript files.
///
/// Distinguishes Web APIs from Capacitor Native APIs and records precise line evidence.
class JavaScriptCodeAnalyzer {
  static List<DetectedApiFinding> analyze(String relativePath, String content) {
    final findings = <DetectedApiFinding>[];
    final lines = content.split('\n');

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lineNum = i + 1;
      final trimmed = line.trim();

      // Rule: Do not recommend permissions based on comments alone
      if (trimmed.startsWith('//') || trimmed.startsWith('/*') || trimmed.startsWith('*')) {
        continue;
      }

      // 1. Geolocation APIs
      if (line.contains('navigator.geolocation') ||
          line.contains('Geolocation.getCurrentPosition') ||
          line.contains('Geolocation.watchPosition')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Geolocation',
            suggestedPermission: 'android.permission.ACCESS_FINE_LOCATION',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'navigator.geolocation / Geolocation plugin',
            codeSnippet: trimmed,
            explanation: 'Location detection API call identified in source.',
            confidence: 0.98,
          ),
        );
        findings.add(
          DetectedApiFinding(
            featureName: 'Geolocation',
            suggestedPermission: 'android.permission.ACCESS_COARSE_LOCATION',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'navigator.geolocation coarse fallback',
            codeSnippet: trimmed,
            explanation: 'Coarse location permission required alongside fine location.',
            confidence: 0.98,
          ),
        );
      }

      // 2 & 3. Media Devices (Camera & Microphone / Audio)
      if (line.contains('getUserMedia')) {
        final lineLower = line.toLowerCase();
        bool hasAudio = lineLower.contains('audio') || lineLower.contains('mic');
        bool hasVideo = lineLower.contains('video') || lineLower.contains('camera');

        // If not specified on the same line, inspect multiline block until closing parenthesis
        if (!hasAudio && !hasVideo) {
          final blockEnd = (i + 10 < lines.length) ? i + 10 : lines.length;
          final callBlock = <String>[];
          for (int j = i; j < blockEnd; j++) {
            callBlock.add(lines[j]);
            if (lines[j].contains(')')) break;
          }
          final blockLower = callBlock.join('\n').toLowerCase();
          hasAudio = blockLower.contains('audio') || blockLower.contains('mic');
          hasVideo = blockLower.contains('video') || blockLower.contains('camera');
        }

        if (hasAudio || !hasVideo) {
          findings.add(
            DetectedApiFinding(
              featureName: 'Microphone',
              suggestedPermission: 'android.permission.RECORD_AUDIO',
              sourceFile: relativePath,
              lineNumber: lineNum,
              apiEvidence: 'getUserMedia(audio)',
              codeSnippet: trimmed,
              explanation: 'Audio recording or microphone input stream identified.',
              confidence: 0.95,
            ),
          );
          findings.add(
            DetectedApiFinding(
              featureName: 'Audio Settings',
              suggestedPermission: 'android.permission.MODIFY_AUDIO_SETTINGS',
              sourceFile: relativePath,
              lineNumber: lineNum,
              apiEvidence: 'getUserMedia(audio) routing',
              codeSnippet: trimmed,
              explanation: 'Microphone stream configuration requires audio routing permissions.',
              confidence: 0.95,
            ),
          );
        }

        if (hasVideo) {
          findings.add(
            DetectedApiFinding(
              featureName: 'Camera',
              suggestedPermission: 'android.permission.CAMERA',
              sourceFile: relativePath,
              lineNumber: lineNum,
              apiEvidence: 'getUserMedia(video)',
              codeSnippet: trimmed,
              explanation: 'Direct camera video/photo capture API detected.',
              confidence: 0.96,
            ),
          );
        }
      } else if (line.contains('Camera.getPhoto') ||
          line.contains('Camera.pickImages') ||
          line.contains('navigator.camera')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Camera',
            suggestedPermission: 'android.permission.CAMERA',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: line.contains('Camera.getPhoto') ? 'Camera.getPhoto()' : 'navigator.camera',
            codeSnippet: trimmed,
            explanation: 'Direct camera video/photo capture API detected.',
            confidence: 0.96,
          ),
        );
      } else if (line.contains('MediaRecorder') ||
          line.contains('AudioContext') ||
          line.contains('webkitAudioContext') ||
          line.contains('SpeechRecognition') ||
          line.contains('webkitSpeechRecognition')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Microphone',
            suggestedPermission: 'android.permission.RECORD_AUDIO',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: line.contains('SpeechRecognition')
                ? 'SpeechRecognition()'
                : (line.contains('MediaRecorder') ? 'new MediaRecorder()' : 'AudioContext'),
            codeSnippet: trimmed,
            explanation: 'Audio recording, speech recognition or microphone input stream identified.',
            confidence: 0.95,
          ),
        );
        findings.add(
          DetectedApiFinding(
            featureName: 'Audio Settings',
            suggestedPermission: 'android.permission.MODIFY_AUDIO_SETTINGS',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'AudioContext / MediaRecorder',
            codeSnippet: trimmed,
            explanation: 'Audio recording stream requires audio routing settings.',
            confidence: 0.95,
          ),
        );
      }

      // 4. Notifications & Push Messages
      final hasNotificationMatch = line.contains('Notification.requestPermission') ||
          line.contains('new Notification') ||
          line.contains('Notification.permission') ||
          line.contains('window.Notification') ||
          line.contains("'Notification' in") ||
          line.contains('"Notification" in') ||
          line.contains('typeof Notification') ||
          line.contains('webkitNotifications') ||
          line.contains('PushNotifications.') ||
          line.contains('LocalNotifications.') ||
          line.contains('showNotification(') ||
          line.contains('pushManager.') ||
          line.contains('PushManager') ||
          line.contains('navigator.serviceWorker');

      if (hasNotificationMatch) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Notifications',
            suggestedPermission: 'android.permission.POST_NOTIFICATIONS',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: line.contains('PushNotifications')
                ? 'PushNotifications API'
                : (line.contains('LocalNotifications')
                    ? 'LocalNotifications API'
                    : 'Web Notification API'),
            codeSnippet: trimmed,
            explanation: 'System push or local notification request detected.',
            confidence: 0.95,
            minAndroidApi: 33,
          ),
        );
        findings.add(
          DetectedApiFinding(
            featureName: 'Notifications Wake Lock',
            suggestedPermission: 'android.permission.WAKE_LOCK',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'Push Notification background receiver',
            codeSnippet: trimmed,
            explanation: 'Wakes device to process background push notifications.',
            confidence: 0.92,
            isRuntimePermission: false,
          ),
        );
      }

      // 5. Bluetooth
      if (line.contains('navigator.bluetooth') ||
          line.contains('BleClient.') ||
          line.contains('BluetoothLe.')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Bluetooth',
            suggestedPermission: 'android.permission.BLUETOOTH_SCAN',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'Web Bluetooth / BleClient API',
            codeSnippet: trimmed,
            explanation: 'Bluetooth LE scanning detected.',
            confidence: 0.92,
            minAndroidApi: 31,
          ),
        );
        findings.add(
          DetectedApiFinding(
            featureName: 'Bluetooth',
            suggestedPermission: 'android.permission.BLUETOOTH_CONNECT',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'Bluetooth connection API',
            codeSnippet: trimmed,
            explanation: 'Bluetooth connection management detected.',
            confidence: 0.92,
            minAndroidApi: 31,
          ),
        );
      }

      // 6. Filesystem & Storage
      if (line.contains('Filesystem.readFile') ||
          line.contains('Filesystem.writeFile') ||
          line.contains('showOpenFilePicker') ||
          line.contains('showSaveFilePicker')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Filesystem',
            suggestedPermission: 'android.permission.READ_EXTERNAL_STORAGE',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: line.contains('Filesystem.') ? 'Filesystem API' : 'File System Access API',
            codeSnippet: trimmed,
            explanation: 'Direct file read/write operations detected.',
            confidence: 0.90,
          ),
        );
      }

      // 7. Biometrics & Fingerprint
      final lowerLine = line.toLowerCase();
      final hasBiometricMatch = line.contains('BiometricAuth') ||
          line.contains('NativeBiometric') ||
          line.contains('FingerprintAuth') ||
          line.contains('CapacitorBiometricAuth') ||
          line.contains('navigator.credentials') ||
          line.contains('PublicKeyCredential') ||
          lowerLine.contains('biometric') ||
          lowerLine.contains('fingerprint');

      if (hasBiometricMatch) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Biometrics',
            suggestedPermission: 'android.permission.USE_BIOMETRIC',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'Biometric authentication API (Android 9+ / API 28+)',
            codeSnippet: trimmed,
            explanation: 'Modern fingerprint or biometric authentication requested in code.',
            confidence: 0.97,
            minAndroidApi: 28,
          ),
        );
        findings.add(
          DetectedApiFinding(
            featureName: 'Fingerprint Sensor',
            suggestedPermission: 'android.permission.USE_FINGERPRINT',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'Legacy Fingerprint hardware sensor (Android 6.0-8.1)',
            codeSnippet: trimmed,
            explanation: 'Hardware fingerprint sensor access for backward-compatible authentication.',
            confidence: 0.97,
            minAndroidApi: 23,
          ),
        );
      }

      // 8. Haptics / Vibration
      if (line.contains('navigator.vibrate') || line.contains('Haptics.vibrate')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Haptics',
            suggestedPermission: 'android.permission.VIBRATE',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'navigator.vibrate() / Haptics.vibrate()',
            codeSnippet: trimmed,
            explanation: 'Hardware vibration call detected.',
            confidence: 0.99,
            isRuntimePermission: false,
          ),
        );
      }

      // 9. Network Status
      if (line.contains('Network.getStatus') || line.contains('navigator.onLine')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Network',
            suggestedPermission: 'android.permission.ACCESS_NETWORK_STATE',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'Network.getStatus() / navigator.onLine',
            codeSnippet: trimmed,
            explanation: 'Network connectivity monitoring detected.',
            confidence: 0.95,
            isRuntimePermission: false,
          ),
        );
      }

      // 10. Media Volume, Screen Brightness & Video Player Gestures
      if (RegExp(r'\.\s*volume\b').hasMatch(line) ||
          line.contains('screenBrightness') ||
          line.contains('setBrightness') ||
          line.contains('setVolume') ||
          line.contains('HTMLMediaElement') ||
          line.contains("createElement('video')") ||
          line.contains('createElement("video")') ||
          line.contains('new Hls(') ||
          line.contains('requestFullscreen') ||
          line.contains('webkitRequestFullscreen')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Media Volume & Brightness',
            suggestedPermission: 'android.permission.MODIFY_AUDIO_SETTINGS',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: RegExp(r'\.\s*volume\b').hasMatch(line) || line.contains('setVolume')
                ? 'Media volume control'
                : (line.contains('Brightness') || line.contains('brightness')
                    ? 'Screen brightness control'
                    : 'HTML5 Video / Fullscreen player'),
            codeSnippet: trimmed,
            explanation: 'Video playback, volume, or brightness API detected; enables native Android volume & screen brightness slide gestures.',
            confidence: 0.96,
            isRuntimePermission: false,
          ),
        );
      }
    }

    return findings;
  }
}

