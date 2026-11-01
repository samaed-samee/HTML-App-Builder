import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/ai_config.dart';
import '../../../core/config/app_theme.dart';
import '../../../models/build_record.dart';
import '../../../models/project.dart';
import '../../../shared/providers.dart';
import '../../project_import/domain/project_importer.dart';
import '../../project_import/presentation/import_dialog.dart';
import '../../app_branding/presentation/app_icon_preview_dialog.dart';
import '../../build_engine/presentation/build_dialog.dart';
import '../../customization/presentation/project_customization_screen.dart';

class DashboardScreen extends ConsumerWidget {
  final VoidCallback onNavigateToProjects;
  final VoidCallback onNavigateToPlugins;
  final VoidCallback onNavigateToBuilds;
  final VoidCallback onNavigateToSettings;

  const DashboardScreen({
    super.key,
    required this.onNavigateToProjects,
    required this.onNavigateToPlugins,
    required this.onNavigateToBuilds,
    required this.onNavigateToSettings,
  });

  void _showImportDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => const ImportProjectDialog(),
    );
  }

  Future<void> _createQuickStarterProject(BuildContext context, WidgetRef ref) async {
    try {
      final fileStorage = ref.read(fileStorageServiceProvider);
      final projectRepo = ref.read(projectRepositoryProvider);
      final importer = ProjectImporter(
        fileStorageService: fileStorage,
        projectRepository: projectRepo,
      );

      final tempDir = await fileStorage.getTempDir();
      final sampleIndex = File('${tempDir.path}/index.html');
      await sampleIndex.writeAsString('''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Local Mobile App</title>
  <style>
    body {
      font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
      background: #0f172a;
      color: #f8fafc;
      display: flex;
      flex-direction: column;
      align-items: center;
      justify-content: center;
      min-height: 100vh;
      margin: 0;
      padding: 20px;
      text-align: center;
    }
    .card {
      background: #1e293b;
      border: 1px solid #334155;
      border-radius: 16px;
      padding: 32px;
      max-width: 400px;
    }
    h1 { color: #38bdf8; margin-top: 0; }
    button {
      background: #38bdf8;
      color: #0f172a;
      border: none;
      padding: 12px 24px;
      border-radius: 8px;
      font-weight: 600;
      cursor: pointer;
      margin-top: 16px;
    }
  </style>
</head>
<body>
  <div class="card">
    <h1>HTML App Builder</h1>
    <p>This web application is running inside a Capacitor 8 native Android shell.</p>
    <button onclick="requestCamera()">Test Camera API</button>
  </div>
  <script>
    async function requestCamera() {
      try {
        const stream = await navigator.mediaDevices.getUserMedia({ video: true });
        alert('Camera stream initialized successfully!');
      } catch (err) {
        alert('Camera permission required: ' + err.message);
      }
    }
  </script>
</body>
</html>''');

      await importer.importIndividualFiles(
        [sampleIndex],
        projectName: 'Starter Project',
      );

      await ref.read(projectsProvider.notifier).refresh();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppTheme.success,
            content: Text(
              'Starter project created! Ready for AI Permission analysis.',
              style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.error,
            content: Text('Error creating starter project: $e'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final totalProjectsAsync = ref.watch(totalProjectCountProvider);
    final recentProjectsAsync = ref.watch(recentProjectsProvider);
    final lastBuildAsync = ref.watch(lastBuildRecordProvider);
    final aiTokenAsync = ref.watch(aiTokenProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.terminal, color: AppTheme.primarySky, size: 24),
            SizedBox(width: 10),
            Text('HTML App Builder'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'App Icons & Branding',
            icon: const Icon(Icons.palette_outlined),
            onPressed: () => AppIconPreviewDialog.show(context),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: onNavigateToSettings,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 90),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hero Action Card
            _buildHeroBanner(context, ref),
            const SizedBox(height: 24),

            // Studio Status Metrics
            const Text(
              'Studio Environment',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.mutedText),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth > 700;
                final crossAxisCount = isWide ? 4 : 2;
                return GridView.count(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: isWide ? 2.0 : 1.35,
                  children: [
                    _buildMetricCard(
                      title: 'Total Projects',
                      value: totalProjectsAsync.when(
                        data: (count) => count.toString(),
                        loading: () => '...',
                        error: (_, _) => '0',
                      ),
                      icon: Icons.folder_special_outlined,
                      accentColor: AppTheme.primarySky,
                      onTap: onNavigateToProjects,
                    ),
                    _buildMetricCard(
                      title: 'Capacitor Plugins',
                      value: '17 Indexed',
                      icon: Icons.extension_outlined,
                      accentColor: AppTheme.secondaryIndigo,
                      onTap: onNavigateToPlugins,
                    ),
                    _buildMetricCard(
                      title: 'Build Engine',
                      value: 'Ready (Local)',
                      icon: Icons.memory_outlined,
                      accentColor: AppTheme.success,
                      subtitle: 'Direct On-Device',
                      onTap: onNavigateToBuilds,
                    ),
                    _buildMetricCard(
                      title: 'Gemini AI',
                      value: aiTokenAsync.when(
                        data: (token) => (token != null && token.isNotEmpty) ? 'Authenticated' : 'Anonymous',
                        loading: () => 'Checking...',
                        error: (_, _) => 'Error',
                      ),
                      icon: Icons.psychology_outlined,
                      accentColor: AppTheme.warning,
                      subtitle: AIConfig.modelName.split('/').last,
                      onTap: onNavigateToSettings,
                    ),
                  ],
                );
              },
            ),

            const SizedBox(height: 28),

            // Last Build Status Card
            const Text(
              'Last Build Activity',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.mutedText),
            ),
            const SizedBox(height: 12),
            lastBuildAsync.when(
              data: (build) => _buildLastBuildCard(build, context),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => const SizedBox.shrink(),
            ),

            const SizedBox(height: 28),

            // Recent Projects Section
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Recent Projects',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.mutedText),
                ),
                TextButton(
                  onPressed: onNavigateToProjects,
                  child: const Text('View All'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            recentProjectsAsync.when(
              data: (projects) {
                if (projects.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
                      child: Center(
                        child: Column(
                          children: [
                            const Icon(Icons.code_off, size: 40, color: AppTheme.mutedText),
                            const SizedBox(height: 12),
                            const Text(
                              'No projects imported yet',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Import a ZIP archive, HTML/JS/CSS files, or create a starter template.',
                              style: TextStyle(color: AppTheme.mutedText, fontSize: 13),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: () => _showImportDialog(context),
                              icon: const Icon(Icons.file_upload_outlined),
                              label: const Text('Import Project'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return Column(
                  children: projects.map((p) => _buildProjectCard(p, context, ref)).toList(),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Text('Error loading projects: $err'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroBanner(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardBg(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderCol(context)),
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primarySky.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.android, color: AppTheme.primarySky, size: 28),
              ),
              const SizedBox(width: 16),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Turn Web Code into Native APK/AAB',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: -0.3),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Local Capacitor 8 compilation + NVIDIA Nemotron AI permission intelligence.',
                      style: TextStyle(color: AppTheme.mutedText, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                onPressed: () => _showImportDialog(context),
                icon: const Icon(Icons.file_upload_outlined),
                label: const Text('Import Project'),
              ),
              OutlinedButton.icon(
                onPressed: () => _createQuickStarterProject(context, ref),
                icon: const Icon(Icons.add_to_photos_outlined),
                label: const Text('New Starter Project'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color accentColor,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(fontSize: 12, color: AppTheme.mutedText, fontWeight: FontWeight.w500),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(icon, color: accentColor, size: 18),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: -0.5),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 10, color: accentColor, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLastBuildCard(BuildRecord? build, BuildContext context) {
    if (build == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.mutedText.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.build_circle_outlined, color: AppTheme.mutedText),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('No builds performed yet', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    SizedBox(height: 2),
                    Text('Import a project to compile your first signed APK or AAB locally.', style: TextStyle(color: AppTheme.mutedText, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final isSuccess = build.status == 'success';
    return Card(
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: (isSuccess ? AppTheme.success : AppTheme.error).withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            isSuccess ? Icons.check_circle_outline : Icons.error_outline,
            color: isSuccess ? AppTheme.success : AppTheme.error,
          ),
        ),
        title: Text(
          '${build.buildType.toUpperCase().replaceAll('_', ' ')} (${(build.fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB)',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: Text(
          'Completed in ${(build.durationMs / 1000).toStringAsFixed(1)}s • ${build.createdAt.toLocal().toString().split('.').first}',
          style: const TextStyle(color: AppTheme.mutedText, fontSize: 12),
        ),
        trailing: const Icon(Icons.chevron_right, size: 20),
        onTap: onNavigateToBuilds,
      ),
    );
  }

  Widget _buildProjectCard(Project project, BuildContext context, WidgetRef ref) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.primarySky.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.web, color: AppTheme.primarySky, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        project.name,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${project.packageId} • ${project.updatedAt.toLocal().toString().split(' ').first}',
                        style: TextStyle(color: AppTheme.textMuted(context), fontSize: 12),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, size: 20),
                  onSelected: (value) async {
                    if (value == 'delete') {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Delete Project?'),
                          content: Text('Are you sure you want to permanently delete "${project.name}"?'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error, foregroundColor: Colors.white),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      );
                      if (confirm == true) {
                        await ref.read(projectsProvider.notifier).deleteProject(project.id);
                        if (context.mounted) {
                          AppToast.show(context, 'Project "${project.name}" deleted.');
                        }
                      }
                    }
                  },
                  itemBuilder: (ctx) => [
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline, color: AppTheme.error, size: 18),
                          SizedBox(width: 8),
                          Text('Delete Project', style: TextStyle(color: AppTheme.error)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (ctx) => ProjectCustomizationScreen(project: project),
                      ),
                    );
                  },
                  icon: const Icon(Icons.tune, size: 14),
                  label: const Text('Customize'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (ctx) => BuildStudioDialog(project: project),
                    );
                  },
                  icon: const Icon(Icons.android, size: 14),
                  label: const Text('Build APK'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
