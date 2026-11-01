import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_web_apkbuilder/core/security/zip_safety_validator.dart';

void main() {
  group('ZipSafetyValidator Tests', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('zip_safety_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('accepts safe archive files and extracts cleanly', () async {
      final archive = Archive();
      final fileData = '<html><body>Safe content</body></html>'.codeUnits;
      archive.addFile(ArchiveFile('index.html', fileData.length, fileData));

      // Should not throw
      await ZipSafetyValidator.safelyExtract(archive, tempDir);

      final extractedFile = File('${tempDir.path}/index.html');
      expect(await extractedFile.exists(), isTrue);
      expect(await extractedFile.readAsString(), contains('Safe content'));
    });

    test('blocks Zip Slip / path traversal with ..', () async {
      final archive = Archive();
      final maliciousData = 'evil content'.codeUnits;
      archive.addFile(ArchiveFile('../outside.txt', maliciousData.length, maliciousData));

      expect(
        () => ZipSafetyValidator.validateArchive(archive, tempDir),
        throwsA(isA<ZipSecurityException>()),
      );
    });

    test('blocks absolute path traversal', () async {
      final archive = Archive();
      final maliciousData = 'root escape'.codeUnits;
      archive.addFile(ArchiveFile('/etc/passwd', maliciousData.length, maliciousData));

      expect(
        () => ZipSafetyValidator.validateArchive(archive, tempDir),
        throwsA(isA<ZipSecurityException>()),
      );
    });
  });
}

