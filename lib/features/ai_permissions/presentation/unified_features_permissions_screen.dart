import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_theme.dart';
import '../../../models/project.dart';
import '../../../shared/providers.dart';
import '../../native_conversion/data/native_conversion_repository.dart';
import '../../native_conversion/domain/native_conversion_plan.dart';
import '../../native_conversion/domain/native_feature_finding.dart';
import '../../permission_manager/domain/android_permission_registry.dart';
import '../../plugin_manager/domain/builtin_plugins.dart';
import '../data/permission_ai_repository.dart';
import '../domain/permission_analysis.dart';
import '../domain/permission_models.dart';

/// Unified Studio consolidating AI Permission Intelligence and Native Feature Compatibility
/// into a single, comprehensive one-click screen.
class UnifiedFeaturesPermissionsScreen extends ConsumerStatefulWidget {
  final Project project;

  const UnifiedFeaturesPermissionsScreen({super.key, required this.project});

  @override
  ConsumerState<UnifiedFeaturesPermissionsScreen> createState() =>
      _UnifiedFeaturesPermissionsScreenState();
}

class _UnifiedFeaturesPermissionsScreenState
    extends ConsumerState<UnifiedFeaturesPermissionsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  bool _isLoading = true;
  bool _isSaving = false;
  String? _statusMessage;
  String? _warningMessage;
  bool _requestPermissionsAtStartup = false;

  PermissionAnalysisReport? _aiReport;
  NativeConversionPlan? _conversionPlan;
  final Map<String, bool> _approvedPermissions = {};
  final Set<String> _enabledPluginIds = {};

  final NativeConversionRepository _nativeRepo = NativeConversionRepository();
  final PermissionAiRepository _aiRepo = PermissionAiRepository();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _enabledPluginIds.addAll(BuiltinPlugins.list.where((p) => p.isEnabled).map((p) => p.id));
    _loadUnifiedAnalysis(forceRefresh: false);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadUnifiedAnalysis({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _statusMessage = 'Scanning web source files & detecting native APIs...';
      _warningMessage = null;
    });

    try {
      // 1. Run AI / AST permission analysis
      final aiResult = await _aiRepo.analyzeProjectPermissions(
        project: widget.project,
        forceRefresh: forceRefresh,
      );

      // 2. Run Native feature & compatibility plan analysis
      final plan = await _nativeRepo.analyzeAndGeneratePlan(
        project: widget.project,
        forceRefresh: forceRefresh,
      );

      // 3. Load saved permissions and configuration from repository
      final projectRepo = ref.read(projectRepositoryProvider);
      final savedApproved = await projectRepo.getApprovedPermissions(widget.project.id);
      final savedConfig = await projectRepo.getConfiguration(widget.project.id);
      final startupPerm = savedConfig?.requestPermissionsAtStartup ?? false;
      final hasSaved = savedApproved.isNotEmpty;

      final permissionsList = List<AnalyzedPermission>.from(aiResult.report.permissions);

      // Merge saved permissions not present in AI report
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

      if (mounted) {
        setState(() {
          _aiReport = aiResult.report.copyWith(permissions: permissionsList);
          _conversionPlan = plan;
          _warningMessage = aiResult.warningMessage;
          _isLoading = false;
          _statusMessage = null;
          _requestPermissionsAtStartup = startupPerm;

          // Populate approval states
          for (final p in permissionsList) {
            if (hasSaved) {
              _approvedPermissions[p.permission] =
                  savedApproved.contains(p.permission) || (p.status != 'not_required');
            } else {
              _approvedPermissions[p.permission] = p.status != 'not_required';
            }
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _statusMessage = null;
          _warningMessage = 'Analysis encountered an issue: $e';
        });
      }
    }
  }

  Future<void> _saveAll() async {
    setState(() => _isSaving = true);

    try {
      final approvedList = _approvedPermissions.entries
          .where((e) => e.value)
          .map((e) => e.key)
          .toList();

      // Ensure microphone permissions pair with audio settings routing
      if (approvedList.contains('android.permission.RECORD_AUDIO') &&
          !approvedList.contains('android.permission.MODIFY_AUDIO_SETTINGS')) {
        approvedList.add('android.permission.MODIFY_AUDIO_SETTINGS');
      }

      // Ensure Biometrics pairs with legacy Fingerprint hardware permission
      if (approvedList.contains('android.permission.USE_BIOMETRIC') &&
          !approvedList.contains('android.permission.USE_FINGERPRINT')) {
        approvedList.add('android.permission.USE_FINGERPRINT');
      } else if (approvedList.contains('android.permission.USE_FINGERPRINT') &&
          !approvedList.contains('android.permission.USE_BIOMETRIC')) {
        approvedList.add('android.permission.USE_BIOMETRIC');
      }

      // Ensure Push Notifications include Wake Lock and Vibration
      if (approvedList.contains('android.permission.POST_NOTIFICATIONS')) {
        if (!approvedList.contains('android.permission.WAKE_LOCK')) {
          approvedList.add('android.permission.WAKE_LOCK');
        }
        if (!approvedList.contains('android.permission.VIBRATE')) {
          approvedList.add('android.permission.VIBRATE');
        }
      }

      final projectRepo = ref.read(projectRepositoryProvider);
      await projectRepo.saveApprovedPermissions(widget.project.id, approvedList);

      // Save startup permission preference into project configuration
      final currentConfig = await projectRepo.getConfiguration(widget.project.id);
      if (currentConfig != null) {
        final updatedConfig = currentConfig.copyWith(
          requestPermissionsAtStartup: _requestPermissionsAtStartup,
          approvedPermissions: approvedList,
        );
        await projectRepo.updateConfiguration(updatedConfig);
      }

      // Save conversion plan
      if (_conversionPlan != null) {
        await _nativeRepo.saveConversionPlan(_conversionPlan!);
      }

      if (mounted) {
        setState(() => _isSaving = false);
        AppToast.show(
          context,
          'Approved ${approvedList.length} permissions & native features!',
          icon: Icons.verified_outlined,
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        AppToast.show(context, 'Failed to save configuration: $e', isError: true);
      }
    }
  }

  void _addCustomPermission() {
    final controller = TextEditingController(text: 'android.permission.');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Android Permission'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Permission Name',
            hintText: 'e.g. android.permission.VIBRATE',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final perm = controller.text.trim();
              if (perm.isNotEmpty && perm.startsWith('android.permission.')) {
                setState(() {
                  _approvedPermissions[perm] = true;
                  final updatedList = List<AnalyzedPermission>.from(_aiReport?.permissions ?? []);
                  if (!updatedList.any((p) => p.permission == perm)) {
                    final info = AndroidPermissionRegistry.getPermissionInfo(perm);
                    updatedList.add(
                      AnalyzedPermission(
                        permission: perm,
                        status: 'required',
                        reason: 'Custom user-added permission',
                        confidence: 1.0,
                        runtimeRequest: info?.isDangerous ?? false,
                      ),
                    );
                    _aiReport = _aiReport?.copyWith(permissions: updatedList);
                  }
                });
                Navigator.pop(ctx);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: AppTheme.surfaceBg(context),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Native Features & Permissions',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            Text(
              widget.project.name,
              style: TextStyle(fontSize: 12, color: AppTheme.textMuted(context)),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Re-analyze Project',
            icon: const Icon(Icons.refresh),
            onPressed: _isLoading ? null : () => _loadUnifiedAnalysis(forceRefresh: true),
          ),
          const SizedBox(width: 8),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppTheme.primaryAccent(context),
          unselectedLabelColor: AppTheme.textMuted(context),
          indicatorColor: AppTheme.primaryAccent(context),
          tabs: const [
            Tab(icon: Icon(Icons.hub_outlined, size: 20), text: 'Features'),
            Tab(icon: Icon(Icons.security_outlined, size: 20), text: 'Permissions'),
            Tab(icon: Icon(Icons.extension_outlined, size: 20), text: 'Plugins'),
          ],
        ),
      ),
      body: _isLoading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(
                    _statusMessage ?? 'Analyzing web code...',
                    style: TextStyle(color: AppTheme.textMuted(context), fontSize: 14),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                if (_warningMessage != null)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, color: AppTheme.warning, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _warningMessage!,
                            style: TextStyle(
                              color: isDark ? AppTheme.warning : const Color(0xFFB45309),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildFeaturesTab(context),
                      _buildPermissionsTab(context),
                      _buildPluginsTab(context),
                    ],
                  ),
                ),
                _buildBottomActionBar(context),
              ],
            ),
    );
  }

  Widget _buildFeaturesTab(BuildContext context) {
    final findings = _conversionPlan?.findings ?? [];

    if (findings.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_outline, size: 48, color: AppTheme.primaryAccent(context)),
            const SizedBox(height: 12),
            const Text(
              'Standard Web Application',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'No special hardware or dangerous APIs detected in this project.',
              style: TextStyle(color: AppTheme.textMuted(context), fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
      itemCount: findings.length,
      itemBuilder: (context, idx) {
        final finding = findings[idx];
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
                              color: AppTheme.primaryAccent(context).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              _getCategoryIcon(finding.category.name),
                              color: AppTheme.primaryAccent(context),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  finding.featureName,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                                Text(
                                  'API: ${finding.existingWebImplementation}',
                                  style: TextStyle(color: AppTheme.textMuted(context), fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: finding.isApproved,
                      onChanged: (val) {
                        setState(() {
                          final updated = List<NativeFeatureFinding>.from(_conversionPlan!.findings);
                          updated[idx] = updated[idx].copyWith(
                            isApproved: val,
                            conversionStatus: val ? 'approved' : 'ignored',
                          );
                          _conversionPlan = _conversionPlan!.copyWith(findings: updated);

                          // Also toggle associated permissions
                          for (final p in finding.requiredPermissions) {
                            _approvedPermissions[p] = val;
                          }
                        });
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  finding.explanation ?? finding.recommendedNativeImplementation,
                  style: TextStyle(color: AppTheme.textMuted(context), fontSize: 13),
                ),
                if (finding.codeSnippet.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.isDark(context)
                          ? const Color(0xFF0B0F19)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.borderCol(context)),
                    ),
                    child: Text(
                      '${finding.sourceFile}:${finding.lineNumber}\n${finding.codeSnippet}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                      ),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPermissionsTab(BuildContext context) {
    final permissions = _aiReport?.permissions ?? [];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
      children: [
        // Startup Permission Prompting Option Card
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: _requestPermissionsAtStartup
                  ? AppTheme.primaryOrange.withValues(alpha: 0.5)
                  : AppTheme.borderCol(context),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _requestPermissionsAtStartup
                        ? AppTheme.primaryOrange.withValues(alpha: 0.15)
                        : AppTheme.textMuted(context).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _requestPermissionsAtStartup
                        ? Icons.bolt_rounded
                        : Icons.touch_app_outlined,
                    color: _requestPermissionsAtStartup
                        ? AppTheme.primaryOrange
                        : AppTheme.textMuted(context),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text(
                              'Request Permissions at Startup',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          Switch(
                            value: _requestPermissionsAtStartup,
                            onChanged: (val) {
                              setState(() => _requestPermissionsAtStartup = val);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _requestPermissionsAtStartup
                            ? 'ON: App prompts for all permissions upfront immediately when launched.'
                            : 'OFF (Recommended): Permissions are requested on-demand only when a feature (mic, camera, etc.) is clicked.',
                        style: TextStyle(
                          fontSize: 12,
                          color: _requestPermissionsAtStartup
                              ? AppTheme.primaryOrange
                              : AppTheme.textMuted(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${_approvedPermissions.values.where((v) => v).length} Permissions Enabled',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: AppTheme.textMuted(context),
              ),
            ),
            TextButton.icon(
              onPressed: _addCustomPermission,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add Permission'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...permissions.map((p) {
          final isEnabled = _approvedPermissions[p.permission] ?? false;
          final isDangerous = p.runtimeRequest;

          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (isDangerous ? AppTheme.warning : AppTheme.primarySky)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isDangerous ? Icons.security : Icons.vpn_key_outlined,
                  color: isDangerous ? AppTheme.warning : AppTheme.primarySky,
                  size: 20,
                ),
              ),
              title: Text(
                p.permission.replaceFirst('android.permission.', ''),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.permission,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: AppTheme.textMuted(context),
                    ),
                  ),
                  if (p.reason.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      p.reason,
                      style: TextStyle(fontSize: 12, color: AppTheme.textMuted(context)),
                    ),
                  ],
                ],
              ),
              trailing: Switch(
                value: isEnabled,
                onChanged: (val) {
                  setState(() {
                    _approvedPermissions[p.permission] = val;
                  });
                },
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildPluginsTab(BuildContext context) {
    final plugins = BuiltinPlugins.list;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, color: AppTheme.primarySky, size: 28),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Capacitor Native Bridges',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'The engine automatically bundles required native Capacitor plugins into the Android APK runtime.',
                        style: TextStyle(fontSize: 12, color: AppTheme.textMuted(context)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ...plugins.map((plugin) {
          final isRequiredByFeature = _conversionPlan?.requiredPlugins.contains(plugin.packageName) ?? false;
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(
                Icons.extension_outlined,
                color: isRequiredByFeature ? AppTheme.primarySky : AppTheme.secondaryIndigo,
              ),
              title: Row(
                children: [
                  Text(plugin.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  if (isRequiredByFeature) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.primarySky.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'Detected in Code',
                        style: TextStyle(fontSize: 10, color: AppTheme.primarySky, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ],
              ),
              subtitle: Text(
                '${plugin.packageName} (${plugin.version})',
                style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: AppTheme.textMuted(context)),
              ),
              trailing: Switch(
                value: _enabledPluginIds.contains(plugin.id),
                onChanged: (val) {
                  setState(() {
                    if (val) {
                      _enabledPluginIds.add(plugin.id);
                    } else {
                      _enabledPluginIds.remove(plugin.id);
                    }
                  });
                },
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildBottomActionBar(BuildContext context) {
    final approvedCount = _approvedPermissions.values.where((v) => v).length;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: AppTheme.cardBg(context),
        border: Border(top: BorderSide(color: AppTheme.borderCol(context))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$approvedCount Permissions Granted',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  Text(
                    'Ready to inject into Android APK',
                    style: TextStyle(fontSize: 12, color: AppTheme.textMuted(context)),
                  ),
                ],
              ),
            ),
            ElevatedButton.icon(
              onPressed: _isSaving ? null : _saveAll,
              icon: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check, size: 18),
              label: Text(_isSaving ? 'Saving...' : 'Save & Apply'),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getCategoryIcon(String cat) {
    switch (cat.toLowerCase()) {
      case 'camera':
        return Icons.camera_alt_outlined;
      case 'microphone':
      case 'audio':
        return Icons.mic_outlined;
      case 'geolocation':
      case 'location':
        return Icons.location_on_outlined;
      case 'storage':
      case 'filesystem':
        return Icons.folder_outlined;
      case 'notifications':
        return Icons.notifications_outlined;
      case 'device':
        return Icons.phone_android_outlined;
      default:
        return Icons.extension_outlined;
    }
  }
}
