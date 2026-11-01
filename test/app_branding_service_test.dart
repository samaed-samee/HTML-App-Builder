import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_web_apkbuilder/features/app_branding/domain/app_branding_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AppBrandingService has 3 premium options defined', () {
    expect(AppBrandingService.options.length, 3);
    expect(AppBrandingService.options[0].name, 'Electric Fusion');
    expect(AppBrandingService.options[1].name, 'Cyber Shield');
    expect(AppBrandingService.options[2].name, 'Prism Studio');
  });

  test('AppBrandingService saves and loads selected icon index', () async {
    final service = AppBrandingService();
    expect(await service.getSelectedIconIndex(), 0);

    await service.saveSelectedIconIndex(2);
    expect(await service.getSelectedIconIndex(), 2);

    await service.saveSelectedIconIndex(1);
    expect(await service.getSelectedIconIndex(), 1);
  });

  test('AppBrandingService applies selected icon to custom res directory', () async {
    final service = AppBrandingService();
    final tempDir = await Directory.systemTemp.createTemp('branding_test_');

    try {
      final success = await service.applyIconToAndroidLauncher(0, customResDirPath: tempDir.path);
      expect(success, isTrue);

      final anyDpiXml = File('${tempDir.path}/mipmap-anydpi-v26/ic_launcher.xml');
      expect(await anyDpiXml.exists(), isTrue);

      final mdpiFg = File('${tempDir.path}/mipmap-mdpi/ic_launcher_foreground.png');
      expect(await mdpiFg.exists(), isTrue);

      final xxxhdpiLegacy = File('${tempDir.path}/mipmap-xxxhdpi/ic_launcher.png');
      expect(await xxxhdpiLegacy.exists(), isTrue);
    } finally {
      await tempDir.delete(recursive: true);
    }
  });
}

