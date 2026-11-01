// ignore_for_file: avoid_print
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_web_apkbuilder/features/build_engine/domain/axml_modifier.dart';
import 'package:local_web_apkbuilder/features/code_analyzer/domain/project_code_analyzer.dart';

void main() {
  test('AxmlModifier correctly parses and modifies binary AndroidManifest.xml', () {
    final apkBytes = File('assets/runtime/capacitor_base_runtime.apk').readAsBytesSync();
    final archive = ZipDecoder().decodeBytes(apkBytes);
    final manifestEntry = archive.findFile('AndroidManifest.xml')!;
    final originalBytes = Uint8List.fromList(manifestEntry.content as List<int>);

    // 1. Test reading original metadata
    final originalMeta = AxmlModifier.readManifestMetadata(originalBytes);
    expect(originalMeta.packageId, equals('com.localbuilder.webapp'));
    expect(originalMeta.appName, equals('HTML Web App'));
    expect(originalMeta.versionName, equals('1.0.0'));
    expect(originalMeta.versionCode, equals(1));
    expect(originalMeta.permissions.contains('android.permission.INTERNET'), isTrue);

    // 2. Test modifying manifest with custom values
    final modifiedBytes = AxmlModifier.modifyManifest(
      sourceBytes: originalBytes,
      packageId: 'com.abdul.shoppingapp',
      versionCode: 42,
      versionName: '3.1.4',
      appName: 'My Shopping App',
      approvedPermissions: [
        'android.permission.INTERNET',
        'android.permission.CAMERA',
        'android.permission.ACCESS_FINE_LOCATION',
        'android.permission.POST_NOTIFICATIONS',
      ],
    );

    // 3. Test reading modified metadata back
    final modifiedMeta = AxmlModifier.readManifestMetadata(modifiedBytes);
    expect(modifiedMeta.packageId, equals('com.abdul.shoppingapp'));
    expect(modifiedMeta.appName, equals('My Shopping App'));
    expect(modifiedMeta.versionName, equals('3.1.4'));
    expect(modifiedMeta.versionCode, equals(42));
    expect(modifiedMeta.permissions.contains('android.permission.INTERNET'), isTrue);
    expect(modifiedMeta.permissions.contains('android.permission.CAMERA'), isTrue);
    expect(modifiedMeta.permissions.contains('android.permission.ACCESS_FINE_LOCATION'), isTrue);
    expect(modifiedMeta.permissions.contains('android.permission.POST_NOTIFICATIONS'), isTrue);

    expect(modifiedMeta.permissions.contains('com.abdul.shoppingapp.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'), isTrue);
    expect(modifiedMeta.permissions.length, equals(5));
  });

  test('Check detected permissions on truth or dare directory', () async {
    final dir = Directory(r'd:\truth or dare');
    if (await dir.exists()) {
      final result = await ProjectCodeAnalyzer.analyzeProject(
        sourceDir: dir,
        files: [],
        projectHash: 'test',
      );
      print('TRUTH OR DARE DETECTED PERMISSIONS: ${result.detectedPermissions}');
      print('TRUTH OR DARE FINDINGS: ${result.findings.map((f) => "${f.featureName}: ${f.suggestedPermission}").toList()}');
    }
  });

  test('AxmlModifier excludes unapproved permissions', () {
    final apkBytes = File('assets/runtime/capacitor_base_runtime.apk').readAsBytesSync();
    final archive = ZipDecoder().decodeBytes(apkBytes);
    final manifestEntry = archive.findFile('AndroidManifest.xml')!;
    final originalBytes = Uint8List.fromList(manifestEntry.content as List<int>);

    // Only approve VIBRATE, do not include INTERNET
    final modifiedBytes = AxmlModifier.modifyManifest(
      sourceBytes: originalBytes,
      packageId: 'com.example.offlineapp',
      versionCode: 1,
      versionName: '1.0.0',
      appName: 'Offline App',
      approvedPermissions: [
        'android.permission.VIBRATE',
      ],
    );

    final meta = AxmlModifier.readManifestMetadata(modifiedBytes);
    expect(meta.permissions.contains('android.permission.INTERNET'), isFalse);
    expect(meta.permissions.contains('android.permission.VIBRATE'), isTrue);
    expect(meta.permissions.contains('com.example.offlineapp.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'), isTrue);
    expect(meta.permissions.length, equals(2));
  });
}
