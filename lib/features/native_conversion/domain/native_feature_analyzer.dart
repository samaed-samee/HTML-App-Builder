import 'dart:io';
import 'package:path/path.dart' as p;
import '../../../models/project.dart';
import 'native_conversion_plan.dart';
import 'native_feature_category.dart';
import 'native_feature_finding.dart';

/// Analyzes imported HTML, JavaScript, TypeScript, and CSS files
/// to detect browser APIs and user interactions that can be converted to native Android features.
class NativeFeatureAnalyzer {
  /// Scans the project source directory and generates a comprehensive conversion plan.
  static Future<NativeConversionPlan> analyzeProject({
    required Directory sourceDir,
    required Project project,
  }) async {
    final findings = <NativeFeatureFinding>[];
    if (!await sourceDir.exists()) {
      return NativeConversionPlan(
        projectId: project.id,
        findings: const [],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
    }

    final entities = await sourceDir.list(recursive: true, followLinks: false).toList();

    for (final entity in entities) {
      if (entity is! File) continue;

      final relPath = p.relative(entity.path, from: sourceDir.path).replaceAll('\\', '/');
      final ext = p.extension(entity.path).toLowerCase();

      // Only scan relevant web source files (skip injected bridge)
      final baseName = p.basename(entity.path).toLowerCase();
      if (baseName == 'native_feature_bridge.js') continue;

      if (ext != '.html' && ext != '.htm' && ext != '.js' && ext != '.ts' && ext != '.mjs' && ext != '.json') {
        continue;
      }

      try {
        final content = await entity.readAsString();
        final fileFindings = _analyzeFile(relPath, ext, content);
        findings.addAll(fileFindings);
      } catch (_) {
        // Skip unreadable / binary files gracefully
      }
    }

    return NativeConversionPlan(
      projectId: project.id,
      findings: findings,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  static List<NativeFeatureFinding> _analyzeFile(String relPath, String ext, String content) {
    final findings = <NativeFeatureFinding>[];
    final lines = content.split('\n');

    for (int i = 0; i < lines.length; i++) {
      final lineNum = i + 1;
      final line = lines[i];
      final trimmed = line.trim();
      final lower = line.toLowerCase();

      // Skip commented-out lines
      if (trimmed.startsWith('//') || trimmed.startsWith('/*') || trimmed.startsWith('*') ||
          (trimmed.startsWith('<!--') && trimmed.endsWith('-->'))) {
        continue;
      }

      // ==========================================
      // A. JAVASCRIPT DIALOGS (alert, confirm, prompt)
      // ==========================================
      if (line.contains('alert(') || line.contains('window.alert(')) {
        findings.add(
          NativeFeatureFinding(
            id: 'dialog_alert_${relPath}_$lineNum',
            featureName: 'JavaScript Alert Dialog',
            category: NativeFeatureCategory.dialogs,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'Blocking browser window.alert() dialog.',
            recommendedNativeImplementation: 'Capacitor Dialog / Native Android AlertDialog with asynchronous promise.',
            requiredPlugin: '@capacitor/dialog',
            confidence: 0.98,
            explanation: 'Converts blocking browser alert to responsive native Android dialog.',
          ),
        );
      }

      if (line.contains('confirm(') || line.contains('window.confirm(')) {
        findings.add(
          NativeFeatureFinding(
            id: 'dialog_confirm_${relPath}_$lineNum',
            featureName: 'JavaScript Confirm Dialog',
            category: NativeFeatureCategory.dialogs,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'Blocking browser window.confirm() dialog.',
            recommendedNativeImplementation: 'Native Android 2-button Confirmation Dialog with boolean response.',
            requiredPlugin: '@capacitor/dialog',
            confidence: 0.98,
            explanation: 'Replaces browser confirmation dialog with Android material dialog.',
          ),
        );
      }

      if (line.contains('prompt(') || line.contains('window.prompt(')) {
        findings.add(
          NativeFeatureFinding(
            id: 'dialog_prompt_${relPath}_$lineNum',
            featureName: 'JavaScript Input Prompt',
            category: NativeFeatureCategory.dialogs,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'Browser window.prompt() text input.',
            recommendedNativeImplementation: 'Native Android Input Dialog with text validation and cancel/submit buttons.',
            requiredPlugin: '@capacitor/dialog',
            confidence: 0.95,
            explanation: 'Modernizes input prompt with Android native UI dialog.',
          ),
        );
      }

      // ==========================================
      // B. EMAIL INTEGRATION (mailto:)
      // ==========================================
      if (lower.contains('mailto:') || lower.contains('action="mailto:')) {
        findings.add(
          NativeFeatureFinding(
            id: 'email_mailto_${relPath}_$lineNum',
            featureName: 'Email Intent Integration',
            category: NativeFeatureCategory.email,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'mailto: URI scheme anchor or form action.',
            recommendedNativeImplementation: 'Native Android Intent.ACTION_SENDTO with recipient, subject, and body.',
            requiredPlugin: 'Android Email Intent',
            confidence: 0.98,
            explanation: 'Opens Gmail, Outlook, or system default email app with prefilled fields.',
          ),
        );
      }

      // ==========================================
      // C. APP LIFECYCLE & BACK NAVIGATION (window.close, exit)
      // ==========================================
      if (line.contains('window.close()') || line.contains('self.close()') ||
          lower.contains('id="exit') || lower.contains("id='exit") ||
          lower.contains('onclick="exit') || lower.contains('onclick="closeapp')) {
        findings.add(
          NativeFeatureFinding(
            id: 'lifecycle_exit_${relPath}_$lineNum',
            featureName: 'Application Exit & Lifecycle',
            category: NativeFeatureCategory.appLifecycle,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'Browser window.close() or custom exit button.',
            recommendedNativeImplementation: 'Capacitor App.exitApp() / Activity.finish() lifecycle handling.',
            requiredPlugin: '@capacitor/app',
            confidence: 0.96,
            explanation: 'Safely closes the native Android application or prompts exit confirmation.',
          ),
        );
      }

      if (line.contains('history.back()') || line.contains('window.history.back()') ||
          lower.contains('onpopstate') || lower.contains('back-button')) {
        findings.add(
          NativeFeatureFinding(
            id: 'lifecycle_back_${relPath}_$lineNum',
            featureName: 'Android Hardware Back Button Navigation',
            category: NativeFeatureCategory.appLifecycle,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'history.back() or custom back button click handler.',
            recommendedNativeImplementation: 'Hardware Back Button listener with navigation history and root exit guard.',
            requiredPlugin: '@capacitor/app',
            confidence: 0.95,
            explanation: 'Ensures the physical/gesture Android back button navigates web history correctly.',
          ),
        );
      }

      // ==========================================
      // D. EXTERNAL LINKS & INTENTS (tel:, sms:, geo:, target="_blank")
      // ==========================================
      if (lower.contains('tel:')) {
        findings.add(
          NativeFeatureFinding(
            id: 'intent_tel_${relPath}_$lineNum',
            featureName: 'Phone Dialer Intent',
            category: NativeFeatureCategory.externalLinks,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'tel: phone call link.',
            recommendedNativeImplementation: 'Android Intent.ACTION_DIAL with pre-dialed number in system phone app.',
            requiredPlugin: 'Android Telephony Intent',
            confidence: 0.98,
            explanation: 'Opens Android system phone dialer without requiring dangerous CALL_PHONE permission.',
          ),
        );
      }

      if (lower.contains('sms:')) {
        findings.add(
          NativeFeatureFinding(
            id: 'intent_sms_${relPath}_$lineNum',
            featureName: 'SMS Messenger Intent',
            category: NativeFeatureCategory.externalLinks,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'sms: text messaging link.',
            recommendedNativeImplementation: 'Android Intent.ACTION_SENDTO with smsto: scheme and prefilled message.',
            requiredPlugin: 'Android SMS Intent',
            confidence: 0.98,
            explanation: 'Launches default Android messaging application.',
          ),
        );
      }

      if (lower.contains('geo:') || lower.contains('maps.google.com') || lower.contains('google.com/maps')) {
        findings.add(
          NativeFeatureFinding(
            id: 'intent_geo_${relPath}_$lineNum',
            featureName: 'Map & Navigation Intent',
            category: NativeFeatureCategory.externalLinks,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'geo: coordinate link or Google Maps URL.',
            recommendedNativeImplementation: 'Android Intent.ACTION_VIEW geo: intent launching Google Maps or navigation app.',
            requiredPlugin: 'Android Maps Intent',
            confidence: 0.96,
            explanation: 'Directly opens Google Maps or user preference mapping app.',
          ),
        );
      }

      // ==========================================
      // E. FILES & DOWNLOADS & CAMERA INPUTS
      // ==========================================
      if (lower.contains('type="file"') || lower.contains("type='file'")) {
        final isCameraCapture = lower.contains('capture') && (lower.contains('camera') || lower.contains('image') || lower.contains('environment') || lower.contains('user'));
        if (isCameraCapture) {
          findings.add(
            NativeFeatureFinding(
              id: 'camera_capture_${relPath}_$lineNum',
              featureName: 'Camera Photo Capture (<input capture>)',
              category: NativeFeatureCategory.cameraAndMedia,
              sourceFile: relPath,
              lineNumber: lineNum,
              codeSnippet: trimmed,
              existingWebImplementation: 'HTML5 <input type="file" capture="camera"> direct camera capture.',
              recommendedNativeImplementation: 'Android MediaStore.ACTION_IMAGE_CAPTURE camera intent.',
              requiredPlugin: 'Android Camera Intent',
              requiredPermissions: const [
                'android.permission.CAMERA',
              ],
              confidence: 0.98,
              explanation: 'Directly opens Android camera application to capture new photos without opening gallery.',
            ),
          );
        } else {
          findings.add(
            NativeFeatureFinding(
              id: 'file_picker_${relPath}_$lineNum',
              featureName: 'Native File Chooser & Photo Picker',
              category: NativeFeatureCategory.filesAndDownloads,
              sourceFile: relPath,
              lineNumber: lineNum,
              codeSnippet: trimmed,
              existingWebImplementation: 'HTML5 <input type="file"> browser picker.',
              recommendedNativeImplementation: 'Android WebChromeClient.onShowFileChooser with photo picker and document intent.',
              requiredPlugin: 'Android System File Chooser',
              requiredPermissions: const [
                'android.permission.READ_MEDIA_IMAGES',
                'android.permission.READ_EXTERNAL_STORAGE',
              ],
              confidence: 0.97,
              explanation: 'Opens Android system photo picker or file manager with permission handling.',
            ),
          );
        }
      }

      if (lower.contains('download="') || lower.contains("download='") ||
          lower.contains('createobjecturl') || lower.contains('.todataurl(')) {
        findings.add(
          NativeFeatureFinding(
            id: 'file_download_${relPath}_$lineNum',
            featureName: 'Native File Download & Storage',
            category: NativeFeatureCategory.filesAndDownloads,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'HTML5 download attribute or Blob object URL creation.',
            recommendedNativeImplementation: 'Android DownloadManager / MediaStore saving directly into Downloads.',
            requiredPlugin: '@capacitor/filesystem',
            confidence: 0.94,
            explanation: 'Saves programmatic downloads and images directly to public Android Downloads directory.',
          ),
        );
      }

      // ==========================================
      // F. CLIPBOARD INTEGRATION (navigator.clipboard, execCommand)
      // ==========================================
      if (line.contains('navigator.clipboard.writeText') || line.contains('document.execCommand(\'copy\')') ||
          line.contains('document.execCommand("copy")') || lower.contains('id="copy') || lower.contains("id='copy")) {
        findings.add(
          NativeFeatureFinding(
            id: 'clipboard_write_${relPath}_$lineNum',
            featureName: 'Native Clipboard Copy',
            category: NativeFeatureCategory.clipboard,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'navigator.clipboard.writeText() or execCommand("copy").',
            recommendedNativeImplementation: 'Capacitor Clipboard.write() / Android ClipboardManager with native feedback.',
            requiredPlugin: '@capacitor/clipboard',
            confidence: 0.98,
            explanation: 'Uses system clipboard manager for seamless copy across Android apps.',
          ),
        );
      }

      if (line.contains('navigator.clipboard.readText') || line.contains('document.execCommand(\'paste\')') ||
          line.contains('document.execCommand("paste")')) {
        findings.add(
          NativeFeatureFinding(
            id: 'clipboard_read_${relPath}_$lineNum',
            featureName: 'Native Clipboard Paste',
            category: NativeFeatureCategory.clipboard,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'navigator.clipboard.readText() browser paste.',
            recommendedNativeImplementation: 'Capacitor Clipboard.read() / Android ClipboardManager.',
            requiredPlugin: '@capacitor/clipboard',
            confidence: 0.96,
            explanation: 'Reads clipboard data asynchronously with Android 13+ privacy compatibility.',
          ),
        );
      }

      // ==========================================
      // G. SHARE INTEGRATION (navigator.share, Web Share)
      // ==========================================
      if (line.contains('navigator.share') || lower.contains('id="share') || lower.contains("id='share") ||
          lower.contains('onclick="share') || lower.contains('share-btn')) {
        findings.add(
          NativeFeatureFinding(
            id: 'share_sheet_${relPath}_$lineNum',
            featureName: 'Android Native Share Sheet',
            category: NativeFeatureCategory.share,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'navigator.share() Web Share API or custom social links.',
            recommendedNativeImplementation: 'Android Intent.ACTION_SEND Share Sheet with text, title, and URL.',
            requiredPlugin: '@capacitor/share',
            confidence: 0.98,
            explanation: 'Opens Android system share bottom sheet supporting WhatsApp, Telegram, Gmail, etc.',
          ),
        );
      }

      // ==========================================
      // H. CAMERA & MEDIA (getUserMedia, MediaRecorder)
      // ==========================================
      if (line.contains('getUserMedia') || line.contains('MediaRecorder') ||
          line.contains('Camera.getPhoto') || lower.contains('onclick="startcamera') || lower.contains('id="camera')) {
        bool hasAudio = lower.contains('audio') || lower.contains('mic') || line.contains('MediaRecorder');
        bool hasVideo = lower.contains('video') || lower.contains('camera');

        if (!hasAudio && !hasVideo && line.contains('getUserMedia')) {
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

        final perms = <String>[];
        if (hasAudio || !hasVideo) {
          perms.add('android.permission.RECORD_AUDIO');
          perms.add('android.permission.MODIFY_AUDIO_SETTINGS');
        }
        if (hasVideo || (!hasAudio && !hasVideo)) {
          perms.add('android.permission.CAMERA');
        }

        final isAudioOnly = hasAudio && !hasVideo;
        findings.add(
          NativeFeatureFinding(
            id: 'media_capture_${relPath}_$lineNum',
            featureName: isAudioOnly ? 'Microphone & Voice Recording' : 'Camera & Media Capture',
            category: NativeFeatureCategory.cameraAndMedia,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'navigator.mediaDevices.getUserMedia() or MediaRecorder stream.',
            recommendedNativeImplementation: 'Capacitor Camera / Native WebView WebRTC with dynamic Android 15 permissions.',
            requiredPlugin: '@capacitor/camera',
            requiredPermissions: perms,
            confidence: 0.96,
            explanation: 'Enables high-resolution hardware camera and microphone with on-demand runtime prompts.',
          ),
        );
      }

      // ==========================================
      // I. DEVICE & NETWORK (vibrate, orientation, geolocation, online/offline)
      // ==========================================
      if (line.contains('navigator.vibrate') || line.contains('vibrate(')) {
        findings.add(
          NativeFeatureFinding(
            id: 'device_vibrate_${relPath}_$lineNum',
            featureName: 'Haptic Feedback & Vibration',
            category: NativeFeatureCategory.deviceAndNetwork,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'navigator.vibrate() browser haptic API.',
            recommendedNativeImplementation: 'Capacitor Haptics.vibrate() / Android Vibrator service.',
            requiredPlugin: '@capacitor/haptics',
            requiredPermissions: const ['android.permission.VIBRATE'],
            confidence: 0.98,
            explanation: 'Provides realistic tactile vibration feedback on button presses and notifications.',
          ),
        );
      }

      if (line.contains('navigator.geolocation') || line.contains('Geolocation.getCurrentPosition')) {
        findings.add(
          NativeFeatureFinding(
            id: 'device_geo_${relPath}_$lineNum',
            featureName: 'GPS & Geolocation',
            category: NativeFeatureCategory.deviceAndNetwork,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'navigator.geolocation.getCurrentPosition() browser location.',
            recommendedNativeImplementation: 'Capacitor Geolocation with fused Android location provider.',
            requiredPlugin: '@capacitor/geolocation',
            requiredPermissions: const [
              'android.permission.ACCESS_FINE_LOCATION',
              'android.permission.ACCESS_COARSE_LOCATION',
            ],
            confidence: 0.97,
            explanation: 'Fetches high-accuracy GPS coordinates with runtime permission handling.',
          ),
        );
      }

      if (line.contains('wakeLock') || line.contains('keepAwake')) {
        findings.add(
          NativeFeatureFinding(
            id: 'device_wakelock_${relPath}_$lineNum',
            featureName: 'Screen Wake Lock & Keep-Awake',
            category: NativeFeatureCategory.deviceAndNetwork,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'navigator.wakeLock.request("screen") browser API.',
            recommendedNativeImplementation: 'Android WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON / PowerManager.',
            requiredPlugin: 'Android Window Flag',
            requiredPermissions: const ['android.permission.WAKE_LOCK'],
            confidence: 0.96,
            explanation: 'Prevents the Android display from sleeping or dimming during interactive sessions.',
          ),
        );
      }

      if (line.contains('screen.orientation') || line.contains('window.orientation')) {
        findings.add(
          NativeFeatureFinding(
            id: 'device_orientation_${relPath}_$lineNum',
            featureName: 'Screen Orientation Lock',
            category: NativeFeatureCategory.deviceAndNetwork,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'screen.orientation.lock() API.',
            recommendedNativeImplementation: 'Capacitor ScreenOrientation / Activity.setRequestedOrientation.',
            requiredPlugin: '@capacitor/screen-orientation',
            confidence: 0.95,
            explanation: 'Dynamically controls landscape/portrait orientation programmatically.',
          ),
        );
      }

      if (lower.contains('window.ononline') || lower.contains('window.onoffline') ||
          lower.contains("'online'") || lower.contains('"online"') ||
          lower.contains("'offline'") || lower.contains('"offline"') ||
          line.contains('navigator.onLine') || line.contains('navigator.connection')) {
        findings.add(
          NativeFeatureFinding(
            id: 'device_network_${relPath}_$lineNum',
            featureName: 'Network Status & Connectivity',
            category: NativeFeatureCategory.deviceAndNetwork,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'navigator.onLine or online/offline event listeners.',
            recommendedNativeImplementation: 'Capacitor Network.getStatus() and Android ConnectivityManager listener.',
            requiredPlugin: '@capacitor/network',
            requiredPermissions: const ['android.permission.ACCESS_NETWORK_STATE'],
            confidence: 0.95,
            explanation: 'Monitors real-time Wi-Fi and Cellular status transitions.',
          ),
        );
      }

      // 23. Biometric Authentication & Fingerprint Sensor
      if (line.contains('BiometricAuth') ||
          line.contains('NativeBiometric') ||
          line.contains('FingerprintAuth') ||
          line.contains('CapacitorBiometricAuth') ||
          line.contains('navigator.credentials') ||
          line.contains('PublicKeyCredential') ||
          lower.contains('biometric') ||
          lower.contains('fingerprint')) {
        findings.add(
          NativeFeatureFinding(
            id: 'auth_biometric_${relPath}_$lineNum',
            featureName: 'Biometric & Fingerprint Authentication',
            category: NativeFeatureCategory.deviceAndNetwork,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'WebAuthn credentials or custom biometric method.',
            recommendedNativeImplementation: 'Capacitor BiometricAuth.verify() / AndroidX BiometricPrompt.',
            requiredPlugin: '@aparajita/capacitor-biometric-auth',
            requiredPermissions: const [
              'android.permission.USE_BIOMETRIC',
              'android.permission.USE_FINGERPRINT',
            ],
            confidence: 0.97,
            explanation: 'Enables native Android fingerprint and facial recognition biometric prompt.',
          ),
        );
      }

      // 24. Push Notifications & Alerts
      if (line.contains('Notification.requestPermission') ||
          line.contains('new Notification') ||
          line.contains('Notification.permission') ||
          line.contains('window.Notification') ||
          line.contains('"Notification" in') ||
          line.contains("'Notification' in") ||
          line.contains('typeof Notification') ||
          line.contains('webkitNotifications') ||
          line.contains('PushNotifications.') ||
          line.contains('LocalNotifications.') ||
          line.contains('showNotification(') ||
          line.contains('pushManager.') ||
          line.contains('PushManager') ||
          line.contains('navigator.serviceWorker') ||
          lower.contains('push-notif') ||
          lower.contains('pushnotification')) {
        findings.add(
          NativeFeatureFinding(
            id: 'device_notification_${relPath}_$lineNum',
            featureName: 'Push & System Notifications',
            category: NativeFeatureCategory.deviceAndNetwork,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'HTML5 Web Notification API or PushManager.',
            recommendedNativeImplementation: 'Capacitor PushNotifications.requestPermissions() & PushNotifications.register().',
            requiredPlugin: '@capacitor/push-notifications',
            requiredPermissions: const [
              'android.permission.POST_NOTIFICATIONS',
              'android.permission.WAKE_LOCK',
              'android.permission.VIBRATE',
            ],
            confidence: 0.96,
            explanation: 'Enables Android 13+ status bar notifications and background wake push delivery.',
          ),
        );
      }

      // 25. Video Player, Volume & Screen Brightness Slide Gestures
      if (lower.contains('<video') ||
          RegExp(r'\.\s*volume\b').hasMatch(line) ||
          line.contains('screenBrightness') ||
          line.contains('setBrightness') ||
          line.contains('setVolume') ||
          lower.contains('brightness') ||
          line.contains('HTMLMediaElement') ||
          line.contains("createElement('video')") ||
          line.contains('createElement("video")') ||
          line.contains('new Hls(') ||
          line.contains('requestFullscreen') ||
          line.contains('webkitRequestFullscreen')) {
        findings.add(
          NativeFeatureFinding(
            id: 'media_gestures_${relPath}_$lineNum',
            featureName: 'Native Volume & Brightness Slide Gestures',
            category: NativeFeatureCategory.cameraAndMedia,
            sourceFile: relPath,
            lineNumber: lineNum,
            codeSnippet: trimmed,
            existingWebImplementation: 'HTML5 <video> / web volume or brightness logic.',
            recommendedNativeImplementation: 'Smooth frosted-glass swipe HUD (right side = native volume, left side = screen brightness) backed by Android AudioManager & Window brightness.',
            requiredPlugin: 'Android Media Gesture Bridge',
            requiredPermissions: const ['android.permission.MODIFY_AUDIO_SETTINGS'],
            confidence: 0.97,
            explanation: 'Automatically adds smooth right-side volume and left-side screen brightness slide gestures for video playback.',
          ),
        );
      }
    }

    return findings;
  }
}
