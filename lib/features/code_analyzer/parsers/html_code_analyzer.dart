import '../domain/detected_api_finding.dart';

/// Deterministic parser and scanner for HTML files.
class HtmlCodeAnalyzer {
  static List<DetectedApiFinding> analyze(String relativePath, String content) {
    final findings = <DetectedApiFinding>[];
    final lines = content.split('\n');

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lineNum = i + 1;
      final trimmed = line.trim();
      final lower = line.toLowerCase();

      // Ignore commented lines
      if (trimmed.startsWith('<!--') && trimmed.endsWith('-->')) continue;

      final isFileInput = lower.contains('type="file"') || lower.contains("type='file'");

      // 1. Direct Camera capture input
      if (isFileInput && lower.contains('capture') && (lower.contains('image') || lower.contains('camera'))) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Camera',
            suggestedPermission: 'android.permission.CAMERA',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: '<input type="file" capture="camera">',
            codeSnippet: trimmed,
            explanation: 'HTML input specifies direct camera image capture.',
            confidence: 0.95,
          ),
        );
      }

      // 2. Gallery / Photo / Media File input (non-capture file input)
      if (isFileInput && !lower.contains('capture')) {
        if (lower.contains('image') || lower.contains('photo') || lower.contains('gallery') || lower.contains('video') || lower.contains('accept')) {
          findings.add(
            DetectedApiFinding(
              featureName: 'Storage / Gallery',
              suggestedPermission: 'android.permission.READ_MEDIA_IMAGES',
              sourceFile: relativePath,
              lineNumber: lineNum,
              apiEvidence: '<input type="file" accept="image/*">',
              codeSnippet: trimmed,
              explanation: 'HTML input allows selecting images and photos from device gallery.',
              confidence: 0.92,
            ),
          );
        }
      }

      // 3. Direct Audio / Microphone capture input
      if (isFileInput && lower.contains('capture') && (lower.contains('audio') || lower.contains('microphone') || lower.contains('mic'))) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Microphone',
            suggestedPermission: 'android.permission.RECORD_AUDIO',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: '<input type="file" capture="microphone">',
            codeSnippet: trimmed,
            explanation: 'HTML input specifies direct microphone audio recording.',
            confidence: 0.95,
          ),
        );
      }

      // 4. HTML buttons / elements invoking microphone, camera, or gallery
      if (lower.contains('id="mic') || lower.contains('id="audio') || lower.contains('id="record') ||
          lower.contains("id='mic") || lower.contains("id='audio") || lower.contains("id='record") ||
          lower.contains('onclick="startrecord') || lower.contains('onclick="startrec') || lower.contains('onclick="startlistening') ||
          lower.contains('class="mic') || lower.contains("class='mic")) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Microphone',
            suggestedPermission: 'android.permission.RECORD_AUDIO',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'HTML Microphone element / button',
            codeSnippet: trimmed,
            explanation: 'HTML element designed for microphone or voice interaction.',
            confidence: 0.90,
          ),
        );
      }

      if (lower.contains('id="camera') || lower.contains("id='camera") ||
          lower.contains('class="camera') || lower.contains("class='camera") ||
          lower.contains('onclick="takephoto') || lower.contains('onclick="startcamera') || lower.contains('onclick="opencamera')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Camera',
            suggestedPermission: 'android.permission.CAMERA',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'HTML Camera element / button',
            codeSnippet: trimmed,
            explanation: 'HTML element designed for camera capture or photo preview.',
            confidence: 0.90,
          ),
        );
      }

      // 5. Permissions Policy headers/tags
      if (line.contains('Permissions-Policy') && line.contains('geolocation')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Geolocation',
            suggestedPermission: 'android.permission.ACCESS_FINE_LOCATION',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'Permissions-Policy: geolocation',
            codeSnippet: trimmed,
            explanation: 'HTML defines Permissions-Policy requiring geolocation access.',
            confidence: 0.85,
          ),
        );
      }

      if (line.contains('Permissions-Policy') && line.contains('camera')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Camera',
            suggestedPermission: 'android.permission.CAMERA',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'Permissions-Policy: camera',
            codeSnippet: trimmed,
            explanation: 'HTML defines Permissions-Policy enabling camera hardware.',
            confidence: 0.85,
          ),
        );
      }

      if (line.contains('Permissions-Policy') && line.contains('microphone')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Microphone',
            suggestedPermission: 'android.permission.RECORD_AUDIO',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'Permissions-Policy: microphone',
            codeSnippet: trimmed,
            explanation: 'HTML defines Permissions-Policy enabling microphone recording.',
            confidence: 0.85,
          ),
        );
      }

      // 6. Biometric authentication UI triggers
      if (lower.contains('biometric') || lower.contains('fingerprint') || lower.contains('faceid') || lower.contains('touchid')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Biometrics',
            suggestedPermission: 'android.permission.USE_BIOMETRIC',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'HTML Biometric authentication element',
            codeSnippet: trimmed,
            explanation: 'HTML element designed for biometric or fingerprint login verification.',
            confidence: 0.90,
          ),
        );
        findings.add(
          DetectedApiFinding(
            featureName: 'Fingerprint Sensor',
            suggestedPermission: 'android.permission.USE_FINGERPRINT',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'HTML Biometric element (Android 6.0-8.1 fallback)',
            codeSnippet: trimmed,
            explanation: 'Hardware fingerprint sensor access for backward-compatible authentication.',
            confidence: 0.90,
          ),
        );
      }

      // 7. Notification UI triggers & inline Notification/Push scripts
      if (lower.contains('push-notif') ||
          lower.contains('notification') ||
          lower.contains('notify-btn') ||
          lower.contains('shownotification') ||
          lower.contains('pushmanager') ||
          lower.contains('serviceworker')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Notifications',
            suggestedPermission: 'android.permission.POST_NOTIFICATIONS',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: 'HTML Notification element',
            codeSnippet: trimmed,
            explanation: 'HTML element triggers push or local device notifications.',
            confidence: 0.90,
          ),
        );
      }

      // 8. Video Player / Brightness / Volume controls
      if (lower.contains('<video') ||
          lower.contains('video-js') ||
          lower.contains('plyr') ||
          lower.contains('brightness') ||
          lower.contains('volume-slider') ||
          lower.contains('volume-control')) {
        findings.add(
          DetectedApiFinding(
            featureName: 'Media Volume & Brightness',
            suggestedPermission: 'android.permission.MODIFY_AUDIO_SETTINGS',
            sourceFile: relativePath,
            lineNumber: lineNum,
            apiEvidence: lower.contains('<video')
                ? '<video> media player element'
                : 'Media brightness / volume control element',
            codeSnippet: trimmed,
            explanation: 'Video player or brightness/volume control detected; enables native volume and screen brightness slide gestures.',
            confidence: 0.96,
            isRuntimePermission: false,
          ),
        );
      }
    }

    return findings;
  }
}
