import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

/// Generates a complete, modern Android launcher icon suite from a single source image:
/// - Autocrops unwanted white frames and transparent outer padding.
/// - Full adaptive icon support for Android 8 through 16 (mipmap-anydpi-v26).
/// - Adaptive foreground (ic_launcher_foreground.png) fitted to the safe zone.
/// - Adaptive background (ic_launcher_background.png) edge-to-edge with color sampling.
/// - Legacy square (ic_launcher.png) and circular masked (ic_launcher_round.png).
/// - High-fidelity bicubic interpolation across all densities (mdpi to xxxhdpi).
class AppIconGenerator {
  /// Legacy icon sizes (in pixels) for square and round icons.
  static const Map<String, int> mipmapDensities = {
    'mipmap-mdpi': 48,
    'mipmap-hdpi': 72,
    'mipmap-xhdpi': 96,
    'mipmap-xxhdpi': 144,
    'mipmap-xxxhdpi': 192,
  };

  /// Adaptive icon canvas sizes (108dp) for each density.
  static const Map<String, int> adaptiveDensities = {
    'mipmap-mdpi': 108,
    'mipmap-hdpi': 162,
    'mipmap-xhdpi': 216,
    'mipmap-xxhdpi': 324,
    'mipmap-xxxhdpi': 432,
  };

