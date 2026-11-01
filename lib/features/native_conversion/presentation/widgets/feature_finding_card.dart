import 'package:flutter/material.dart';
import '../../../../core/config/app_theme.dart';
import '../../domain/native_feature_finding.dart';

/// Card widget presenting a single detected web feature and its recommended native mapping.
class FeatureFindingCard extends StatelessWidget {
  final NativeFeatureFinding finding;
  final ValueChanged<bool?> onToggleApproval;

  const FeatureFindingCard({
    super.key,
    required this.finding,
    required this.onToggleApproval,
  });

  @override
  Widget build(BuildContext context) {
    final isApproved = finding.isApproved && finding.isCompatible;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppTheme.darkCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isApproved ? AppTheme.primarySky.withValues(alpha: 0.5) : AppTheme.darkBorder,
          width: isApproved ? 1.5 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: isApproved,
                  onChanged: finding.isCompatible ? onToggleApproval : null,
                  activeColor: AppTheme.primarySky,
                  checkColor: Colors.black,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              finding.featureName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: finding.isCompatible
                                  ? AppTheme.success.withValues(alpha: 0.15)
                                  : AppTheme.warning.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: finding.isCompatible
                                    ? AppTheme.success.withValues(alpha: 0.4)
                                    : AppTheme.warning.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              finding.isCompatible ? 'Compatible' : 'Manual Review',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: finding.isCompatible ? AppTheme.success : AppTheme.warning,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.code, size: 13, color: AppTheme.mutedText),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '${finding.sourceFile} : L${finding.lineNumber}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontFamily: 'monospace',
                                color: AppTheme.mutedText,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '${(finding.confidence * 100).toInt()}% confidence',
                            style: const TextStyle(fontSize: 10, color: AppTheme.mutedText),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Code Snippet Box
            if (finding.codeSnippet.isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black45,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.white10),
                ),
                child: Text(
                  finding.codeSnippet,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: Color(0xFF93C5FD),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 10),
            ],

            // Web vs Native Comparison
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Original Web API',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.mutedText),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        finding.existingWebImplementation,
                        style: const TextStyle(fontSize: 11, color: Colors.white70),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Icon(Icons.arrow_forward, size: 14, color: AppTheme.primarySky),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Native Android Mapping',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.primarySky),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        finding.recommendedNativeImplementation,
                        style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Metadata Badges (Plugin & Permissions)
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white10,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Plugin: ${finding.requiredPlugin}',
                    style: const TextStyle(fontSize: 10, color: Colors.white70),
                  ),
                ),
                for (final perm in finding.requiredPermissions)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.primarySky.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      perm.split('.').last,
                      style: const TextStyle(fontSize: 10, color: AppTheme.primarySky, fontWeight: FontWeight.bold),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

