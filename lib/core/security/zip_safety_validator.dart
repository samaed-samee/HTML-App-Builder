import 'dart:io';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

/// Exception thrown when an archive violates security constraints.
class ZipSecurityException implements Exception {
  final String message;
  ZipSecurityException(this.message);

  @override
  String toString() => 'ZipSecurityException: $message';
}

/// Validates ZIP archives to prevent Zip Slip vulnerabilities, symlink attacks,
/// zip bombs, and hazardous file extraction.
class ZipSafetyValidator {
  /// Maximum allowed total extracted size (150 MB default).
  static const int maxTotalExtractedBytes = 150 * 1024 * 1024;

  /// Maximum allowed single file extracted size (50 MB default).
  static const int maxSingleFileBytes = 50 * 1024 * 1024;

  /// Maximum allowed files in an imported project.
  static const int maxFileCount = 5000;

  /// Validates all entries inside an archive before extracting any byte to disk.
  static void validateArchive(Archive archive, Directory targetDir) {
    int totalBytes = 0;
    int fileCount = 0;
    final targetCanonical = p.canonicalize(targetDir.path);

    for (final file in archive) {
      fileCount++;
      if (fileCount > maxFileCount) {
        throw ZipSecurityException(
          'Archive exceeds the maximum file limit of $maxFileCount files.',
        );
      }

      final rawName = file.name;

      // 1. Check for Zip Slip / Path Traversal attempts
      if (rawName.contains('..') ||
          rawName.startsWith('/') ||
          rawName.startsWith('\\') ||
          rawName.contains(':')) {
        throw ZipSecurityException(
          'Security violation: Malicious path traversal detected in "$rawName"',
        );
      }

      // Check resolved path stays strictly inside target directory
      final destinationPath = p.canonicalize(p.join(targetCanonical, rawName));
      if (!destinationPath.startsWith(targetCanonical)) {
        throw ZipSecurityException(
          'Security violation: Extracted path escapes destination folder: "$rawName"',
        );
      }

      // 2. Reject symbolic links
      if (file.isSymbolicLink) {
        throw ZipSecurityException(
          'Security violation: Symlinks are forbidden in imported projects ("$rawName").',
        );
      }

      // 3. Prevent zip bomb / unbounded decompression
      final fileSize = file.size;
      if (fileSize > maxSingleFileBytes) {
        throw ZipSecurityException(
          'File "$rawName" exceeds max single file size limit (${maxSingleFileBytes ~/ (1024 * 1024)}MB).',
        );
      }

      totalBytes += fileSize;
      if (totalBytes > maxTotalExtractedBytes) {
        throw ZipSecurityException(
          'Archive exceeds total extraction limit of ${maxTotalExtractedBytes ~/ (1024 * 1024)}MB.',
        );
      }
    }
  }

  /// Safely extracts validated archive entries to the target directory.
  static Future<void> safelyExtract(Archive archive, Directory targetDir) async {
    validateArchive(archive, targetDir);

    final targetCanonical = p.canonicalize(targetDir.path);

    for (final file in archive) {
      final safeRelativePath = file.name.replaceAll('\\', '/');
      final outPath = p.join(targetCanonical, safeRelativePath);

      if (file.isFile) {
        final parentDir = Directory(p.dirname(outPath));
        if (!await parentDir.exists()) {
          await parentDir.create(recursive: true);
        }

        final data = file.content as List<int>;
        await File(outPath).writeAsBytes(data, flush: true);
      } else {
        await Directory(outPath).create(recursive: true);
      }
    }
  }
}

