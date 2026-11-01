import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/config/app_theme.dart';
import '../domain/apk_validator.dart';

class BuildDiagnosticsDialog extends StatelessWidget {
  final String artifactPath;
  final ApkValidationReport? validationReport;
  final String? sha256Fingerprint;
  final String? signingAlias;
  final String logs;

  const BuildDiagnosticsDialog({
    super.key,
    required this.artifactPath,
    this.validationReport,
    this.sha256Fingerprint,
    this.signingAlias,
    required this.logs,
  });

  @override
  Widget build(BuildContext context) {
    final file = File(artifactPath);
    final exists = file.existsSync();
    final fileSize = exists ? file.lengthSync() : 0;

    return Dialog(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 650),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.analytics_outlined, color: AppTheme.primarySky, size: 22),
                    SizedBox(width: 8),
                    Text(
                      'Build & Artifact Diagnostics',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Summary Card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.darkCard,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.darkBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildDetailRow('Artifact File', file.uri.pathSegments.last),
                          const SizedBox(height: 6),
                          _buildDetailRow('Absolute Path', artifactPath),
                          const SizedBox(height: 6),
                          _buildDetailRow(
                            'Package Size',
                            '${(fileSize / 1024).toStringAsFixed(1)} KB ($fileSize bytes)',
                          ),
                          if (sha256Fingerprint != null) ...[
                            const SizedBox(height: 6),
                            _buildDetailRow('SHA-256 Digest', sha256Fingerprint!),
                          ],
                          if (signingAlias != null) ...[
                            const SizedBox(height: 6),
                            _buildDetailRow('Signing Key Alias', signingAlias!),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Validation Report Checklist
                    if (validationReport != null) ...[
                      const Text(
                        'Integrity & Android 15 Compatibility Checks',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 8),
                      ...validationReport!.checks.map((check) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: check.isPassed
                                ? AppTheme.success.withValues(alpha: 0.08)
                                : AppTheme.error.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: check.isPassed
                                  ? AppTheme.success.withValues(alpha: 0.25)
                                  : AppTheme.error.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                check.isPassed ? Icons.check_circle : Icons.error,
                                color: check.isPassed ? AppTheme.success : AppTheme.error,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      check.title,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: check.isPassed ? AppTheme.success : AppTheme.error,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      check.detail,
                                      style: const TextStyle(fontSize: 11, color: AppTheme.mutedText),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 16),
                    ],

                    // Logs Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Full Build Execution Logs',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: logs));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                backgroundColor: AppTheme.success,
                                content: Text(
                                  'Logs copied to clipboard.',
                                  style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy, size: 15),
                          label: const Text('Copy Logs', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 180,
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.darkBorder),
                      ),
                      child: SingleChildScrollView(
                        child: SelectableText(
                          logs.isEmpty ? 'No logs recorded.' : logs,
                          style: const TextStyle(
                            color: AppTheme.success,
                            fontFamily: 'monospace',
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppTheme.mutedText, fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
          ),
        ),
      ],
    );
  }
}
