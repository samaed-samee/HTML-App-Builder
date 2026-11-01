// ignore_for_file: avoid_print
import 'dart:io';
import 'dart:math';
import 'package:image/image.dart' as img;

void main() {
  print('Generating 3 Premium App Icons for HTML App Builder...');

  final outDir = Directory('assets/icons');
  if (!outDir.existsSync()) {
    outDir.createSync(recursive: true);
  }

  // 1. Generate Design 1: Electric Fusion (Indigo / Neon Cyan)
  final icon1 = generateIconOption1();
  File('assets/icons/icon_option_1.png').writeAsBytesSync(img.encodePng(icon1));
  print('Saved assets/icons/icon_option_1.png (512x512)');

  // 2. Generate Design 2: Cyber Shield (Emerald / Solar Gold)
  final icon2 = generateIconOption2();
  File('assets/icons/icon_option_2.png').writeAsBytesSync(img.encodePng(icon2));
  print('Saved assets/icons/icon_option_2.png (512x512)');

  // 3. Generate Design 3: Prism Studio (Sunset Coral / Rose Gold)
  final icon3 = generateIconOption3();
  File('assets/icons/icon_option_3.png').writeAsBytesSync(img.encodePng(icon3));
  print('Saved assets/icons/icon_option_3.png (512x512)');

  print('All 3 launcher icons generated successfully!');
}

/// Design 1: Electric Fusion (Modern Indigo, Cyber Cyan, Code-to-App)
img.Image generateIconOption1() {
  final image = img.Image(width: 512, height: 512);

  // Background Gradient: Deep Midnight (#0B0F19) -> Royal Indigo (#312E81) -> Electric Violet (#4F46E5)
  for (int y = 0; y < 512; y++) {
    for (int x = 0; x < 512; x++) {
      final t = (x + y) / 1024.0;
      final r = (11 + t * (79 - 11)).toInt();
      final g = (15 + t * (70 - 15)).toInt();
      final b = (25 + t * (229 - 25)).toInt();
      image.setPixelRgba(x, y, r, g, b, 255);
    }
  }

  // Outer ambient glow ring
  img.drawCircle(image, x: 256, y: 256, radius: 210, color: img.ColorRgba8(56, 189, 248, 60));

  // Phone / App Frame (Centered, rounded rectangle)
  // Outer frame: 220 wide, 340 high
  final px1 = 146, py1 = 86, px2 = 366, py2 = 426;
  _drawSmoothRoundedRect(image, px1, py1, px2, py2, 38, img.ColorRgba8(24, 24, 45, 230));
  _drawSmoothRoundedRectBorder(image, px1, py1, px2, py2, 38, 4, img.ColorRgba8(56, 189, 248, 240));

  // Phone Speaker notch / camera dot
  img.fillCircle(image, x: 256, y: 110, radius: 4, color: img.ColorRgba8(56, 189, 248, 200));

  // Inner Screen: 190 wide, 270 high
  _drawSmoothRoundedRect(image, 161, 130, 351, 385, 20, img.ColorRgba8(10, 14, 30, 255));

  // Glowing HTML `< / >` Code Brackets inside screen
  // Left bracket `<`
  _drawThickLine(image, 210, 200, 180, 256, 8, img.ColorRgba8(56, 189, 248, 255));
  _drawThickLine(image, 180, 256, 210, 312, 8, img.ColorRgba8(56, 189, 248, 255));

  // Center Slash `/`
  _drawThickLine(image, 270, 190, 242, 322, 8, img.ColorRgba8(244, 63, 94, 255));

  // Right bracket `>`
  _drawThickLine(image, 302, 200, 332, 256, 8, img.ColorRgba8(56, 189, 248, 255));
  _drawThickLine(image, 332, 256, 302, 312, 8, img.ColorRgba8(56, 189, 248, 255));

  // Android Antenna nodes at top of phone
  _drawThickLine(image, 200, 86, 180, 50, 6, img.ColorRgba8(56, 189, 248, 255));
  img.fillCircle(image, x: 180, y: 50, radius: 6, color: img.ColorRgba8(34, 211, 238, 255));

  _drawThickLine(image, 312, 86, 332, 50, 6, img.ColorRgba8(56, 189, 248, 255));
  img.fillCircle(image, x: 332, y: 50, radius: 6, color: img.ColorRgba8(34, 211, 238, 255));

  // Home pill bar at bottom of phone
  _drawSmoothRoundedRect(image, 226, 402, 286, 410, 4, img.ColorRgba8(56, 189, 248, 180));

  return image;
}

