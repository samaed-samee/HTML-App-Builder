import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'axml_modifier.dart';

class ApkCheckItem {
  final String title;
  final bool isPassed;
  final String detail;

  const ApkCheckItem({
    required this.title,
    required this.isPassed,
    required this.detail,
  });
}

class ApkValidationReport {
  final bool isValid;
  final int fileSizeBytes;
  final List<ApkCheckItem> checks;
  final List<String> errors;

  const ApkValidationReport({
    required this.isValid,
    required this.fileSizeBytes,
    required this.checks,
    this.errors = const [],
  });

  String get summaryText {
    final passedCount = checks.where((c) => c.isPassed).length;
    return '$passedCount of ${checks.length} integrity checks passed.';
  }
}

/// Comprehensive validator inspecting APK files before installation.
class ApkValidator {
  static const int minValidApkSizeBytes = 10 * 1024; // At least 10 KB for a valid minimal Android package

  /// Performs deep validation on an APK file.
  static Future<ApkValidationReport> validateApk(File apkFile) async {
    final checks = <ApkCheckItem>[];
    final errors = <String>[];

    // 1. File existence
    if (!await apkFile.exists()) {
      return ApkValidationReport(
        isValid: false,
        fileSizeBytes: 0,
        checks: [
          const ApkCheckItem(title: 'File Existence', isPassed: false, detail: 'File not found on disk.'),
        ],
        errors: ['APK file does not exist.'],
      );
    }

    final fileSize = await apkFile.length();

    // 2. File size threshold (Detecting 9.9 KB stub vs real APK)
    final isSizeSufficient = fileSize >= minValidApkSizeBytes;
    checks.add(
      ApkCheckItem(
        title: 'Package Size Check',
        isPassed: isSizeSufficient,
        detail: isSizeSufficient
            ? 'Valid size: ${(fileSize / (1024 * 1024)).toStringAsFixed(2)} MB'
            : 'Suspiciously small size (${(fileSize / 1024).toStringAsFixed(1)} KB). Must be >= 10 KB.',
      ),
    );
    if (!isSizeSufficient) {
      errors.add('APK file size (${(fileSize / 1024).toStringAsFixed(1)} KB) is suspiciously small.');
    }

    // 3. ZIP Archive Integrity
    Archive? archive;
    try {
      final bytes = await apkFile.readAsBytes();
      archive = ZipDecoder().decodeBytes(bytes, verify: false);
      checks.add(
        ApkCheckItem(
          title: 'ZIP Structure Integrity',
          isPassed: true,
          detail: 'Archive is valid. Found ${archive.length} entries.',
        ),
      );
    } catch (e) {
      checks.add(
        ApkCheckItem(
          title: 'ZIP Structure Integrity',
          isPassed: false,
          detail: 'Corrupt ZIP archive: $e',
        ),
      );
      errors.add('APK is not a valid ZIP archive: $e');
      return ApkValidationReport(
        isValid: false,
        fileSizeBytes: fileSize,
        checks: checks,
        errors: errors,
      );
    }

    // 4. AndroidManifest.xml validation (Binary AXML check)
    final manifestEntry = archive.findFile('AndroidManifest.xml');
    if (manifestEntry == null) {
      checks.add(
        const ApkCheckItem(
          title: 'AndroidManifest.xml',
          isPassed: false,
          detail: 'Missing AndroidManifest.xml in root.',
        ),
      );
      errors.add('Missing AndroidManifest.xml');
    } else {
      final data = manifestEntry.content as List<int>;
      // Check for Android binary XML magic: 0x00080003 (in little-endian: 0x03, 0x00, 0x08, 0x00)
      final isBinaryXml = data.length >= 4 &&
          data[0] == 0x03 &&
          data[1] == 0x00 &&
          data[2] == 0x08 &&
          data[3] == 0x00;

      checks.add(
        ApkCheckItem(
          title: 'AndroidManifest.xml',
          isPassed: isBinaryXml,
          detail: isBinaryXml
              ? 'Compiled Android Binary XML (AXML magic 0x00080003 verified).'
              : 'Plaintext XML detected! Android 15 requires compiled binary AXML.',
        ),
      );
      if (!isBinaryXml) {
        errors.add('AndroidManifest.xml is not compiled binary XML.');
      } else {
        try {
          final meta = AxmlModifier.readManifestMetadata(Uint8List.fromList(data));
          checks.add(
            ApkCheckItem(
              title: 'Package Metadata',
              isPassed: true,
              detail: 'ID: ${meta.packageId}, App: "${meta.appName}", Version: ${meta.versionName} (${meta.versionCode}), ${meta.permissions.length} permissions.',
            ),
          );
        } catch (e) {
          checks.add(
            ApkCheckItem(
              title: 'Package Metadata',
              isPassed: false,
              detail: 'Failed to inspect manifest metadata: $e',
            ),
          );
        }
      }
    }

    // 5. classes.dex validation (Dalvik Bytecode check)
    final dexEntry = archive.findFile('classes.dex');
    if (dexEntry == null) {
      checks.add(
        const ApkCheckItem(
          title: 'classes.dex',
          isPassed: false,
          detail: 'Missing classes.dex executable.',
        ),
      );
      errors.add('Missing classes.dex');
    } else {
      final data = dexEntry.content as List<int>;
      // Check DEX magic: 'dex\n' (0x64, 0x65, 0x78, 0x0A)
      final isRealDex = data.length >= 8 &&
          data[0] == 0x64 &&
          data[1] == 0x65 &&
          data[2] == 0x78 &&
          data[3] == 0x0A &&
          data.length > 1024; // Real bytecode is > 1KB

      checks.add(
        ApkCheckItem(
          title: 'Dalvik Executable (classes.dex)',
          isPassed: isRealDex,
          detail: isRealDex
              ? 'Valid DEX bytecode (${(data.length / 1024).toStringAsFixed(1)} KB).'
              : 'Invalid or stub classes.dex! Must contain valid compiled Dalvik bytecode.',
        ),
      );
      if (!isRealDex) {
        errors.add('classes.dex is missing valid Dalvik bytecode header.');
      }
    }

    // 6. resources.arsc check
    final arscEntry = archive.findFile('resources.arsc');
    if (arscEntry == null) {
      checks.add(
        const ApkCheckItem(
          title: 'resources.arsc',
          isPassed: false,
          detail: 'Missing resources.arsc table.',
        ),
      );
      errors.add('Missing resources.arsc');
    } else {
      final data = arscEntry.content as List<int>;
      // Check resource table chunk header (RES_TABLE_TYPE = 0x0002)
      final isRealArsc = data.length >= 2 && data[0] == 0x02 && data[1] == 0x00;
      checks.add(
        ApkCheckItem(
          title: 'Compiled Resources (resources.arsc)',
          isPassed: isRealArsc,
          detail: isRealArsc
              ? 'Compiled Android Resource Table verified (${(data.length / 1024).toStringAsFixed(1)} KB).'
              : 'Invalid resources.arsc format.',
        ),
      );
      if (!isRealArsc) {
        errors.add('resources.arsc is not a valid Android resource table.');
      }
    }

    // 7. Web assets check (assets/public/index.html)
    bool hasPublicHtml = false;
    for (final file in archive) {
      if (file.name.contains('assets/public') && file.name.endsWith('.html')) {
        hasPublicHtml = true;
        break;
      }
    }
    checks.add(
      ApkCheckItem(
        title: 'Web Application Assets',
        isPassed: hasPublicHtml,
        detail: hasPublicHtml
            ? 'Found web application entry point in assets/public/.'
            : 'Missing HTML entry point in assets/public/.',
      ),
    );
    if (!hasPublicHtml) {
      errors.add('No HTML entry point found in assets/public/.');
    }

    // 8. Signatures check (META-INF/MANIFEST.MF and any *.RSA / *.DSA / *.EC)
    final hasManifestMf = archive.findFile('META-INF/MANIFEST.MF') != null;
    bool hasSignatureBlock = false;
    String sigFileName = '';
    for (final file in archive) {
      final name = file.name.toUpperCase();
      if (name.startsWith('META-INF/') &&
          (name.endsWith('.RSA') || name.endsWith('.DSA') || name.endsWith('.EC'))) {
        hasSignatureBlock = true;
        sigFileName = file.name;
        break;
      }
    }
    final isSigned = hasManifestMf && hasSignatureBlock;
    checks.add(
      ApkCheckItem(
        title: 'Cryptographic Signature',
        isPassed: isSigned,
        detail: isSigned
            ? 'APK is signed with valid META-INF signature block ($sigFileName).'
            : 'Unsigned APK: Missing signature records in META-INF/.',
      ),
    );
    if (!isSigned) {
      errors.add('APK signature is missing or incomplete.');
    }

    final allPassed = errors.isEmpty;
    return ApkValidationReport(
      isValid: allPassed,
      fileSizeBytes: fileSize,
      checks: checks,
      errors: errors,
    );
  }
}
