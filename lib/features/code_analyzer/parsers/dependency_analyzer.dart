import 'dart:convert';
import '../../plugin_manager/domain/builtin_plugins.dart';
import '../domain/detected_api_finding.dart';

/// Analyzes package.json and CSS stylesheets for plugins and device requirements.
class DependencyAnalyzer {
  /// Inspects package.json content to detect active Capacitor plugins and their permissions.
  static List<DetectedApiFinding> analyzePackageJson(String relativePath, String content) {
    final findings = <DetectedApiFinding>[];
    try {
      final json = jsonDecode(content) as Map<String, dynamic>;
      final deps = {
        ...(json['dependencies'] as Map<String, dynamic>? ?? {}),
        ...(json['devDependencies'] as Map<String, dynamic>? ?? {}),
      };

      for (final plugin in BuiltinPlugins.list) {
        if (deps.containsKey(plugin.packageName)) {
          for (final perm in plugin.requiredPermissions) {
            findings.add(
              DetectedApiFinding(
                featureName: plugin.name,
                suggestedPermission: perm,
                sourceFile: relativePath,
                lineNumber: 1,
                apiEvidence: '"${plugin.packageName}": "${deps[plugin.packageName]}"',
                codeSnippet: '"${plugin.packageName}": "${deps[plugin.packageName]}"',
                explanation: 'Declared dependency on ${plugin.name} Capacitor plugin.',
                confidence: 0.90,
                minAndroidApi: plugin.minAndroidApi,
              ),
            );
          }
        }
      }
    } catch (_) {}
    return findings;
  }

  /// Inspects CSS for device orientation or color-scheme hints.
  static Map<String, String> analyzeCss(String content) {
    final hints = <String, String>{};
    if (content.contains('prefers-color-scheme: dark')) {
      hints['prefers_dark'] = 'true';
    }
    if (content.contains('orientation: portrait')) {
      hints['orientation_portrait'] = 'true';
    } else if (content.contains('orientation: landscape')) {
      hints['orientation_landscape'] = 'true';
    }
    return hints;
  }
}

