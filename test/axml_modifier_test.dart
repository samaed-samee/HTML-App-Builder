import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_web_apkbuilder/features/build_engine/domain/axml_modifier.dart';

void main() {
  group('AxmlModifier Tests', () {
    test('Preserves canonical Activity class in DEX while updating Package ID and Custom Permissions', () {
      final bytes = File('assets/runtime/capacitor_base_runtime.apk').readAsBytesSync();
      final archive = ZipDecoder().decodeBytes(bytes);
      final manifestEntry = archive.findFile('AndroidManifest.xml')!;
      final manifestBytes = Uint8List.fromList(manifestEntry.content as List<int>);

      final modified = AxmlModifier.modifyManifest(
        sourceBytes: manifestBytes,
        packageId: 'com.localbuilder.truthordare',
        versionCode: 42,
        versionName: '2.5.0',
        appName: 'Truth or Dare',
        approvedPermissions: [
          'android.permission.INTERNET',
          'android.permission.CAMERA',
        ],
      );

      final meta = AxmlModifier.readManifestMetadata(modified);
      expect(meta.packageId, equals('com.localbuilder.truthordare'));
      expect(meta.versionCode, equals(42));
      expect(meta.versionName, equals('2.5.0'));
      expect(meta.appName, equals('Truth or Dare'));
      expect(meta.permissions, contains('android.permission.INTERNET'));
      expect(meta.permissions, contains('android.permission.CAMERA'));
      expect(meta.permissions, contains('com.localbuilder.truthordare.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'));

      // Check string pool in modified manifest
      final byteData = ByteData.sublistView(modified);
      final headerSize = byteData.getUint16(2, Endian.little);
      int offset = headerSize;
      final stringCount = byteData.getUint32(offset + 8, Endian.little);
      final stringsStart = byteData.getUint32(offset + 20, Endian.little);

      final allStrings = <String>[];
      for (int i = 0; i < stringCount; i++) {
        final strOffset = offset + stringsStart + byteData.getUint32(offset + 28 + (i * 4), Endian.little);
        int p = strOffset;
        int charLen = byteData.getUint16(p, Endian.little);
        p += 2;
        if ((charLen & 0x8000) != 0) {
          charLen = ((charLen & 0x7FFF) << 16) | byteData.getUint16(p, Endian.little);
          p += 2;
        }
        final units = <int>[];
        for (int c = 0; c < charLen; c++) {
          units.add(byteData.getUint16(p, Endian.little));
          p += 2;
        }
        allStrings.add(String.fromCharCodes(units));
      }

      // MainActivity MUST remain com.localbuilder.webapp.MainActivity so classes.dex can resolve it
      expect(allStrings, contains('com.localbuilder.webapp.MainActivity'));
      expect(allStrings, isNot(contains('com.localbuilder.truthordare.MainActivity')));

      // Package and custom permissions/authorities MUST be updated
      expect(allStrings, contains('com.localbuilder.truthordare'));
      expect(allStrings, contains('com.localbuilder.truthordare.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'));
      expect(allStrings, contains('com.localbuilder.truthordare.androidx-startup'));
    });

    test('Injects configChanges and screenOrientation into AndroidManifest.xml', () {
      final bytes = File('assets/runtime/capacitor_base_runtime.apk').readAsBytesSync();
      final archive = ZipDecoder().decodeBytes(bytes);
      final manifestEntry = archive.findFile('AndroidManifest.xml')!;
      final manifestBytes = Uint8List.fromList(manifestEntry.content as List<int>);

      final modified = AxmlModifier.modifyManifest(
        sourceBytes: manifestBytes,
        packageId: 'com.localbuilder.gamesuite',
        versionCode: 1,
        versionName: '1.0.0',
        appName: 'Game Suite',
        orientation: 'landscape',
        approvedPermissions: ['android.permission.INTERNET'],
      );

      final byteData = ByteData.sublistView(modified);
      final headerSize = byteData.getUint16(2, Endian.little);
      int offset = headerSize;
      final stringCount = byteData.getUint32(offset + 8, Endian.little);
      final stringsStart = byteData.getUint32(offset + 20, Endian.little);

      final allStrings = <String>[];
      for (int i = 0; i < stringCount; i++) {
        final strOffset = offset + stringsStart + byteData.getUint32(offset + 28 + (i * 4), Endian.little);
        int p = strOffset;
        int charLen = byteData.getUint16(p, Endian.little);
        p += 2;
        if ((charLen & 0x8000) != 0) {
          charLen = ((charLen & 0x7FFF) << 16) | byteData.getUint16(p, Endian.little);
          p += 2;
        }
        final units = <int>[];
        for (int c = 0; c < charLen; c++) {
          units.add(byteData.getUint16(p, Endian.little));
          p += 2;
        }
        allStrings.add(String.fromCharCodes(units));
      }

      // configChanges and screenOrientation must be in the string pool
      expect(allStrings, contains('configChanges'));
      expect(allStrings, contains('screenOrientation'));
    });
  });
}

