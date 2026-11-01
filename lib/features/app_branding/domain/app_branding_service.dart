import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../../../core/security/secure_credentials_storage.dart';
import '../../customization/domain/app_icon_generator.dart';

/// Represents one of the 3 premium launcher icon designs.
class BrandingIconOption {
  final int index;
  final String name;
  final String subtitle;
  final String description;
  final String assetPath;
  final List<Color> accentColors;
  final IconData badgeIcon;

  const BrandingIconOption({
    required this.index,
    required this.name,
    required this.subtitle,
    required this.description,
    required this.assetPath,
    required this.accentColors,
    required this.badgeIcon,
  });
}

/// Manages application branding, launcher icon selection, and persistence.
class AppBrandingService {
  static const String storageKeySelectedIcon = 'selected_app_branding_icon_index';

  final SecureCredentialsStorage _credentialsStorage;

  AppBrandingService({SecureCredentialsStorage? credentialsStorage})
      : _credentialsStorage = credentialsStorage ?? SecureCredentialsStorage();

  static const List<BrandingIconOption> options = [
    BrandingIconOption(
      index: 0,
      name: 'Electric Fusion',
      subtitle: 'Modern Indigo & Cyber Cyan',
      description:
          'Precision-crafted developer aesthetic with high-contrast electric code bridge glyph (< / >) and ambient cyber glow.',
      assetPath: 'assets/icons/icon_option_1.png',
      accentColors: [Color(0xFF6366F1), Color(0xFF06B6D4)],
      badgeIcon: Icons.code,
    ),
    BrandingIconOption(
      index: 1,
      name: 'Cyber Shield',
      subtitle: 'Emerald Jade & Solar Gold',
      description:
          'Modern 3D geometric HTML5 shield with lightning core, representing sovereign offline performance and rock-solid native execution.',
      assetPath: 'assets/icons/icon_option_2.png',
      accentColors: [Color(0xFF10B981), Color(0xFFF59E0B)],
      badgeIcon: Icons.security,
    ),
    BrandingIconOption(
      index: 2,
      name: 'Prism Studio',
      subtitle: 'Sunset Coral & Rose Gold',
      description:
          'Glassmorphic design with glowing syntax tokens and vibrant gradient, representing cutting-edge mobile web-to-app studio creation.',
      assetPath: 'assets/icons/icon_option_3.png',
      accentColors: [Color(0xFFF43F5E), Color(0xFFFB923C)],
      badgeIcon: Icons.auto_awesome,
    ),
  ];

  static File _getFallbackFile() {
    return File(p.join(Directory.systemTemp.path, 'app_branding_icon.idx'));
  }

  /// Loads the saved icon index (defaults to 0: Electric Fusion).
  Future<int> getSelectedIconIndex() async {
    try {
      final val = await _getStoredVal(storageKeySelectedIcon);
      if (val != null) {
        final parsed = int.tryParse(val);
        if (parsed != null && parsed >= 0 && parsed < options.length) {
          return parsed;
        }
      }
      final f = _getFallbackFile();
      if (await f.exists()) {
        final content = await f.readAsString();
        final parsed = int.tryParse(content.trim());
        if (parsed != null && parsed >= 0 && parsed < options.length) {
          return parsed;
        }
      }
    } catch (_) {}
    return 0; // Default
  }

  /// Saves the selected icon index.
  Future<void> saveSelectedIconIndex(int index) async {
    if (index >= 0 && index < options.length) {
      await _setStoredVal(storageKeySelectedIcon, index.toString());
      try {
        final f = _getFallbackFile();
        await f.writeAsString(index.toString(), flush: true);
      } catch (_) {}
    }
  }

  Future<String?> _getStoredVal(String key) async {
    return _credentialsStorage.readValue(key);
  }

  Future<void> _setStoredVal(String key, String val) async {
    await _credentialsStorage.writeValue(key, val);
  }

  /// Applies the selected icon to the Android launcher mipmaps on disk.
  Future<bool> applyIconToAndroidLauncher(int iconIndex, {String? customResDirPath}) async {
    if (iconIndex < 0 || iconIndex >= options.length) return false;

    try {
      // 1. Immediately persist user icon selection
      await saveSelectedIconIndex(iconIndex);

      final opt = options[iconIndex];
      Uint8List? imageBytes;

      // Try loading from file system first (for CLI / script / dev environment)
      final localFile = File(opt.assetPath);
      if (await localFile.exists()) {
        imageBytes = await localFile.readAsBytes();
      } else {
        // Fallback to Flutter rootBundle
        try {
          final byteData = await rootBundle.load(opt.assetPath);
          imageBytes = byteData.buffer.asUint8List();
        } catch (_) {}
      }

      if (imageBytes != null && imageBytes.isNotEmpty) {
        // Determine Android res directory (for development / local build)
        final resDir = Directory(customResDirPath ?? p.join('android', 'app', 'src', 'main', 'res'));
        if (await resDir.exists()) {
          try {
            final mipmapMap = AppIconGenerator.generateMipmapBytes(imageBytes);
            for (final entry in mipmapMap.entries) {
              final targetFile = File(p.join(resDir.path, entry.key));
              final parent = targetFile.parent;
              if (!await parent.exists()) {
                await parent.create(recursive: true);
              }
              await targetFile.writeAsBytes(entry.value, flush: true);
            }
          } catch (_) {}
        }
      }

      return true;
    } catch (e) {
      debugPrint('Error applying launcher icon: $e');
      return false;
    }
  }
}