/// Design 2: Cyber Shield (Emerald Teal, Solar Gold, Native Power)
img.Image generateIconOption2() {
  final image = img.Image(width: 512, height: 512);

  // Background Gradient: Deep Jade (#022C22) -> Rich Emerald (#059669) -> Dark Teal (#0D9488)
  for (int y = 0; y < 512; y++) {
    for (int x = 0; x < 512; x++) {
      final dx = (x - 256) / 256.0;
      final dy = (y - 256) / 256.0;
      final dist = sqrt(dx * dx + dy * dy);
      final t = (dist * 0.8 + (x / 512.0) * 0.2).clamp(0.0, 1.0);
      final r = (2 + (1.0 - t) * 13).toInt();
      final g = (44 + (1.0 - t) * 150).toInt();
      final b = (34 + (1.0 - t) * 136).toInt();
      image.setPixelRgba(x, y, r, g, b, 255);
    }
  }

  // Geometric Hexagonal Shield Badge
  // Outer shield glow
  img.fillCircle(image, x: 256, y: 256, radius: 200, color: img.ColorRgba8(245, 158, 11, 45));

  // Shield Body Points
  final shieldPoints = [
    Point<int>(110, 130), // Top Left
    Point<int>(402, 130), // Top Right
    Point<int>(375, 330), // Mid Right
    Point<int>(256, 435), // Bottom Point
    Point<int>(137, 330), // Mid Left
  ];
  _drawFilledPolygon(image, shieldPoints, img.ColorRgba8(15, 23, 42, 240));
  _drawPolygonBorder(image, shieldPoints, 5, img.ColorRgba8(245, 158, 11, 255));

  // Floating HTML5 shield plate inside
  final innerShield = [
    Point<int>(145, 160),
    Point<int>(367, 160),
    Point<int>(345, 315),
    Point<int>(256, 395),
    Point<int>(167, 315),
  ];
  _drawFilledPolygon(image, innerShield, img.ColorRgba8(234, 88, 12, 235));

  // Lightning Bolt across shield (White & Solar Gold)
  final bolt = [
    Point<int>(275, 175),
    Point<int>(220, 260),
    Point<int>(260, 260),
    Point<int>(235, 360),
    Point<int>(310, 245),
    Point<int>(268, 245),
  ];
  _drawFilledPolygon(image, bolt, img.ColorRgba8(254, 240, 138, 255));
  _drawPolygonBorder(image, bolt, 2, img.ColorRgba8(255, 255, 255, 255));

  // Two Android robot eyes at top of shield
  img.fillCircle(image, x: 216, y: 145, radius: 5, color: img.ColorRgba8(255, 255, 255, 240));
  img.fillCircle(image, x: 296, y: 145, radius: 5, color: img.ColorRgba8(255, 255, 255, 240));

  return image;
}