  static const String adaptiveLauncherXml = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
''';

  /// Autocrops transparent margins and uniform solid borders (e.g. white border frames).
  static img.Image cleanAndAutocrop(img.Image src) {
    // 1. Find non-transparent bounds (alpha > 15)
    int minX = src.width;
    int minY = src.height;
    int maxX = -1;
    int maxY = -1;

    for (int y = 0; y < src.height; y++) {
      for (int x = 0; x < src.width; x++) {
        final pixel = src.getPixel(x, y);
        if (pixel.a > 15) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }

    // Fallback if image was completely transparent
    if (maxX < minX || maxY < minY) {
      return src;
    }

    // Crop transparent padding if detected
    img.Image cropped = (minX > 0 || minY > 0 || maxX < src.width - 1 || maxY < src.height - 1)
        ? img.copyCrop(src, x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        : src;

    // 2. Detect and strip unwanted solid outer borders (such as white or off-white frames)
    if (cropped.width > 20 && cropped.height > 20) {
      final tl = cropped.getPixel(0, 0);
      final tr = cropped.getPixel(cropped.width - 1, 0);
      final bl = cropped.getPixel(0, cropped.height - 1);
      final br = cropped.getPixel(cropped.width - 1, cropped.height - 1);

      // Check if all 4 corners have identical color (within a small tolerance)
      final cornersMatch = _isColorClose(tl, tr) && _isColorClose(tl, bl) && _isColorClose(tl, br);
      // Specifically check for white/light border (r,g,b > 240) or black border
      final isLightBorder = tl.r > 240 && tl.g > 240 && tl.b > 240 && tl.a > 240;

      if (cornersMatch && isLightBorder) {
        int bTop = 0;
        int bBottom = 0;
        int bLeft = 0;
        int bRight = 0;

        // Scan how deep the solid white border extends
        for (int y = 0; y < cropped.height ~/ 4; y++) {
          bool lineSolid = true;
          for (int x = 0; x < cropped.width; x += 4) {
            if (!_isColorClose(cropped.getPixel(x, y), tl)) {
              lineSolid = false;
              break;
            }
          }
          if (lineSolid) {
            bTop = y + 1;
          } else {
            break;
          }
        }

        for (int y = cropped.height - 1; y > cropped.height * 3 ~/ 4; y--) {
          bool lineSolid = true;
          for (int x = 0; x < cropped.width; x += 4) {
            if (!_isColorClose(cropped.getPixel(x, y), tl)) {
              lineSolid = false;
              break;
            }
          }
          if (lineSolid) {
            bBottom = cropped.height - y;
          } else {
            break;
          }
        }

        for (int x = 0; x < cropped.width ~/ 4; x++) {
          bool lineSolid = true;
          for (int y = 0; y < cropped.height; y += 4) {
            if (!_isColorClose(cropped.getPixel(x, y), tl)) {
              lineSolid = false;
              break;
            }
          }
          if (lineSolid) {
            bLeft = x + 1;
          } else {
            break;
          }
        }

        for (int x = cropped.width - 1; x > cropped.width * 3 ~/ 4; x--) {
          bool lineSolid = true;
          for (int y = 0; y < cropped.height; y += 4) {
            if (!_isColorClose(cropped.getPixel(x, y), tl)) {
              lineSolid = false;
              break;
            }
          }
          if (lineSolid) {
            bRight = cropped.width - x;
          } else {
            break;
          }
        }

        // Only trim if there's an actual symmetric or near-symmetric border
        final minBorder = [bTop, bBottom, bLeft, bRight].reduce(min);
        if (minBorder >= 2 && minBorder < cropped.width ~/ 5) {
          cropped = img.copyCrop(
            cropped,
            x: minBorder,
            y: minBorder,
            width: cropped.width - (2 * minBorder),
            height: cropped.height - (2 * minBorder),
          );
        }
      }
    }

    return cropped;
  }

  static bool _isColorClose(img.Pixel p1, img.Pixel p2, [num threshold = 15]) {
    final diff = (p1.r - p2.r).abs() + (p1.g - p2.g).abs() + (p1.b - p2.b).abs() + (p1.a - p2.a).abs();
    return diff <= threshold;
  }

  /// Checks if image is predominantly opaque.
  static bool isOpaque(img.Image image) {
    for (int y = 0; y < image.height; y += 4) {
      for (int x = 0; x < image.width; x += 4) {
        if (image.getPixel(x, y).a < 230) return false;
      }
    }
    return true;
  }

  /// Samples background color from the corners and perimeter.
  static img.Color getSampledBackgroundColor(img.Image image) {
    if (image.width == 0 || image.height == 0) {
      return img.ColorRgba8(15, 23, 42, 255); // Slate default
    }

    // Sample corners
    final c1 = image.getPixel(0, 0);
    final c2 = image.getPixel(image.width - 1, 0);
    final c3 = image.getPixel(0, image.height - 1);
    final c4 = image.getPixel(image.width - 1, image.height - 1);

    if (c1.a > 128) return img.ColorRgba8(c1.r.toInt(), c1.g.toInt(), c1.b.toInt(), 255);
    if (c2.a > 128) return img.ColorRgba8(c2.r.toInt(), c2.g.toInt(), c2.b.toInt(), 255);
    if (c3.a > 128) return img.ColorRgba8(c3.r.toInt(), c3.g.toInt(), c3.b.toInt(), 255);
    if (c4.a > 128) return img.ColorRgba8(c4.r.toInt(), c4.g.toInt(), c4.b.toInt(), 255);

    // Fallback: search for first non-transparent pixel
    for (int y = 0; y < image.height; y += 4) {
      for (int x = 0; x < image.width; x += 4) {
        final p = image.getPixel(x, y);
        if (p.a > 200) {
          return img.ColorRgba8(p.r.toInt(), p.g.toInt(), p.b.toInt(), 255);
        }
      }
    }

    return img.ColorRgba8(15, 23, 42, 255); // Slate default
  }

  /// Generates legacy circular icon mask.
  static img.Image applyCircularMask(img.Image src) {
    final size = src.width;
    final out = img.Image(width: size, height: size, numChannels: 4);
    final center = (size - 1) / 2.0;
    final radius = center;
    final radiusSq = radius * radius;

    for (int y = 0; y < size; y++) {
      for (int x = 0; x < size; x++) {
        final dx = x - center;
        final dy = y - center;
        final distSq = dx * dx + dy * dy;

        final srcPixel = src.getPixel(x, y);
        if (distSq <= radiusSq - radius) {
          out.setPixel(x, y, srcPixel);
        } else if (distSq <= radiusSq + radius) {
          // Antialiased edge
          final dist = sqrt(distSq);
          final alphaFactor = (radius + 0.5 - dist).clamp(0.0, 1.0);
          final newAlpha = (srcPixel.a * alphaFactor).round().clamp(0, 255);
          out.setPixelRgba(x, y, srcPixel.r, srcPixel.g, srcPixel.b, newAlpha);
        }
      }
    }
    return out;
  }

  /// Generates adaptive foreground on a 108dp canvas with 72dp-76dp safe zone scaling.
  static img.Image generateAdaptiveForeground(img.Image cleaned, int canvasSize) {
    final fg = img.Image(width: canvasSize, height: canvasSize, numChannels: 4);

    // Safe zone is 72dp out of 108dp (~66.7%). We scale content to ~74% to fill nicely
    final contentSize = (canvasSize * 0.74).round();
    final resized = img.copyResize(
      cleaned,
      width: contentSize,
      height: contentSize,
      interpolation: img.Interpolation.cubic,
    );

    final offsetX = (canvasSize - contentSize) ~/ 2;
    final offsetY = (canvasSize - contentSize) ~/ 2;

    img.compositeImage(
      fg,
      resized,
      dstX: offsetX,
      dstY: offsetY,
    );

    return fg;
  }

  /// Generates adaptive background on a 108dp canvas.
  static img.Image generateAdaptiveBackground(img.Image cleaned, int canvasSize, bool opaque) {
    final bg = img.Image(width: canvasSize, height: canvasSize, numChannels: 4);

    if (opaque) {
      // Full-bleed artwork: scale edge-to-edge covering the full 108dp canvas
      final scaled = img.copyResize(
        cleaned,
        width: canvasSize,
        height: canvasSize,
        interpolation: img.Interpolation.cubic,
      );
      img.compositeImage(bg, scaled);
    } else {
      // Fill canvas with sampled background color
      final bgColor = getSampledBackgroundColor(cleaned);
      img.fill(bg, color: bgColor);
    }

    return bg;
  }

  /// Generates complete in-memory map of Android launcher icon assets.
  static Map<String, Uint8List> generateMipmapBytes(Uint8List sourceImageBytes) {
    final decoded = img.decodeImage(sourceImageBytes);
    if (decoded == null) {
      throw const FormatException('Failed to decode source image. Supported formats: PNG, JPG, WEBP.');
    }

    final cleaned = cleanAndAutocrop(decoded);
    final opaque = isOpaque(cleaned);
    final output = <String, Uint8List>{};

    // 1. Adaptive XMLs
    final xmlBytes = Uint8List.fromList(adaptiveLauncherXml.codeUnits);
    output['mipmap-anydpi-v26/ic_launcher.xml'] = xmlBytes;
    output['mipmap-anydpi-v26/ic_launcher_round.xml'] = xmlBytes;

    // 2. Per-density icons
    for (final entry in mipmapDensities.entries) {
      final folderName = entry.key;
      final legacySize = entry.value;
      final adaptiveSize = adaptiveDensities[folderName]!;

      // Legacy square full-bleed icon
      final legacySquare = img.copyResize(
        cleaned,
        width: legacySize,
        height: legacySize,
        interpolation: img.Interpolation.cubic,
      );
      output['$folderName/ic_launcher.png'] = Uint8List.fromList(img.encodePng(legacySquare));

      // Legacy circular masked icon
      final legacyRound = applyCircularMask(legacySquare);
      output['$folderName/ic_launcher_round.png'] = Uint8List.fromList(img.encodePng(legacyRound));

      // Adaptive foreground (72dp safe zone on 108dp canvas)
      final adaptiveFg = generateAdaptiveForeground(cleaned, adaptiveSize);
      output['$folderName/ic_launcher_foreground.png'] = Uint8List.fromList(img.encodePng(adaptiveFg));

      // Adaptive background (edge-to-edge on 108dp canvas)
      final adaptiveBg = generateAdaptiveBackground(cleaned, adaptiveSize, opaque);
      output['$folderName/ic_launcher_background.png'] = Uint8List.fromList(img.encodePng(adaptiveBg));
    }

    return output;
  }

  /// Generates Android mipmap density folders, adaptive XMLs and icon files on disk.
  static Future<Map<String, File>> generateMipmaps({
    required File sourceImageFile,
    required Directory targetResDir,
  }) async {
    final bytes = await sourceImageFile.readAsBytes();
    final byteMap = generateMipmapBytes(bytes);
    final generatedFiles = <String, File>{};

    for (final entry in byteMap.entries) {
      final relativePath = entry.key; // e.g. mipmap-mdpi/ic_launcher.png
      final file = File(p.join(targetResDir.path, relativePath));
      final parentDir = file.parent;
      if (!await parentDir.exists()) {
        await parentDir.create(recursive: true);
      }
      await file.writeAsBytes(entry.value, flush: true);
      generatedFiles[relativePath] = file;
    }

    return generatedFiles;
  }
}
