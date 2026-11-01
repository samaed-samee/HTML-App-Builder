import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/ai_config.dart';
import '../../../core/config/app_theme.dart';
import '../../../models/project.dart';
import '../../../shared/providers.dart';
import '../../permission_manager/domain/android_permission_registry.dart';
import '../data/permission_ai_repository.dart';
import '../domain/permission_analysis.dart';
import '../domain/permission_models.dart';

class AiAnalysisScreen extends ConsumerStatefulWidget {
  final Project project;

  const AiAnalysisScreen({super.key, required this.project});

  @override
  ConsumerState<AiAnalysisScreen> createState() => _AiAnalysisScreenState();
}

class _AiAnalysisScreenState extends ConsumerState<AiAnalysisScreen> {
  bool _isAnalyzing = false;
  String? _statusMessage;
  String? _warningMessage;
  PermissionAnalysisReport? _report;
  final Map<String, bool> _approvedPermissions = {};

  @override
  void initState() {
    super.initState();
    _startAnalysis(forceRefresh: false);
  }

  Future<void> _startAnalysis({bool forceRefresh = false}) async {
    setState(() {
      _isAnalyzing = true;
      _statusMessage = 'Reading project files & extracting APIs...';
      _warningMessage = null;
    });

    try {
      final repo = PermissionAiRepository();

      setState(() => _statusMessage = 'Analyzing with G4F Gemini Flash Lite...');
      final result = await repo.analyzeProjectPermissions(
        project: widget.project,
        forceRefresh: forceRefresh,
      );

      final projectRepo = ref.read(projectRepositoryProvider);
      final savedApproved = await projectRepo.getApprovedPermissions(widget.project.id);
      final hasSaved = savedApproved.isNotEmpty;

      final permissionsList = List<AnalyzedPermission>.from(result.report.permissions);

      // If user previously added permissions that aren't in AI report, preserve them
      for (final savedPerm in savedApproved) {
        if (!permissionsList.any((p) => p.permission == savedPerm)) {
          final info = AndroidPermissionRegistry.getPermissionInfo(savedPerm);
          permissionsList.add(
            AnalyzedPermission(
              permission: savedPerm,
              status: 'required',
              reason: 'Previously approved for project',
              confidence: 1.0,
              runtimeRequest: info?.isDangerous ?? false,
            ),
          );
        }
      }

      setState(() {
        _report = result.report.copyWith(permissions: permissionsList);
        _warningMessage = result.warningMessage;
        _isAnalyzing = false;
        _statusMessage = null;

        // Initialize approval states: merge saved permissions with newly detected required permissions
        for (final p in permissionsList) {
          if (hasSaved) {
            _approvedPermissions[p.permission] = savedApproved.contains(p.permission) || (p.status != 'not_required');
          } else {
            _approvedPermissions[p.permission] = p.status != 'not_required';
          }
        }
      });
    } catch (e) {
      setState(() {
        _isAnalyzing = false;
        _statusMessage = null;
        _warningMessage = 'Analysis encountered an issue: $e';
      });
    }
  }

