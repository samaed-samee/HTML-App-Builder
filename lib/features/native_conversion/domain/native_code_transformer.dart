import 'dart:io';
import 'package:path/path.dart' as p;
import '../../../models/project_configuration.dart';
import 'native_bridge_script.dart';
import 'native_conversion_plan.dart';

/// Result of the native code transformation process.
class TransformationResult {
  final int filesModified;
  final int findingsConverted;
  final bool bridgeScriptInjected;
  final List<String> warnings;

  const TransformationResult({
    required this.filesModified,
    required this.findingsConverted,
    required this.bridgeScriptInjected,
    this.warnings = const [],
  });
}

/// Safely transforms web assets into a native-ready project copy,
/// injecting the native bridge and applying approved conversions.
class NativeCodeTransformer {
  /// Transforms the web assets directory (typically `www/`) to integrate native Android capabilities.
  static Future<TransformationResult> transformDirectory({
    required Directory targetWwwDir,
    required NativeConversionPlan plan,
    ProjectConfiguration? configuration,
  }) async {
    if (!await targetWwwDir.exists()) {
      return const TransformationResult(
        filesModified: 0,
        findingsConverted: 0,
        bridgeScriptInjected: false,
        warnings: ['Target directory does not exist'],
      );
    }

    int filesModified = 0;
    int convertedCount = 0;
    final warnings = <String>[];

    // 1. Auto-enable native media volume/brightness gestures when detected in plan and toggle is ON
    final gesturesAllowed = configuration?.enableVideoGestures ?? true;
    final enableMediaGestures = gesturesAllowed &&
        plan.findings.any(
          (f) => f.isApproved && f.isCompatible && f.id.startsWith('media_gestures_'),
        );

    // 2. Write the bundled native_feature_bridge.js into target directory
    final bridgeFile = File(p.join(targetWwwDir.path, NativeBridgeScript.bridgeFileName));
    await bridgeFile.writeAsString(
      NativeBridgeScript.generate(
        configuration: configuration,
        enableMediaGestures: enableMediaGestures,
      ),
      flush: true,
    );
    filesModified++;

    // 2. Inject <script src="native_feature_bridge.js"></script> into all HTML files
    final entities = await targetWwwDir.list(recursive: true, followLinks: false).toList();
    for (final entity in entities) {
      if (entity is! File) continue;

      final ext = p.extension(entity.path).toLowerCase();
      if (ext == '.html' || ext == '.htm') {
        try {
          String htmlContent = await entity.readAsString();
          final scriptTag = '<script src="${NativeBridgeScript.bridgeFileName}"></script>';

          if (!htmlContent.contains(NativeBridgeScript.bridgeFileName)) {
            if (htmlContent.contains('<head>')) {
              htmlContent = htmlContent.replaceFirst('<head>', '<head>\n  $scriptTag');
            } else if (htmlContent.contains('</head>')) {
              htmlContent = htmlContent.replaceFirst('</head>', '  $scriptTag\n</head>');
            } else if (htmlContent.contains('<html>')) {
              htmlContent = htmlContent.replaceFirst('<html>', '<html>\n<head>$scriptTag</head>');
            } else {
              htmlContent = '$scriptTag\n$htmlContent';
            }
            await entity.writeAsString(htmlContent, flush: true);
            filesModified++;
          }
        } catch (e) {
          warnings.add('Failed to inject bridge script into ${entity.path}: $e');
        }
      }
    }

    // 3. Mark approved findings as converted
    for (final f in plan.findings) {
      if (f.isApproved && f.isCompatible) {
        convertedCount++;
      }
    }

    return TransformationResult(
      filesModified: filesModified,
      findingsConverted: convertedCount,
      bridgeScriptInjected: true,
      warnings: warnings,
    );
  }
}
