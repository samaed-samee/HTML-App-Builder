import 'dart:typed_data';

/// Metadata extracted from a compiled Android binary XML (AXML) manifest.
class AxmlMetadata {
  final String packageId;
  final String appName;
  final String versionName;
  final int versionCode;
  final List<String> permissions;

  const AxmlMetadata({
    required this.packageId,
    required this.appName,
    required this.versionName,
    required this.versionCode,
    required this.permissions,
  });

  @override
  String toString() {
    return 'AxmlMetadata(package: $packageId, appName: "$appName", version: $versionName ($versionCode), permissions: $permissions)';
  }
}

/// Dynamic parser and binary editor for compiled Android binary XML (AXML) manifests.
/// Enables full on-device customization of package ID, app name, version code,
/// version name, and permissions without needing an Android SDK or Gradle on the phone.
class AxmlModifier {
  static const int _resXmlType = 0x0003;
  static const int _resStringPoolType = 0x0001;
  static const int _resXmlStartElement = 0x0102;
  static const int _resXmlEndElement = 0x0103;
  static const int _resXmlResourceMap = 0x0180;

  /// Inspects and parses metadata directly from compiled binary AndroidManifest.xml bytes.
  static AxmlMetadata readManifestMetadata(Uint8List sourceBytes) {
    if (sourceBytes.length < 8) {
      throw FormatException('Invalid AXML file: too small (${sourceBytes.length} bytes)');
    }

    final byteData = ByteData.sublistView(sourceBytes);
    final magic = byteData.getUint16(0, Endian.little);
    if (magic != _resXmlType) {
      throw FormatException('Invalid AXML magic: 0x${magic.toRadixString(16)} (expected 0x0003)');
    }

    final headerSize = byteData.getUint16(2, Endian.little);
    int offset = headerSize;

    // 1. Read StringPool
    final poolType = byteData.getUint16(offset, Endian.little);
    if (poolType != _resStringPoolType) {
      throw FormatException('Expected StringPool at offset $offset');
    }

    final poolSize = byteData.getUint32(offset + 4, Endian.little);
    final stringCount = byteData.getUint32(offset + 8, Endian.little);
    final flags = byteData.getUint32(offset + 16, Endian.little);
    final isUtf8 = (flags & (1 << 8)) != 0;
    final stringsStart = byteData.getUint32(offset + 20, Endian.little);

    final strings = <String>[];
    for (int i = 0; i < stringCount; i++) {
      final strOffset = offset + stringsStart + byteData.getUint32(offset + 28 + (i * 4), Endian.little);
      strings.add(_readPoolString(byteData, strOffset, isUtf8));
    }

    // 2. Scan XML tags
    String packageId = '';
    String appName = '';
    String versionName = '';
    int versionCode = 0;
    final permissions = <String>[];

    int readOffset = headerSize + poolSize;
    while (readOffset < sourceBytes.length) {
      final cType = byteData.getUint16(readOffset, Endian.little);
      final cSize = byteData.getUint32(readOffset + 4, Endian.little);

      if (cType == _resXmlStartElement) {
        final nameIdx = byteData.getInt32(readOffset + 20, Endian.little);
        final tagName = (nameIdx >= 0 && nameIdx < strings.length) ? strings[nameIdx] : '';

        final attrStart = byteData.getUint16(readOffset + 24, Endian.little);
        final attrSize = byteData.getUint16(readOffset + 26, Endian.little);
        final attrCount = byteData.getUint16(readOffset + 28, Endian.little);

        if (tagName == 'manifest') {
          for (int a = 0; a < attrCount; a++) {
            final aOffset = readOffset + 16 + attrStart + (a * attrSize);
            final aNameIdx = byteData.getInt32(aOffset + 4, Endian.little);
            final aName = (aNameIdx >= 0 && aNameIdx < strings.length) ? strings[aNameIdx] : '';
            final rawValIdx = byteData.getInt32(aOffset + 8, Endian.little);
            final typedVal = byteData.getUint32(aOffset + 16, Endian.little);

            if (aName == 'package') {
              if (rawValIdx >= 0 && rawValIdx < strings.length) {
                packageId = strings[rawValIdx];
              }
            } else if (aName == 'versionName') {
              if (rawValIdx >= 0 && rawValIdx < strings.length) {
                versionName = strings[rawValIdx];
              }
            } else if (aName == 'versionCode') {
              versionCode = typedVal;
            }
          }
        } else if (tagName == 'application') {
          for (int a = 0; a < attrCount; a++) {
            final aOffset = readOffset + 16 + attrStart + (a * attrSize);
            final aNameIdx = byteData.getInt32(aOffset + 4, Endian.little);
            final aName = (aNameIdx >= 0 && aNameIdx < strings.length) ? strings[aNameIdx] : '';
            final rawValIdx = byteData.getInt32(aOffset + 8, Endian.little);

            if (aName == 'label') {
              if (rawValIdx >= 0 && rawValIdx < strings.length) {
                appName = strings[rawValIdx];
              }
            }
          }
        } else if (tagName == 'uses-permission') {
          for (int a = 0; a < attrCount; a++) {
            final aOffset = readOffset + 16 + attrStart + (a * attrSize);
            final aNameIdx = byteData.getInt32(aOffset + 4, Endian.little);
            final aName = (aNameIdx >= 0 && aNameIdx < strings.length) ? strings[aNameIdx] : '';
            final rawValIdx = byteData.getInt32(aOffset + 8, Endian.little);

            if (aName == 'name') {
              if (rawValIdx >= 0 && rawValIdx < strings.length) {
                permissions.add(strings[rawValIdx]);
              }
            }
          }
        }
      }

      readOffset += cSize;
    }

    return AxmlMetadata(
      packageId: packageId,
      appName: appName,
      versionName: versionName,
      versionCode: versionCode,
      permissions: permissions,
    );
  }

