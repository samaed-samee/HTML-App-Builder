import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:local_web_apkbuilder/features/customization/domain/app_icon_generator.dart';

void main() {
  test('AppIconGenerator generates adaptive and legacy mipmaps with autocrop', () async {
    // Create a 200x200 test image with 20px transparent border and 10px white border
    final testImg = img.Image(width: 200, height: 200, numChannels: 4);
    // Fill inner 140x140 with cyan
    for (int y = 30; y < 170; y++) {
      for (int x = 30; x < 170; x++) {
        testImg.setPixelRgba(x, y, 0, 200, 255, 255);
      }
    }

    final pngBytes = img.encodePng(testImg);
    final results = AppIconGenerator.generateMipmapBytes(pngBytes);

    expect(results.containsKey('mipmap-anydpi-v26/ic_launcher.xml'), isTrue);
    expect(results.containsKey('mipmap-anydpi-v26/ic_launcher_round.xml'), isTrue);
    expect(results.containsKey('mipmap-mdpi/ic_launcher.png'), isTrue);
    expect(results.containsKey('mipmap-mdpi/ic_launcher_round.png'), isTrue);
    expect(results.containsKey('mipmap-mdpi/ic_launcher_foreground.png'), isTrue);
    expect(results.containsKey('mipmap-mdpi/ic_launcher_background.png'), isTrue);
    expect(results.containsKey('mipmap-xxxhdpi/ic_launcher.png'), isTrue);
    expect(results.containsKey('mipmap-xxxhdpi/ic_launcher_foreground.png'), isTrue);

    // Verify dimensions
    final mdpiFg = img.decodePng(results['mipmap-mdpi/ic_launcher_foreground.png']!)!;
    expect(mdpiFg.width, 108);
    expect(mdpiFg.height, 108);

    final xxxhdpiFg = img.decodePng(results['mipmap-xxxhdpi/ic_launcher_foreground.png']!)!;
    expect(xxxhdpiFg.width, 432);
    expect(xxxhdpiFg.height, 432);

    final xxxhdpiLegacy = img.decodePng(results['mipmap-xxxhdpi/ic_launcher.png']!)!;
    expect(xxxhdpiLegacy.width, 192);
    expect(xxxhdpiLegacy.height, 192);
  });
}

