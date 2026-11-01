import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_theme.dart';
import '../../../models/project.dart';
import '../../../models/project_file.dart';
import '../../../shared/providers.dart';
import '../../ai_permissions/presentation/ai_analysis_screen.dart';
import '../../build_engine/presentation/build_dialog.dart';
import '../../customization/presentation/project_customization_dialog.dart';
import '../../native_conversion/presentation/native_compatibility_screen.dart';
import '../../project_import/presentation/import_dialog.dart';

class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  String _searchQuery = '';

  void _showImportDialog() {
    showDialog(
      context: context,
      builder: (context) => const ImportProjectDialog(),
    );
  }

  void _showProjectDetails(Project project) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _ProjectDetailsSheet(project: project),
    );
  }

  @override
  Widget build(BuildContext context) {
    final projectsAsync = ref.watch(projectsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Project Studio'),
        actions: [
          IconButton(
            tooltip: 'Import Project',
            icon: const Icon(Icons.file_upload_outlined),
            onPressed: _showImportDialog,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search imported web projects...',
                prefixIcon: Icon(Icons.search, size: 20),
                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
              onChanged: (val) => setState(() => _searchQuery = val.toLowerCase()),
            ),
          ),
          Expanded(
            child: projectsAsync.when(
              data: (projects) {
                final filtered = projects.where((p) {
                  return p.name.toLowerCase().contains(_searchQuery) ||
                      p.packageId.toLowerCase().contains(_searchQuery);
                }).toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.folder_open_outlined, size: 48, color: AppTheme.mutedText),
                        const SizedBox(height: 12),
                        Text(
                          _searchQuery.isEmpty ? 'No projects imported yet' : 'No matching projects found',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: _showImportDialog,
                          icon: const Icon(Icons.add),
                          label: const Text('Import Project'),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  itemCount: filtered.length,
                  itemBuilder: (context, idx) {
                    final project = filtered[idx];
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
                                Expanded(
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: AppTheme.primarySky.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Icon(Icons.language, color: AppTheme.primarySky, size: 20),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              project.name,
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              project.packageId,
                                              style: const TextStyle(color: AppTheme.mutedText, fontSize: 12),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AppTheme.darkCardHover,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'v${project.versionName}',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primarySky),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Text(
                              project.description ?? 'Web application project.',
                              style: const TextStyle(color: AppTheme.mutedText, fontSize: 13),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                Text(
                                  'Root: ${project.webRootPath.isEmpty ? "source/" : project.webRootPath}',
                                  style: const TextStyle(fontSize: 11, color: AppTheme.mutedText),
                                ),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton(
                                      onPressed: () => _showProjectDetails(project),
                                      child: const Text('Files & Details'),
                                    ),
                                    ElevatedButton.icon(
                                      onPressed: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (ctx) => AiAnalysisScreen(project: project),
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.psychology, size: 16),
                                      label: const Text('AI Permissions'),
                                    ),
                                  ],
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
              error: (err, _) => Center(child: Text('Error loading projects: $err')),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectDetailsSheet extends ConsumerWidget {
  final Project project;

  const _ProjectDetailsSheet({required this.project});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(projectRepositoryProvider);

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.darkBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          project.name,
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          project.packageId,
                          style: const TextStyle(color: AppTheme.mutedText, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      showDialog(
                        context: context,
                        builder: (ctx) => ProjectCustomizationDialog(project: project),
                      );
                    },
                    icon: const Icon(Icons.tune, size: 16),
                    label: const Text('Customize'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (ctx) => NativeCompatibilityScreen(project: project),
                        ),
                      );
                    },
                    icon: const Icon(Icons.transform, size: 16),
                    label: const Text('Native Conversion'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (ctx) => AiAnalysisScreen(project: project),
                        ),
                      );
                    },
                    icon: const Icon(Icons.psychology, size: 16),
                    label: const Text('AI Permissions'),
                  ),
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      showDialog(
                        context: context,
                        builder: (ctx) => BuildStudioDialog(project: project),
                      );
                    },
                    icon: const Icon(Icons.build_circle_outlined, size: 16),
                    label: const Text('Compile APK/AAB'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(),
              const SizedBox(height: 8),
              const Text(
                'Source Project Files',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: FutureBuilder<List<ProjectFile>>(
                  future: repo.getProjectFiles(project.id),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final files = snapshot.data ?? [];
                    if (files.isEmpty) {
                      return const Center(child: Text('No files found.'));
                    }
                    return ListView.builder(
                      controller: scrollController,
                      itemCount: files.length,
                      itemBuilder: (context, idx) {
                        final file = files[idx];
                        IconData icon;
                        Color color = AppTheme.mutedText;
                        if (file.fileType == 'html') {
                          icon = Icons.html;
                          color = Colors.orange;
                        } else if (file.fileType == 'js') {
                          icon = Icons.javascript;
                          color = Colors.amber;
                        } else if (file.fileType == 'css') {
                          icon = Icons.css;
                          color = Colors.blue;
                        } else if (file.fileType == 'image') {
                          icon = Icons.image_outlined;
                          color = Colors.green;
                        } else {
                          icon = Icons.insert_drive_file_outlined;
                        }

                        return ListTile(
                          dense: true,
                          leading: Icon(icon, color: color, size: 20),
                          title: Text(file.relativePath, style: const TextStyle(fontSize: 13)),
                          trailing: Text(
                            '${(file.sizeBytes / 1024).toStringAsFixed(1)} KB',
                            style: const TextStyle(fontSize: 11, color: AppTheme.mutedText),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