  /// Transforms a compiled binary AndroidManifest.xml:
  /// - Sets the package name and updates dynamic authorities/permissions
  /// - Sets the version code and version name
  /// - Sets the application launcher label (app name)
  /// - Replaces or inserts approved `<uses-permission>` elements
  static Uint8List modifyManifest({
    required Uint8List sourceBytes,
    required String packageId,
    required int versionCode,
    required String versionName,
    required String appName,
    required List<String> approvedPermissions,
    String orientation = 'unspecified',
    bool isDebug = false,
    bool usesCleartextTraffic = false,
    bool allowBackup = false,
  }) {
    final byteData = ByteData.sublistView(sourceBytes);
    final headerSize = byteData.getUint16(2, Endian.little);

    // 1. Read existing StringPool
    int offset = headerSize;
    final chunkType = byteData.getUint16(offset, Endian.little);
    if (chunkType != _resStringPoolType) {
      throw FormatException('First chunk must be StringPool (type 0x0001), got 0x${chunkType.toRadixString(16)}');
    }

    final oldPoolSize = byteData.getUint32(offset + 4, Endian.little);
    final oldStringCount = byteData.getUint32(offset + 8, Endian.little);
    final flags = byteData.getUint32(offset + 16, Endian.little);
    final isUtf8 = (flags & (1 << 8)) != 0;
    final oldStringsStart = byteData.getUint32(offset + 20, Endian.little);

    final oldStrings = <String>[];
    for (int i = 0; i < oldStringCount; i++) {
      final strOffset = offset + oldStringsStart + byteData.getUint32(offset + 28 + (i * 4), Endian.little);
      oldStrings.add(_readPoolString(byteData, strOffset, isUtf8));
    }

    // 2. Build new strings list
    final newStrings = List<String>.from(oldStrings);

    // Identify old package prefix, version, and app name
    String oldPackagePrefix = 'com.localbuilder.webapp';
    for (final s in oldStrings) {
      if (s.contains('.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION')) {
        oldPackagePrefix = s.replaceAll('.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION', '');
        break;
      }
    }

    for (int i = 0; i < newStrings.length; i++) {
      final s = newStrings[i];
      if (s == oldPackagePrefix) {
        newStrings[i] = packageId;
      } else if (s == '$oldPackagePrefix.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION' ||
          s.endsWith('.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION')) {
        newStrings[i] = '$packageId.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION';
      } else if (s == '$oldPackagePrefix.androidx-startup' ||
          s.endsWith('.androidx-startup')) {
        newStrings[i] = '$packageId.androidx-startup';
      } else if (s == '1.0.0') {
        newStrings[i] = versionName;
      } else if (s == 'Local Web App' || s == 'HTML Web App') {
        newStrings[i] = appName;
      }
      // Note: We intentionally do NOT rename the compiled activity class (com.localbuilder.webapp.MainActivity).
      // The Java/Kotlin bytecode in classes.dex has the compiled class com.localbuilder.webapp.MainActivity.
      // In Android, manifest package="<packageId>" defines the application ID, while <activity android:name="...">
      // can reference any class in DEX. Keeping it matching classes.dex avoids ClassNotFoundException.
    }

    // Register approved permissions in the StringPool
    final permIndices = <String, int>{};
    for (final perm in approvedPermissions) {
      int idx = newStrings.indexOf(perm);
      if (idx == -1) {
        idx = newStrings.length;
        newStrings.add(perm);
      }
      permIndices[perm] = idx;
    }

    // Ensure configChanges, screenOrientation and windowSoftInputMode are in
    // the StringPool
    if (!newStrings.contains('configChanges')) {
      newStrings.add('configChanges');
    }
    if (!newStrings.contains('screenOrientation')) {
      newStrings.add('screenOrientation');
    }
    if (!newStrings.contains('windowSoftInputMode')) {
      newStrings.add('windowSoftInputMode');
    }
    // Application-level attributes may be INJECTED when a template does not
    // declare them (e.g. the bare ZIP runtime has no allowBackup attribute).
    // Their pool strings must exist BEFORE the resource-map chunk is processed
    // — the resource map maps pool index -> android resource id, and without
    // that id Android silently ignores the injected attribute.
    if (!newStrings.contains('usesCleartextTraffic')) {
      newStrings.add('usesCleartextTraffic');
    }
    if (!newStrings.contains('allowBackup')) {
      newStrings.add('allowBackup');
    }

    // 3. Serialize new UTF-16 StringPool
    final strOffsets = <int>[];
    final strDataBytes = BytesBuilder();
    for (final str in newStrings) {
      strOffsets.add(strDataBytes.length);
      final len = str.length;
      final lenBytes = ByteData(2)..setUint16(0, len, Endian.little);
      strDataBytes.add(lenBytes.buffer.asUint8List());
      for (int c = 0; c < len; c++) {
        final charByte = ByteData(2)..setUint16(0, str.codeUnitAt(c), Endian.little);
        strDataBytes.add(charByte.buffer.asUint8List());
      }
      // 2-byte null terminator
      strDataBytes.add([0x00, 0x00]);
    }

    // 4-byte alignment
    while (strDataBytes.length % 4 != 0) {
      strDataBytes.addByte(0x00);
    }

    final newStringsData = strDataBytes.toBytes();
    final newHeaderStringsStart = 28 + (newStrings.length * 4);
    final newPoolTotalSize = newHeaderStringsStart + newStringsData.length;

    final newPoolHeader = ByteData(28);
    newPoolHeader.setUint16(0, _resStringPoolType, Endian.little);
    newPoolHeader.setUint16(2, 0x001C, Endian.little); // Header size
    newPoolHeader.setUint32(4, newPoolTotalSize, Endian.little);
    newPoolHeader.setUint32(8, newStrings.length, Endian.little);
    newPoolHeader.setUint32(12, 0, Endian.little); // styleCount = 0
    newPoolHeader.setUint32(16, 0, Endian.little); // flags = UTF-16
    newPoolHeader.setUint32(20, newHeaderStringsStart, Endian.little);
    newPoolHeader.setUint32(24, 0, Endian.little); // stylesStart = 0

    final newPoolBytes = BytesBuilder();
    newPoolBytes.add(newPoolHeader.buffer.asUint8List());
    for (final off in strOffsets) {
      final offData = ByteData(4)..setUint32(0, off, Endian.little);
      newPoolBytes.add(offData.buffer.asUint8List());
    }
    newPoolBytes.add(newStringsData);

    // 4. Read remaining chunks
    int readOffset = headerSize + oldPoolSize;
    final chunks = <Uint8List>[];

    Uint8List? usesPermStartTemplate;
    Uint8List? usesPermEndTemplate;
    final existingPermsFound = <String>{};
    bool keepCurrentTag = true;

    while (readOffset < sourceBytes.length) {
      final cType = byteData.getUint16(readOffset, Endian.little);
      final cSize = byteData.getUint32(readOffset + 4, Endian.little);
      final cBytes = Uint8List.fromList(sourceBytes.sublist(readOffset, readOffset + cSize));

      if (cType == _resXmlStartElement) {
        final nameIdx = ByteData.sublistView(cBytes).getInt32(20, Endian.little);
        final tagName = (nameIdx >= 0 && nameIdx < oldStrings.length) ? oldStrings[nameIdx] : '';

        if (tagName == 'manifest') {
          // Update versionCode in manifest attributes
          final mData = ByteData.sublistView(cBytes);
          final attrStart = mData.getUint16(24, Endian.little);
          final attrSize = mData.getUint16(26, Endian.little);
          final attrCount = mData.getUint16(28, Endian.little);

          for (int a = 0; a < attrCount; a++) {
            final aOffset = 16 + attrStart + (a * attrSize);
            final aNameIdx = mData.getInt32(aOffset + 4, Endian.little);
            final aName = (aNameIdx >= 0 && aNameIdx < oldStrings.length) ? oldStrings[aNameIdx] : '';
            if (aName == 'versionCode') {
              mData.setUint32(aOffset + 16, versionCode, Endian.little);
            }
          }
          keepCurrentTag = true;
          chunks.add(cBytes);
        } else if (tagName == 'uses-permission') {
          usesPermStartTemplate ??= Uint8List.fromList(cBytes);
          // Read permission name from attribute
          final pData = ByteData.sublistView(cBytes);
          final attrStart = pData.getUint16(24, Endian.little);
          final pOffset = 16 + attrStart;
          final pValIdx = pData.getInt32(pOffset + 8, Endian.little);
          final pName = (pValIdx >= 0 && pValIdx < oldStrings.length) ? oldStrings[pValIdx] : '';

          // Keep internal signature permissions (e.g. DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION)
          final isInternalPermission = pName.contains('DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION');

          if (isInternalPermission || approvedPermissions.contains(pName)) {
            existingPermsFound.add(pName);
            keepCurrentTag = true;
            chunks.add(cBytes);
          } else {
            // Omit unapproved permission START chunk
            keepCurrentTag = false;
          }
        } else if (tagName == 'application') {
          // Adjust debuggable attribute: false (0x0) for signed/release, true (0xffffffff) for debug.
          // Also set usesCleartextTraffic (URL-based web apps with http:// sites) and
          // allowBackup (cloud backup toggle) — attributes missing from the
          // template are injected further down.
          final appData = ByteData.sublistView(cBytes);
          final attrStart = appData.getUint16(24, Endian.little);
          final attrSize = appData.getUint16(26, Endian.little);
          final attrCount = appData.getUint16(28, Endian.little);

          bool cleartextAttrFound = false;
          bool backupAttrFound = false;
          for (int a = 0; a < attrCount; a++) {
            final aOffset = 16 + attrStart + (a * attrSize);
            final aNameIdx = appData.getInt32(aOffset + 4, Endian.little);
            final aName = (aNameIdx >= 0 && aNameIdx < oldStrings.length) ? oldStrings[aNameIdx] : '';
            if (aName == 'debuggable') {
              // 0x12 is TYPE_INT_BOOLEAN: 0x00000000 = false, 0xffffffff = true
              appData.setUint32(aOffset + 16, isDebug ? 0xffffffff : 0x00000000, Endian.little);
            } else if (aName == 'usesCleartextTraffic') {
              cleartextAttrFound = true;
              appData.setUint32(aOffset + 16, usesCleartextTraffic ? 0xffffffff : 0x00000000, Endian.little);
            } else if (aName == 'allowBackup') {
              // Security & privacy toggle: cloud backup joins only when the
              // user enables it. Templates that declare the attribute are
              // rewritten in place.
              backupAttrFound = true;
              appData.setUint32(aOffset + 16, allowBackup ? 0xffffffff : 0x00000000, Endian.little);
            }
          }

          // Inject missing application attributes. ALL pending injections are
          // combined into ONE chunk rebuild — appending twice would leave the
          // declared attribute count/size inconsistent.
          final androidNsIdx = newStrings.indexOf('http://schemas.android.com/apk/res/android');
          final pending = <List<int>>[]; // [nameIndex, dataType, value]
          if (usesCleartextTraffic && !cleartextAttrFound && androidNsIdx != -1) {
            final cleartextNameIdx = newStrings.indexOf('usesCleartextTraffic');
            if (cleartextNameIdx != -1) {
              pending.add([cleartextNameIdx, 0x12, 0xffffffff]); // TYPE_INT_BOOLEAN, true
            }
          }
          if (!backupAttrFound && androidNsIdx != -1) {
            final backupNameIdx = newStrings.indexOf('allowBackup');
            if (backupNameIdx != -1) {
              // Inject ALWAYS when absent: Android's framework default for a
              // missing allowBackup is TRUE, and this toggle defaults OFF.
              pending.add([backupNameIdx, 0x12, allowBackup ? 0xffffffff : 0x00000000]);
            }
          }
          if (pending.isNotEmpty) {
            final newAttrBytes = BytesBuilder();
            for (final p in pending) {
              final newAttr = ByteData(20);
              newAttr.setInt32(0, androidNsIdx, Endian.little);
              newAttr.setInt32(4, p[0], Endian.little);
              newAttr.setInt32(8, -1, Endian.little);
              newAttr.setUint16(12, 0x0008, Endian.little);
              newAttr.setUint8(14, 0x00);
              newAttr.setUint8(15, p[1]);
              newAttr.setUint32(16, p[2], Endian.little);
              newAttrBytes.add(newAttr.buffer.asUint8List());
            }
            final newChunkSize = cBytes.length + (pending.length * 20);
            final newChunk = BytesBuilder();
            newChunk.add(cBytes);
            newChunk.add(newAttrBytes.toBytes());
            final newChunkBytes = newChunk.toBytes();
            final newView = ByteData.sublistView(newChunkBytes);
            newView.setUint32(4, newChunkSize, Endian.little);
            newView.setUint16(28, attrCount + pending.length, Endian.little);
            keepCurrentTag = true;
            chunks.add(newChunkBytes);
            // Advance past the original chunk BEFORE continuing: a bare
            // `continue` skips the loop's readOffset increment at the bottom
            // and spins forever (ZIP builds then hang at the manifest step).
            readOffset += cSize;
            continue;
          }
          keepCurrentTag = true;
          chunks.add(cBytes);
        } else if (tagName == 'activity') {
          final mData = ByteData.sublistView(cBytes);
          final oldAttrCount = mData.getUint16(28, Endian.little);
          final actAttrStart = mData.getUint16(24, Endian.little);
          final actAttrSize = mData.getUint16(26, Endian.little);

          final androidNsIdx = newStrings.indexOf('http://schemas.android.com/apk/res/android');
          final configChangesNameIdx = newStrings.indexOf('configChanges');
          final screenOrientationNameIdx = newStrings.indexOf('screenOrientation');
          final windowSoftInputNameIdx = newStrings.indexOf('windowSoftInputMode');

          int orientVal = -1; // unspecified
          if (orientation == 'landscape') {
            orientVal = 0; // SCREEN_ORIENTATION_LANDSCAPE
          } else if (orientation == 'portrait') {
            orientVal = 1; // SCREEN_ORIENTATION_PORTRAIT
          } else if (orientation == 'auto' || orientation == 'sensor') {
            orientVal = 4; // SCREEN_ORIENTATION_SENSOR
          }

          // If the template already declares these attributes (e.g. the website runtime),
          // update them in place. Appending duplicates would be ambiguous, and attribute
          // names outside the compiled resource map are ignored by Android.
          bool hasConfigChanges = false;
          bool hasScreenOrientation = false;
          bool hasSoftInput = false;
          for (int a = 0; a < oldAttrCount; a++) {
            final aOffset = 16 + actAttrStart + (a * actAttrSize);
            final aNameIdx = mData.getInt32(aOffset + 4, Endian.little);
            final aName = (aNameIdx >= 0 && aNameIdx < oldStrings.length) ? oldStrings[aNameIdx] : '';
            if (aName == 'configChanges') {
              hasConfigChanges = true;
            } else if (aName == 'screenOrientation') {
              hasScreenOrientation = true;
              mData.setInt32(aOffset + 8, -1, Endian.little);
              mData.setInt32(aOffset + 16, orientVal, Endian.little);
            } else if (aName == 'windowSoftInputMode') {
              hasSoftInput = true;
              mData.setInt32(aOffset + 8, -1, Endian.little);
              mData.setInt32(aOffset + 16, 0x10, Endian.little); // SOFT_INPUT_ADJUST_RESIZE
            }
          }

          final newAttrBytes = BytesBuilder();
          int addedAttrs = 0;

          // 1. configChanges: prevent activity reload and HTML reset on rotation
          if (!hasConfigChanges && configChangesNameIdx != -1 && androidNsIdx != -1) {
            final attrData = ByteData(20);
            attrData.setInt32(0, androidNsIdx, Endian.little);
            attrData.setInt32(4, configChangesNameIdx, Endian.little);
            attrData.setInt32(8, -1, Endian.little); // rawValue
            attrData.setUint16(12, 0x0008, Endian.little); // size
            attrData.setUint8(14, 0x00);
            attrData.setUint8(15, 0x11); // TYPE_INT_HEX
            attrData.setUint32(16, 0x00002FB4, Endian.little); // orientation|screenSize|keyboardHidden...
            newAttrBytes.add(attrData.buffer.asUint8List());
            addedAttrs++;
          }

          // 2. screenOrientation: landscape, portrait, or sensor/auto
          if (!hasScreenOrientation && screenOrientationNameIdx != -1 && androidNsIdx != -1) {
            final attrData = ByteData(20);
            attrData.setInt32(0, androidNsIdx, Endian.little);
            attrData.setInt32(4, screenOrientationNameIdx, Endian.little);
            attrData.setInt32(8, -1, Endian.little); // rawValue
            attrData.setUint16(12, 0x0008, Endian.little);
            attrData.setUint8(14, 0x00);
            attrData.setUint8(15, 0x10); // TYPE_INT_DEC
            attrData.setInt32(16, orientVal, Endian.little);
            newAttrBytes.add(attrData.buffer.asUint8List());
            addedAttrs++;
          }

          // 3. windowSoftInputMode: resize (not pan) when the keyboard opens.
          //    adjustUnspecified lets every device choose its own behaviour;
          //    adjustResize always shrinks the window, which is exactly what
          //    the web page's visualViewport keyboard handling expects.
          if (!hasSoftInput && windowSoftInputNameIdx != -1 && androidNsIdx != -1) {
            final attrData = ByteData(20);
            attrData.setInt32(0, androidNsIdx, Endian.little);
            attrData.setInt32(4, windowSoftInputNameIdx, Endian.little);
            attrData.setInt32(8, -1, Endian.little); // rawValue
            attrData.setUint16(12, 0x0008, Endian.little);
            attrData.setUint8(14, 0x00);
            attrData.setUint8(15, 0x10); // TYPE_INT_DEC
            attrData.setInt32(16, 0x10, Endian.little); // SOFT_INPUT_ADJUST_RESIZE
            newAttrBytes.add(attrData.buffer.asUint8List());
            addedAttrs++;
          }

          final newChunkTotalSize = cSize + (addedAttrs * 20);
          final updatedChunk = BytesBuilder();
          updatedChunk.add(cBytes);
          updatedChunk.add(newAttrBytes.toBytes());
          final updatedChunkBytes = updatedChunk.toBytes();
          final updatedView = ByteData.sublistView(updatedChunkBytes);
          updatedView.setUint32(4, newChunkTotalSize, Endian.little);
          updatedView.setUint16(28, oldAttrCount + addedAttrs, Endian.little);

          keepCurrentTag = true;
          chunks.add(updatedChunkBytes);
        } else {
          keepCurrentTag = true;
          chunks.add(cBytes);
        }
      } else if (cType == _resXmlEndElement) {
        final nameIdx = ByteData.sublistView(cBytes).getInt32(20, Endian.little);
        final tagName = (nameIdx >= 0 && nameIdx < oldStrings.length) ? oldStrings[nameIdx] : '';

        if (tagName == 'uses-permission') {
          usesPermEndTemplate ??= Uint8List.fromList(cBytes);
          // Only add matching END tag if the START tag was kept!
          if (keepCurrentTag) {
            chunks.add(cBytes);
          }
          keepCurrentTag = true;
        } else {
          chunks.add(cBytes);
        }
      } else if (cType == _resXmlResourceMap) {
        // Attribute NAMES appended to the pool are only honoured by Android
        // when the resource map carries their android resource id — extend
        // the map to cover the appended activity attributes (ids verified
        // against an aapt-compiled runtime manifest).
        const targets = <String, int>{
          'configChanges': 0x0101001f,
          'screenOrientation': 0x0101001e,
          'windowSoftInputMode': 0x0101022b,
          // usesCleartextTraffic: the id the framework/aapt actually assigns
          // (verified against the compiled website template's resource map).
          'usesCleartextTraffic': 0x010104ec,
          'allowBackup': 0x01010280,
        };
        final cData = ByteData.sublistView(cBytes);
        final mHdr = cData.getUint16(2, Endian.little);
        final mSize = cData.getUint32(4, Endian.little);
        final mapCount = (mSize - mHdr) ~/ 4;
        final needed = <int, int>{};
        int maxNeeded = -1;
        targets.forEach((name, id) {
          final idx = newStrings.indexOf(name);
          if (idx != -1 && idx >= mapCount) {
            needed[idx] = id;
            if (idx > maxNeeded) maxNeeded = idx;
          }
        });
        if (needed.isEmpty) {
          chunks.add(cBytes);
        } else {
          final ext = BytesBuilder();
          ext.add(cBytes.sublist(0, mHdr + mapCount * 4));
          for (int i = mapCount; i <= maxNeeded; i++) {
            final e = ByteData(4)..setUint32(0, needed[i] ?? 0, Endian.little);
            ext.add(e.buffer.asUint8List());
          }
          final out = ext.toBytes();
          ByteData.sublistView(out).setUint32(4, mHdr + (maxNeeded + 1) * 4, Endian.little);
          chunks.add(out);
        }
      } else {
        chunks.add(cBytes);
      }

      readOffset += cSize;
    }

    // 5. Insert new <uses-permission> tags for approved permissions not yet in manifest
    int insertIndex = -1;
    for (int i = 0; i < chunks.length; i++) {
      final c = chunks[i];
      final cType = ByteData.sublistView(c).getUint16(0, Endian.little);
      if (cType == _resXmlStartElement) {
        final nameIdx = ByteData.sublistView(c).getInt32(20, Endian.little);
        final tagName = (nameIdx >= 0 && nameIdx < oldStrings.length) ? oldStrings[nameIdx] : '';
        if (tagName == 'application') {
          insertIndex = i;
          break;
        }
      }
    }

    if (insertIndex != -1 && usesPermStartTemplate != null && usesPermEndTemplate != null) {
      final addedChunks = <Uint8List>[];
      for (final perm in approvedPermissions) {
        if (existingPermsFound.contains(perm)) continue;

        final permIdx = permIndices[perm]!;

        // Clone start tag
        final newStart = Uint8List.fromList(usesPermStartTemplate);
        final newStartData = ByteData.sublistView(newStart);
        // Attribute 0 value offset: 16 + attrStart(20) = 36
        // rawValue is at 36 + 8 = 44
        // typedValue.data is at 36 + 16 = 52
        newStartData.setInt32(44, permIdx, Endian.little);
        newStartData.setInt32(52, permIdx, Endian.little);

        // Clone end tag
        final newEnd = Uint8List.fromList(usesPermEndTemplate);

        addedChunks.add(newStart);
        addedChunks.add(newEnd);
      }
      chunks.insertAll(insertIndex, addedChunks);
    }

    // 6. Assemble final binary XML
    final totalFileSize = 8 + newPoolBytes.length + chunks.fold<int>(0, (sum, c) => sum + c.length);

    final fileHeader = ByteData(8);
    fileHeader.setUint16(0, _resXmlType, Endian.little);
    fileHeader.setUint16(2, 0x0008, Endian.little);
    fileHeader.setUint32(4, totalFileSize, Endian.little);

    final finalResult = BytesBuilder();
    finalResult.add(fileHeader.buffer.asUint8List());
    finalResult.add(newPoolBytes.toBytes());
    for (final c in chunks) {
      finalResult.add(c);
    }

    return finalResult.toBytes();
  }

  static String _readPoolString(ByteData byteData, int offset, bool isUtf8) {
    int p = offset;
    if (isUtf8) {
      int len = byteData.getUint8(p);
      p++;
      if ((len & 0x80) != 0) {
        len = ((len & 0x7F) << 8) | byteData.getUint8(p);
        p++;
      }
      int byteLen = byteData.getUint8(p);
      p++;
      if ((byteLen & 0x80) != 0) {
        byteLen = ((byteLen & 0x7F) << 8) | byteData.getUint8(p);
        p++;
      }
      final units = <int>[];
      for (int c = 0; c < byteLen; c++) {
        units.add(byteData.getUint8(p));
        p++;
      }
      return String.fromCharCodes(units);
    } else {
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
      return String.fromCharCodes(units);
    }
  }
}