/// Design 3: Prism Studio (Sunset Coral, Rose Gold, Creative Studio)
img.Image generateIconOption3() {
  final image = img.Image(width: 512, height: 512);

  // Background Gradient: Magenta Rose (#9D174D) -> Crimson Coral (#E11D48) -> Solar Amber (#F97316)
  for (int y = 0; y < 512; y++) {
    for (int x = 0; x < 512; x++) {
      final t = y / 512.0;
      final r = (157 + t * (249 - 157)).toInt();
      final g = (23 + t * (115 - 23)).toInt();
      final b = (77 + t * (22 - 77)).toInt();
      image.setPixelRgba(x, y, r, g, b, 255);
    }
  }

  // Ambient radial glow
  img.fillCircle(image, x: 256, y: 240, radius: 190, color: img.ColorRgba8(254, 215, 170, 70));

  // Rounded Glassmorphic App Studio Card (340 x 340)
  _drawSmoothRoundedRect(image, 86, 86, 426, 426, 56, img.ColorRgba8(255, 255, 255, 40));
  _drawSmoothRoundedRectBorder(image, 86, 86, 426, 426, 56, 4, img.ColorRgba8(255, 255, 255, 220));

  // Inner Solid Dark Slate Plate (290 x 290)
  _drawSmoothRoundedRect(image, 111, 111, 401, 401, 44, img.ColorRgba8(15, 23, 42, 235));

  // Big Illuminated `HTML` badge symbol
  // Draw 4-point Diamond Spark at center top
  _drawDiamondSpark(image, 256, 175, 32, img.ColorRgba8(251, 191, 36, 255));

  // Creative Curly Braces `{ 5 }`
  // Left curly brace `{`
  _drawThickLine(image, 190, 220, 165, 220, 6, img.ColorRgba8(255, 255, 255, 255));
  _drawThickLine(image, 165, 220, 165, 256, 6, img.ColorRgba8(255, 255, 255, 255));
  _drawThickLine(image, 165, 256, 145, 256, 6, img.ColorRgba8(255, 255, 255, 255));
  _drawThickLine(image, 165, 256, 165, 292, 6, img.ColorRgba8(255, 255, 255, 255));
  _drawThickLine(image, 165, 292, 190, 292, 6, img.ColorRgba8(255, 255, 255, 255));

  // Center bold "5" / App Icon
  // Horizontal top bar of 5
  _drawThickLine(image, 225, 222, 285, 222, 8, img.ColorRgba8(251, 191, 36, 255));
  // Vertical stem of 5
  _drawThickLine(image, 225, 222, 225, 254, 8, img.ColorRgba8(251, 191, 36, 255));
  // Top curve
  _drawThickLine(image, 225, 254, 280, 254, 8, img.ColorRgba8(251, 191, 36, 255));
  // Right side
  _drawThickLine(image, 280, 254, 280, 290, 8, img.ColorRgba8(251, 191, 36, 255));
  // Bottom curve
  _drawThickLine(image, 280, 290, 220, 290, 8, img.ColorRgba8(251, 191, 36, 255));

  // Right curly brace `}`
  _drawThickLine(image, 322, 220, 347, 220, 6, img.ColorRgba8(255, 255, 255, 255));
  _drawThickLine(image, 347, 220, 347, 256, 6, img.ColorRgba8(255, 255, 255, 255));
  _drawThickLine(image, 347, 256, 367, 256, 6, img.ColorRgba8(255, 255, 255, 255));
  _drawThickLine(image, 347, 256, 347, 292, 6, img.ColorRgba8(255, 255, 255, 255));
  _drawThickLine(image, 347, 292, 322, 292, 6, img.ColorRgba8(255, 255, 255, 255));

  // Android arc dome below
  img.drawCircle(image, x: 256, y: 350, radius: 24, color: img.ColorRgba8(255, 255, 255, 220));
  img.fillRect(image, x1: 220, y1: 350, x2: 292, y2: 375, color: img.ColorRgba8(15, 23, 42, 235));

  return image;
}

// ==========================================
// DRAWING UTILITIES
// ==========================================

void _drawSmoothRoundedRect(img.Image dst, int x1, int y1, int x2, int y2, int r, img.Color color) {
  for (int y = y1; y <= y2; y++) {
    for (int x = x1; x <= x2; x++) {
      if (_isInRoundedRect(x, y, x1, y1, x2, y2, r)) {
        dst.setPixel(x, y, color);
      }
    }
  }
}

