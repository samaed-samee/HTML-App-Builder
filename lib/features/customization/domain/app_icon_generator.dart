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
      final cornersMatch = _isColorClose(tl, tr, 35) && _isColorClose(tl, bl, 35) && _isColorClose(tl, br, 35);
      // Specifically check for white/light border (r,g,b > 230)
      final isLightBorder = tl.r > 230 && tl.g > 230 && tl.b > 230 && tl.a > 230;

      if (cornersMatch && isLightBorder) {
        int bTop = 0;
        int bBottom = 0;
        int bLeft = 0;
        int bRight = 0;

        // Scan how deep the solid white border extends
        for (int y = 0; y < cropped.height ~/ 3; y++) {
          bool lineSolid = true;
          for (int x = 0; x < cropped.width; x += 2) {
            if (!_isColorClose(cropped.getPixel(x, y), tl, 35)) {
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

        for (int y = cropped.height - 1; y > cropped.height * 2 ~/ 3; y--) {
          bool lineSolid = true;
          for (int x = 0; x < cropped.width; x += 2) {
            if (!_isColorClose(cropped.getPixel(x, y), tl, 35)) {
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

        for (int x = 0; x < cropped.width ~/ 3; x++) {
          bool lineSolid = true;
          for (int y = 0; y < cropped.height; y += 2) {
            if (!_isColorClose(cropped.getPixel(x, y), tl, 35)) {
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

        for (int x = cropped.width - 1; x > cropped.width * 2 ~/ 3; x--) {
          bool lineSolid = true;
          for (int y = 0; y < cropped.height; y += 2) {
            if (!_isColorClose(cropped.getPixel(x, y), tl, 35)) {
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

        // Trim symmetric or near-symmetric white border
        final minBorder = [bTop, bBottom, bLeft, bRight].reduce(min);
        if (minBorder >= 1 && minBorder < cropped.width ~/ 3) {
          cropped = img.copyCrop(
            cropped,
            x: bLeft,
            y: bTop,
            width: max(1, cropped.width - bLeft - bRight),
            height: max(1, cropped.height - bTop - bBottom),
          );
        }
      }
    }

    // 3. If the icon has white corners outside a rounded rect/circle (common in downloaded icons),
    // flood-strip light corner pixels so they become transparent and can be filled with the icon's own theme color.
    if (cropped.width > 20 && cropped.height > 20) {
      final tl = cropped.getPixel(0, 0);
      if (tl.a > 200 && tl.r > 235 && tl.g > 235 && tl.b > 235) {
        final center = cropped.getPixel(cropped.width ~/ 2, cropped.height ~/ 2);
        if (!_isColorClose(tl, center, 40)) {
          cropped = _stripWhiteCorners(cropped, tl);
        }
      }
    }

    return cropped;
  }

  /// Removes white corner backgrounds outside a rounded-square or circular icon.
  static img.Image _stripWhiteCorners(img.Image src, img.Pixel cornerColor) {
    final out = src.clone();
    final w = out.width;
    final h = out.height;
    final visited = Uint8List(w * h);
    final queue = <int>[
      0,
      w - 1,
      (h - 1) * w,
      (h - 1) * w + (w - 1),
    ];
    for (final idx in queue) {
      visited[idx] = 1;
    }
    int head = 0;
    while (head < queue.length) {
      final idx = queue[head++];
      final x = idx % w;
      final y = idx ~/ w;
      final p = out.getPixel(x, y);
      if (_isColorClose(p, cornerColor, 45) || (p.r > 235 && p.g > 235 && p.b > 235)) {
        out.setPixelRgba(x, y, 0, 0, 0, 0);
        if (x > 0 && visited[idx - 1] == 0) {
          visited[idx - 1] = 1;
          queue.add(idx - 1);
        }
        if (x + 1 < w && visited[idx + 1] == 0) {
          visited[idx + 1] = 1;
          queue.add(idx + 1);
        }
        if (y > 0 && visited[idx - w] == 0) {
          visited[idx - w] = 1;
          queue.add(idx - w);
        }
        if (y + 1 < h && visited[idx + w] == 0) {
          visited[idx + w] = 1;
          queue.add(idx + w);
        }
      }
    }
    return out;
  }

  static bool _isColorClose(img.Pixel p1, img.Pixel p2, [num threshold = 15]) {
    final diff = (p1.r - p2.r).abs() + (p1.g - p2.g).abs() + (p1.b - p2.b).abs() + (p1.a - p2.a).abs();
    return diff <= threshold;
  }

  /// Checks if image is a full-bleed square or rounded-square icon
  /// (either fully opaque or opaque at the center and all 4 edge midpoints).
  static bool isOpaque(img.Image image) {
    if (image.width < 8 || image.height < 8) return true;
    final mx = image.width ~/ 2;
    final my = image.height ~/ 2;
    final insetX = max(2, image.width ~/ 25);
    final insetY = max(2, image.height ~/ 25);
    final top = image.getPixel(mx, insetY).a;
    final bottom = image.getPixel(mx, image.height - 1 - insetY).a;
    final left = image.getPixel(insetX, my).a;
    final right = image.getPixel(image.width - 1 - insetX, my).a;
    final center = image.getPixel(mx, my).a;
    if (top > 200 && bottom > 200 && left > 200 && right > 200 && center > 200) {
      return true;
    }
    int opaqueCount = 0;
    int totalCount = 0;
    for (int y = 0; y < image.height; y += 4) {
      for (int x = 0; x < image.width; x += 4) {
        totalCount++;
        if (image.getPixel(x, y).a > 220) opaqueCount++;
      }
    }
    return totalCount > 0 && (opaqueCount / totalCount) >= 0.80;
  }

  /// Fills transparent rounded corners of a squircle/rounded-square icon (and strips
  /// any thin outer border rim along the perimeter/alpha boundary) by clamping
  /// from the clean interior gradient along radial rays from the center.
  static img.Image fillRoundedCornersEdgeToEdge(img.Image src) {
    final w = src.width;
    final h = src.height;
    final out = src.clone();
    final cx = (w - 1) / 2.0;
    final cy = (h - 1) / 2.0;
    final fallback = getSampledBackgroundColor(src);
    final rimRadius = max(3, (min(w, h) * 0.012).round());

    // Precompute mask of interior pixels that are at least [rimRadius] inside the opaque boundary
    final isCleanInterior = Uint8List(w * h);
    for (int y = rimRadius; y < h - rimRadius; y++) {
      for (int x = rimRadius; x < w - rimRadius; x++) {
        if (src.getPixel(x, y).a < 250) continue;
        if (src.getPixel(x - rimRadius, y).a >= 250 &&
            src.getPixel(x + rimRadius, y).a >= 250 &&
            src.getPixel(x, y - rimRadius).a >= 250 &&
            src.getPixel(x, y + rimRadius).a >= 250 &&
            src.getPixel(x - rimRadius, y - rimRadius).a >= 250 &&
            src.getPixel(x + rimRadius, y - rimRadius).a >= 250 &&
            src.getPixel(x - rimRadius, y + rimRadius).a >= 250 &&
            src.getPixel(x + rimRadius, y + rimRadius).a >= 250) {
          isCleanInterior[y * w + x] = 1;
        }
      }
    }

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        if (isCleanInterior[y * w + x] == 1) continue;

        final dx = cx - x;
        final dy = cy - y;
        final dist = sqrt(dx * dx + dy * dy);
        if (dist < 1.0) {
          out.setPixel(x, y, fallback);
          continue;
        }
        final stepX = dx / dist;
        final stepY = dy / dist;
        img.Pixel? found;
        for (double t = 1.0; t < dist; t += 1.0) {
          final sx = (x + stepX * t).round().clamp(0, w - 1);
          final sy = (y + stepY * t).round().clamp(0, h - 1);
          if (isCleanInterior[sy * w + sx] == 1) {
            found = src.getPixel(sx, sy);
            break;
          }
        }
        if (found != null) {
          out.setPixelRgba(x, y, found.r.toInt(), found.g.toInt(), found.b.toInt(), 255);
        } else {
          out.setPixel(x, y, fallback);
        }
      }
    }
    return out;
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

  /// Generates adaptive foreground on a 108dp canvas.
  /// When [fullBleedSource] is provided (for opaque/rounded-square icons), the background
  /// bleeds across the full 108dp canvas while the artwork fills the 72dp-82dp adaptive mask
  /// edge-to-edge with zero border.
  static img.Image generateAdaptiveForeground(
    img.Image cleaned,
    int canvasSize, {
    img.Image? fullBleedSource,
  }) {
    final fg = img.Image(width: canvasSize, height: canvasSize, numChannels: 4);

    if (fullBleedSource != null) {
      // Place the artwork at 78% of the 108dp canvas so all inner details fit inside the
      // 72dp launcher mask, then bleed/clamp its edges across the full 108dp canvas so
      // there is never any border, seam, or white frame under any launcher mask shape.
      final contentSize = (canvasSize * 0.78).round();
      final resized = img.copyResize(
        fullBleedSource,
        width: contentSize,
        height: contentSize,
        interpolation: img.Interpolation.cubic,
      );
      final offsetX = (canvasSize - contentSize) ~/ 2;
      final offsetY = (canvasSize - contentSize) ~/ 2;
      img.compositeImage(fg, resized, dstX: offsetX, dstY: offsetY);
      return fillRoundedCornersEdgeToEdge(fg);
    }

    // Cutout logo on transparent background: fit nicely into the 72dp safe zone (~72%)
    final contentSize = (canvasSize * 0.72).round();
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
    final bgColor = getSampledBackgroundColor(cleaned);
    img.fill(bg, color: bgColor);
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
    final fullBleed = opaque ? fillRoundedCornersEdgeToEdge(cleaned) : null;
    final squareSource = fullBleed ?? cleaned;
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

      // Legacy square full-bleed icon (edge-to-edge opaque so legacy launchers add no white plate)
      final legacySquare = img.copyResize(
        squareSource,
        width: legacySize,
        height: legacySize,
        interpolation: img.Interpolation.cubic,
      );
      output['$folderName/ic_launcher.png'] = Uint8List.fromList(img.encodePng(legacySquare));

      // Legacy circular masked icon
      final legacyRound = applyCircularMask(legacySquare);
      output['$folderName/ic_launcher_round.png'] = Uint8List.fromList(img.encodePng(legacyRound));

      // Adaptive foreground (edge-to-edge within adaptive mask)
      final adaptiveFg = generateAdaptiveForeground(
        cleaned,
        adaptiveSize,
        fullBleedSource: fullBleed,
      );
      output['$folderName/ic_launcher_foreground.png'] = Uint8List.fromList(img.encodePng(adaptiveFg));

      // Adaptive background (edge-to-edge on 108dp canvas)
      final adaptiveBg = generateAdaptiveBackground(squareSource, adaptiveSize, opaque);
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
