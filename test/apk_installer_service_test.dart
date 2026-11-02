import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_web_apkbuilder/features/build_engine/domain/apk_installer_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ApkInstallerService Tests', () {
    test('canRequestPackageInstalls returns false on desktop host', () async {
      final allowed = await ApkInstallerService.canRequestPackageInstalls();
      expect(allowed, isFalse);
    });

    test('installApk handles non-existent file cleanly', () async {
      final result = await ApkInstallerService.installApk('C:\\non_existent_path.apk');
      expect(result.isSuccess, isFalse);
      expect(result.error, anyOf(contains('only supported on Android'), contains('not found')));
    });

    test('saveToDownloads throws FileSystemException when source file does not exist', () async {
      expect(
        () => ApkInstallerService.saveToDownloads(
          sourcePath: 'C:\\fake_directory_404\\missing.apk',
          fileName: 'missing.apk',
        ),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('saveToDownloads handles non-Android platform gracefully with existing file', () async {
      final tempDir = await Directory.systemTemp.createTemp('apk_save_test_');
      final fakeApk = File('${tempDir.path}/test_app.apk');
      await fakeApk.writeAsString('PK mock apk content');

      // On desktop host, without UI interaction, FilePicker returns null
      final result = await ApkInstallerService.saveToDownloads(
        sourcePath: fakeApk.path,
        fileName: 'test_app.apk',
      );

      // Null or path is returned without crashing
      expect(result == null || result.isNotEmpty, isTrue);

      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
  });
}
