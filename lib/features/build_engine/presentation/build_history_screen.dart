import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/config/app_theme.dart';
import '../../../models/build_record.dart';
import '../../../shared/providers.dart';

class BuildHistoryScreen extends ConsumerWidget {
  const BuildHistoryScreen({super.key});

  void _showLogs(BuildContext context, BuildRecord build) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${build.buildType.toUpperCase()} Logs'),
        content: SizedBox(
          width: 500,
          height: 350,
          child: SingleChildScrollView(
            child: SelectableText(
              build.logs ?? 'No logs recorded.',
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _shareArtifact(BuildContext context, BuildRecord build) {
    try {
      Share.shareXFiles(
        [XFile(build.outputPath)],
        text: 'Exported from HTML App Builder',
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.error,
          content: Text('Error sharing artifact: $e'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final buildsAsync = ref.watch(allBuildsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Build History'),
      ),
      body: buildsAsync.when(
        data: (builds) {
          if (builds.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.history_outlined, size: 48, color: AppTheme.mutedText),
                  SizedBox(height: 12),
                  Text(
                    'No build records yet',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Build records will appear here as soon as you generate APKs or AABs.',
                    style: TextStyle(color: AppTheme.mutedText, fontSize: 13),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: builds.length,
            itemBuilder: (context, idx) {
              final build = builds[idx];
              final isSuccess = build.status == 'success';

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(
                                isSuccess ? Icons.check_circle : Icons.error,
                                color: isSuccess ? AppTheme.success : AppTheme.error,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                build.buildType.toUpperCase().replaceAll('_', ' '),
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                            ],
                          ),
                          Text(
                            '${(build.fileSizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.primarySky),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Output: ${build.outputPath}',
                        style: const TextStyle(color: AppTheme.mutedText, fontSize: 12, fontFamily: 'monospace'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Time: ${build.createdAt.toLocal().toString().split('.').first} • Duration: ${(build.durationMs / 1000).toStringAsFixed(1)}s',
                        style: const TextStyle(color: AppTheme.mutedText, fontSize: 11),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (build.logs != null)
                            OutlinedButton.icon(
                              onPressed: () => _showLogs(context, build),
                              icon: const Icon(Icons.description_outlined, size: 16),
                              label: const Text('Logs'),
                            ),
                          if (isSuccess)
                            ElevatedButton.icon(
                              onPressed: () => _shareArtifact(context, build),
                              icon: const Icon(Icons.share, size: 16),
                              label: const Text('Share / Export'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error: $err')),
      ),
    );
  }
}

