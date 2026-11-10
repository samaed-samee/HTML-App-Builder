import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_theme.dart';
import '../../../models/project.dart';
import '../../../models/project_file.dart';
import '../../../shared/providers.dart';
import '../../ai_permissions/presentation/unified_features_permissions_screen.dart';
import '../../build_engine/presentation/build_dialog.dart';
import '../../customization/presentation/project_customization_screen.dart';
import '../../project_import/presentation/import_dialog.dart';
import 'widgets/project_icon_widget.dart';

class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  String _searchQuery = '';

  void _showImportDialog({int initialTab = 0}) {
    showDialog(
      context: context,
      builder: (context) => ImportProjectDialog(initialTab: initialTab),
    );
  }

  void _openCustomization(Project project) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => ProjectCustomizationScreen(project: project),
      ),
    );
  }

  void _openPermissions(Project project) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => UnifiedFeaturesPermissionsScreen(project: project),
      ),
    );
  }

  void _openBuildStudio(Project project) {
    showDialog(
      context: context,
      builder: (ctx) => BuildStudioDialog(project: project),
    );
  }

  Future<void> _deleteProject(Project project) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppTheme.error, size: 24),
            SizedBox(width: 10),
            Text('Delete Project?'),
          ],
        ),
        content: Text(
          'Are you sure you want to permanently delete "${project.name}" and all its web assets? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      await ref.read(projectsProvider.notifier).deleteProject(project.id);
      if (mounted) {
        AppToast.show(context, 'Project "${project.name}" deleted.');
      }
    }
  }

  void _showProjectDetails(Project project) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceBg(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _ProjectDetailsSheet(
        project: project,
        onCustomize: () => _openCustomization(project),
        onPermissions: () => _openPermissions(project),
        onBuild: () => _openBuildStudio(project),
        onDelete: () => _deleteProject(project),
      ),
    );
  }

  void _showProjectActionSheet(Project project) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surfaceBg(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ProjectIconWidget(project: project, size: 44, borderRadius: 10),
                    const SizedBox(width: 14),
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
                            style: TextStyle(
                              color: AppTheme.textMuted(context),
                              fontSize: 12,
                              fontFamily: 'monospace',
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.tune, color: AppTheme.primaryOrange),
                  title: const Text('Customize App'),
                  subtitle: const Text('App icon, orientation, display mode, and back exit handshake'),
                  contentPadding: EdgeInsets.zero,
                  onTap: () {
                    Navigator.pop(ctx);
                    _openCustomization(project);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.security, color: AppTheme.primaryOrange),
                  title: const Text('Permissions & Features Studio'),
                  subtitle: const Text('Review Web APIs, approved permissions, and Capacitor plugins'),
                  contentPadding: EdgeInsets.zero,
                  onTap: () {
                    Navigator.pop(ctx);
                    _openPermissions(project);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.folder_open_outlined),
                  title: const Text('Files & Details'),
                  subtitle: const Text('Inspect web asset files and source paths'),
                  contentPadding: EdgeInsets.zero,
                  onTap: () {
                    Navigator.pop(ctx);
                    _showProjectDetails(project);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: AppTheme.error),
                  title: const Text('Delete Project', style: TextStyle(color: AppTheme.error, fontWeight: FontWeight.bold)),
                  subtitle: const Text('Permanently remove project files and database record'),
                  contentPadding: EdgeInsets.zero,
                  onTap: () {
                    Navigator.pop(ctx);
                    _deleteProject(project);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final projectsAsync = ref.watch(projectsProvider);

    return Scaffold(
      backgroundColor: AppTheme.surfaceBg(context),
      appBar: AppBar(
        title: const Text('Project Studio'),
        actions: [
          IconButton(
            tooltip: 'Website to APK',
            icon: const Icon(Icons.language_rounded),
            onPressed: () => _showImportDialog(initialTab: 2),
          ),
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
                hintText: 'Search web projects by name or package ID...',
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
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.folder_open_outlined,
                              size: 54, color: AppTheme.textMuted(context)),
                          const SizedBox(height: 14),
                          Text(
                            _searchQuery.isEmpty
                                ? 'No projects imported yet'
                                : 'No matching projects found',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Import a folder or ZIP archive containing HTML, CSS, and JS.',
                            style: TextStyle(color: AppTheme.textMuted(context), fontSize: 13),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 18),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              ElevatedButton.icon(
                                onPressed: _showImportDialog,
                                icon: const Icon(Icons.add),
                                label: const Text('Import Project'),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: () => _showImportDialog(initialTab: 2),
                                icon: const Icon(Icons.language_rounded),
                                label: const Text('Website to APK'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                  itemCount: filtered.length,
                  itemBuilder: (context, idx) {
                    final project = filtered[idx];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 14),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Card Header: Icon, Name, Package, Version & Menu
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                ProjectIconWidget(project: project, size: 48, borderRadius: 12),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        project.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                          letterSpacing: -0.2,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        project.packageId,
                                        style: TextStyle(
                                          color: AppTheme.textMuted(context),
                                          fontSize: 12,
                                          fontFamily: 'monospace',
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryOrange.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'v${project.versionName}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.primaryOrange,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: Icon(Icons.more_vert,
                                      size: 20, color: AppTheme.textMuted(context)),
                                  onPressed: () => _showProjectActionSheet(project),
                                  tooltip: 'Project Options',
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              project.description ?? 'Web application project.',
                              style: TextStyle(
                                color: AppTheme.textMuted(context),
                                fontSize: 13,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 16),
                            const Divider(height: 1),
                            const SizedBox(height: 12),

                            // Main Action Buttons
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ElevatedButton.icon(
                                  onPressed: () => _openCustomization(project),
                                  icon: const Icon(Icons.tune, size: 16),
                                  label: const Text('Customize'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _openPermissions(project),
                                  icon: const Icon(Icons.security, size: 16),
                                  label: const Text('Permissions'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _openBuildStudio(project),
                                  icon: const Icon(Icons.android, size: 16),
                                  label: const Text('Build APK'),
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
  final VoidCallback onCustomize;
  final VoidCallback onPermissions;
  final VoidCallback onBuild;
  final VoidCallback onDelete;

  const _ProjectDetailsSheet({
    required this.project,
    required this.onCustomize,
    required this.onPermissions,
    required this.onBuild,
    required this.onDelete,
  });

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
                    color: AppTheme.borderCol(context),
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
                          style: TextStyle(color: AppTheme.textMuted(context), fontSize: 13),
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
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      onCustomize();
                    },
                    icon: const Icon(Icons.tune, size: 16),
                    label: const Text('Customize'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      onPermissions();
                    },
                    icon: const Icon(Icons.security, size: 16),
                    label: const Text('Permissions'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      onBuild();
                    },
                    icon: const Icon(Icons.android, size: 16),
                    label: const Text('Compile APK'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      onDelete();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.error,
                      side: const BorderSide(color: AppTheme.error),
                    ),
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: const Text('Delete'),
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
                        Color color = AppTheme.textMuted(context);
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
                            style: TextStyle(fontSize: 11, color: AppTheme.textMuted(context)),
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