void _drawSmoothRoundedRectBorder(img.Image dst, int x1, int y1, int x2, int y2, int r, int stroke, img.Color color) {
  for (int y = y1; y <= y2; y++) {
    for (int x = x1; x <= x2; x++) {
      final insideOuter = _isInRoundedRect(x, y, x1, y1, x2, y2, r);
      final insideInner = _isInRoundedRect(x, y, x1 + stroke, y1 + stroke, x2 - stroke, y2 - stroke, max(0, r - stroke));
      if (insideOuter && !insideInner) {
        dst.setPixel(x, y, color);
      }
    }
  }
}

bool _isInRoundedRect(int x, int y, int x1, int y1, int x2, int y2, int r) {
  if (x < x1 || x > x2 || y < y1 || y > y2) return false;
  // Corners
  if (x < x1 + r && y < y1 + r) {
    final dx = x - (x1 + r);
    final dy = y - (y1 + r);
    return (dx * dx + dy * dy) <= (r * r);
  }
  if (x > x2 - r && y < y1 + r) {
    final dx = x - (x2 - r);
    final dy = y - (y1 + r);
    return (dx * dx + dy * dy) <= (r * r);
  }
  if (x < x1 + r && y > y2 - r) {
    final dx = x - (x1 + r);
    final dy = y - (y2 - r);
    return (dx * dx + dy * dy) <= (r * r);
  }
  if (x > x2 - r && y > y2 - r) {
    final dx = x - (x2 - r);
    final dy = y - (y2 - r);
    return (dx * dx + dy * dy) <= (r * r);
  }
  return true;
}

void _drawThickLine(img.Image dst, int x1, int y1, int x2, int y2, int thickness, img.Color color) {
  final half = thickness ~/ 2;
  for (int dx = -half; dx <= half; dx++) {
    for (int dy = -half; dy <= half; dy++) {
      if (dx * dx + dy * dy <= half * half) {
        img.drawLine(dst, x1: x1 + dx, y1: y1 + dy, x2: x2 + dx, y2: y2 + dy, color: color);
      }
    }
  }
}

void _drawDiamondSpark(img.Image dst, int cx, int cy, int size, img.Color color) {
  for (int y = cy - size; y <= cy + size; y++) {
    for (int x = cx - size; x <= cx + size; x++) {
      final d = (x - cx).abs() + (y - cy).abs();
      if (d <= size) {
        dst.setPixel(x, y, color);
      }
    }
  }
}

void _drawFilledPolygon(img.Image dst, List<Point<int>> points, img.Color color) {
  int minY = points.map((p) => p.y).reduce(min);
  int maxY = points.map((p) => p.y).reduce(max);
  int minX = points.map((p) => p.x).reduce(min);
  int maxX = points.map((p) => p.x).reduce(max);

  minY = max(0, minY);
  maxY = min(dst.height - 1, maxY);
  minX = max(0, minX);
  maxX = min(dst.width - 1, maxX);

  for (int y = minY; y <= maxY; y++) {
    final nodeX = <int>[];
    int j = points.length - 1;
    for (int i = 0; i < points.length; i++) {
      if ((points[i].y < y && points[j].y >= y) || (points[j].y < y && points[i].y >= y)) {
        final x = points[i].x + (y - points[i].y) / (points[j].y - points[i].y) * (points[j].x - points[i].x);
        nodeX.add(x.round());
      }
      j = i;
    }
    nodeX.sort();
    for (int i = 0; i < nodeX.length; i += 2) {
      if (i + 1 < nodeX.length) {
        for (int x = max(minX, nodeX[i]); x <= min(maxX, nodeX[i + 1]); x++) {
          dst.setPixel(x, y, color);
        }
      }
    }
  }
}

void _drawPolygonBorder(img.Image dst, List<Point<int>> points, int stroke, img.Color color) {
  for (int i = 0; i < points.length; i++) {
    final p1 = points[i];
    final p2 = points[(i + 1) % points.length];
    _drawThickLine(dst, p1.x, p1.y, p2.x, p2.y, stroke, color);
  }
}
