import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Result returned after attempting to install an APK on Android.
class ApkInstallResult {
  final bool isSuccess;
  final String? error;
  final bool requiresPermission;
  final int? statusCode;

  const ApkInstallResult({
    required this.isSuccess,
    this.error,
    this.requiresPermission = false,
    this.statusCode,
  });
}

/// Service managing APK installation triggers and Android 15 permissions.
class ApkInstallerService {
  static const MethodChannel _channel = MethodChannel('com.localbuilder.apkinstaller/channel');
  static final StreamController<Map<String, dynamic>> _statusStreamController =
      StreamController<Map<String, dynamic>>.broadcast();

  static bool _isInitialized = false;

  /// Stream of async installation outcomes from Android PackageInstaller session.
  static Stream<Map<String, dynamic>> get statusStream {
    _ensureInitialized();
    return _statusStreamController.stream;
  }

  static void _ensureInitialized() {
    if (_isInitialized) return;
    _isInitialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onInstallResult') {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        _statusStreamController.add(args);
      }
    });
  }

  /// Checks if the app is allowed to request package installs (Android 8+).
  static Future<bool> canRequestPackageInstalls() async {
    _ensureInitialized();
    if (!Platform.isAndroid) return false;
    try {
      final allowed = await _channel.invokeMethod<bool>('canRequestPackageInstalls');
      return allowed ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the Android system settings screen to allow installing unknown apps.
  static Future<void> openInstallPermissionSettings() async {
    _ensureInitialized();
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('openInstallPermissionSettings');
    } catch (_) {}
  }

  /// Initiates installation of the specified APK file.
  static Future<ApkInstallResult> installApk(String filePath) async {
    _ensureInitialized();
    if (!Platform.isAndroid) {
      return const ApkInstallResult(
        isSuccess: false,
        error: 'APK installation is only supported on Android devices.',
      );
    }

    final file = File(filePath);
    if (!await file.exists()) {
      return ApkInstallResult(
        isSuccess: false,
        error: 'APK file not found on disk at: $filePath',
      );
    }

    // Check unknown sources permission
    final canInstall = await canRequestPackageInstalls();
    if (!canInstall) {
      return const ApkInstallResult(
        isSuccess: false,
        requiresPermission: true,
        error: 'Permission to install unknown apps is required. Please grant permission in Android Settings.',
      );
    }

    try {
      final response = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'installApk',
        {'filePath': filePath},
      );

      final success = response?['success'] == true;
      return ApkInstallResult(
        isSuccess: success,
        error: success ? null : 'Failed to launch installer.',
      );
    } on PlatformException catch (e) {
      if (e.code == 'PERMISSION_DENIED') {
        return ApkInstallResult(
          isSuccess: false,
          requiresPermission: true,
          error: e.message ?? 'Install permission denied.',
        );
      }
      return ApkInstallResult(
        isSuccess: false,
        error: 'Android installation error [${e.code}]: ${e.message}',
      );
    } catch (e) {
      return ApkInstallResult(
        isSuccess: false,
        error: 'Unexpected error triggering install: $e',
      );
    }
  }

  /// Saves the specified file to the public Downloads directory.
  /// On Android 10-15+, utilizes MediaStore for scoped storage compatibility without requiring permissions.
  /// On older Android versions or desktops, seamlessly falls back to standard file save or FilePicker.
  static Future<String?> saveToDownloads({
    required String sourcePath,
    required String fileName,
  }) async {
    _ensureInitialized();
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException('Source file not found', sourcePath);
    }

    if (Platform.isAndroid) {
      try {
        final result = await _channel.invokeMethod<String>(
          'saveToDownloads',
          {
            'sourcePath': sourcePath,
            'fileName': fileName,
          },
        );
        if (result != null && result.isNotEmpty) {
          return result;
        }
      } catch (_) {
        // Fall back to FilePicker if method call fails
      }
    }

    // Cross-platform fallback using FilePicker
    try {
      final ext = p.extension(fileName).replaceFirst('.', '');
      final targetPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save APK to Downloads',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: [ext.isNotEmpty ? ext : 'apk', 'aab'],
      );
      if (targetPath != null) {
        await source.copy(targetPath);
        return targetPath;
      }
    } catch (_) {}

    return null;
  }
}