  Future<void> _approveAndSave() async {
    final approvedList = _approvedPermissions.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toList();

    // Persist to project repository and configuration
    final projectRepo = ref.read(projectRepositoryProvider);
    await projectRepo.saveApprovedPermissions(widget.project.id, approvedList);

    if (mounted) {
      Navigator.of(context).pop(approvedList);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.success,
          content: Text(
            '${approvedList.length} permissions approved and saved to project!',
            style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
          ),
        ),
      );
    }
  }

  void _showAddPermissionDialog() {
    final controller = TextEditingController();
    String? selectedFromRegistry;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final filtered = AndroidPermissionRegistry.registry.values.where((p) {
            final q = controller.text.trim().toLowerCase();
            if (q.isEmpty) return true;
            return p.permission.toLowerCase().contains(q) ||
                p.label.toLowerCase().contains(q) ||
                p.description.toLowerCase().contains(q);
          }).toList();

          return AlertDialog(
            title: const Text('Add Android Permission'),
            content: SizedBox(
              width: 450,
              height: 380,
              child: Column(
                children: [
                  TextField(
                    controller: controller,
                    decoration: const InputDecoration(
                      labelText: 'Search or enter permission ID',
                      hintText: 'e.g. android.permission.CAMERA',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (_) => setDialogState(() {
                      selectedFromRegistry = null;
                    }),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (ctx, idx) {
                        final meta = filtered[idx];
                        final isSel = selectedFromRegistry == meta.permission || controller.text == meta.permission;
                        return ListTile(
                          dense: true,
                          selected: isSel,
                          selectedTileColor: AppTheme.primarySky.withValues(alpha: 0.15),
                          title: Text(meta.label, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(meta.permission, style: const TextStyle(fontSize: 11)),
                          trailing: meta.isDangerous
                              ? Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppTheme.warning.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text('Runtime', style: TextStyle(fontSize: 10, color: AppTheme.warning)),
                                )
                              : null,
                          onTap: () {
                            setDialogState(() {
                              selectedFromRegistry = meta.permission;
                              controller.text = meta.permission;
                            });
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  final permToAdd = controller.text.trim();
                  if (permToAdd.isNotEmpty) {
                    Navigator.pop(ctx);
                    _addManualPermission(permToAdd);
                  }
                },
                child: const Text('Add Permission'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _addManualPermission(String permission) {
    final info = AndroidPermissionRegistry.getPermissionInfo(permission);
    final isDangerous = info?.isDangerous ?? false;

    setState(() {
      final list = List<AnalyzedPermission>.from(_report?.permissions ?? []);
      if (!list.any((p) => p.permission == permission)) {
        list.add(
          AnalyzedPermission(
            permission: permission,
            status: 'required',
            reason: 'Manually added by developer',
            confidence: 1.0,
            runtimeRequest: isDangerous,
          ),
        );
      }
      _report = _report?.copyWith(permissions: list) ??
          PermissionAnalysisReport(
            isFromAi: false,
            detectedFeatures: const [],
            permissions: list,
            projectHash: widget.project.id,
          );
      _approvedPermissions[permission] = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.project.name} – Permissions'),
        actions: [
          IconButton(
            tooltip: 'Re-run Analysis',
            icon: const Icon(Icons.refresh),
            onPressed: _isAnalyzing ? null : () => _startAnalysis(forceRefresh: true),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isAnalyzing
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 48,
                    height: 48,
                    child: CircularProgressIndicator(strokeWidth: 3, color: AppTheme.primarySky),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    _statusMessage ?? 'Analyzing...',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Model: ${AIConfig.model}',
                    style: const TextStyle(color: AppTheme.mutedText, fontSize: 12, fontFamily: 'monospace'),
                  ),
                ],
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Engine Banner
                  _buildEngineBanner(),
                  if (_warningMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.warning.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline, color: AppTheme.warning, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _warningMessage!,
                              style: const TextStyle(color: AppTheme.warning, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),

                  // Detected & Configured Permissions Header
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Text(
                        'Project Permissions (${_report?.permissions.length ?? 0})',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      Wrap(
                        spacing: 4,
                        children: [
                          TextButton.icon(
                            onPressed: _showAddPermissionDialog,
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Add Permission'),
                          ),
                          TextButton(
                            onPressed: () {
                              setState(() {
                                for (final k in _approvedPermissions.keys) {
                                  _approvedPermissions[k] = true;
                                }
                              });
                            },
                            child: const Text('Select All'),
                          ),
                          TextButton(
                            onPressed: () {
                              setState(() {
                                for (final k in _approvedPermissions.keys) {
                                  _approvedPermissions[k] = false;
                                }
                              });
                            },
                            child: const Text('Deselect All'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  if (_report == null || _report!.permissions.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Center(
                          child: Column(
                            children: [
                              const Icon(Icons.security, size: 36, color: AppTheme.success),
                              const SizedBox(height: 12),
                              const Text(
                                'No special permissions detected',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'This web application does not call restricted native device APIs.',
                                style: TextStyle(color: AppTheme.mutedText, fontSize: 13),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    ..._report!.permissions.map((p) => _buildPermissionCard(p)),

                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: _report == null ? null : _approveAndSave,
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Approve & Generate Manifest'),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildEngineBanner() {
    final isAi = _report?.isFromAi ?? false;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.darkCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.darkBorder),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: (isAi ? AppTheme.primarySky : AppTheme.secondaryIndigo).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              isAi ? Icons.psychology : Icons.rule,
              color: isAi ? AppTheme.primarySky : AppTheme.secondaryIndigo,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAi ? 'Gemini 3.5 Flash Lite Analysis' : 'Deterministic Static Analysis',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 2),
                Text(
                  isAi
                      ? 'AI scanned HTML/JS and validated justified permissions.'
                      : 'Offline deterministic AST analyzer inspected code references.',
                  style: const TextStyle(color: AppTheme.mutedText, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionCard(AnalyzedPermission perm) {
    final isApproved = _approvedPermissions[perm.permission] ?? false;
    final info = AndroidPermissionRegistry.getPermissionInfo(perm.permission);
    final isDangerous = info?.isDangerous ?? perm.runtimeRequest;

    Color badgeColor = AppTheme.success;
    if (perm.status == 'needs_review') badgeColor = AppTheme.warning;
    if (perm.status == 'conditional') badgeColor = AppTheme.secondaryIndigo;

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
                      Icon(
                        isDangerous ? Icons.security_outlined : Icons.verified_user_outlined,
                        color: isDangerous ? AppTheme.warning : AppTheme.primarySky,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          info?.label ?? perm.permission.split('.').last,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: isApproved,
                  activeThumbColor: AppTheme.primarySky,
                  onChanged: (val) {
                    setState(() => _approvedPermissions[perm.permission] = val);
                  },
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              perm.permission,
              style: const TextStyle(color: AppTheme.mutedText, fontSize: 12, fontFamily: 'monospace'),
            ),
            const SizedBox(height: 10),
            Text(
              perm.reason,
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    perm.status.toUpperCase().replaceAll('_', ' '),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: badgeColor),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.darkCardHover,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Confidence ${(perm.confidence * 100).toInt()}%',
                    style: const TextStyle(fontSize: 10, color: AppTheme.mutedText),
                  ),
                ),
                if (perm.evidenceFiles.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.primarySky.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Evidence: ${perm.evidenceFiles.first}${perm.sourceLine != null ? ':${perm.sourceLine}' : ''}',
                      style: const TextStyle(fontSize: 10, color: AppTheme.primarySky),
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

