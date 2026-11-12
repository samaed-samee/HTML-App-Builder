import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import '../../../core/config/app_theme.dart';
import '../../../models/project.dart';
import '../../../models/project_configuration.dart';
import '../../../models/signing_profile.dart';
import '../../../shared/providers.dart';
import '../../plugin_manager/domain/builtin_plugins.dart';
import '../../signing_manager/presentation/keystore_management_dialog.dart';
import '../domain/apk_installer_service.dart';
import '../domain/apk_validator.dart';
import '../domain/build_event.dart';
import '../domain/local_build_engine.dart';
import '../../customization/presentation/project_customization_screen.dart';
import 'build_diagnostics_dialog.dart';

class BuildStudioDialog extends ConsumerStatefulWidget {
  final Project project;

  const BuildStudioDialog({super.key, required this.project});

  @override
  ConsumerState<BuildStudioDialog> createState() => _BuildStudioDialogState();
}

class _BuildStudioDialogState extends ConsumerState<BuildStudioDialog> {
  BuildType _selectedBuildType = BuildType.signedApk;
  SigningProfile? _selectedSigningProfile;
  bool _isBuilding = false;
  double _progress = 0.0;
  String _currentStage = 'Ready';
  String _statusMessage = 'Select build configuration to assemble APK or AAB locally.';
  final List<String> _logs = [];
  String? _finalOutputPath;
  ApkValidationReport? _validationReport;
  bool _buildSuccess = false;
  bool _isInstalling = false;
  StreamSubscription<BuildProgressEvent>? _sub;
  StreamSubscription<Map<String, dynamic>>? _installStatusSub;

  ProjectConfiguration? _configuration;
  List<String> _approvedPermissions = [];
  bool _isLoadingConfig = true;
  String? _validationWarning;

  @override
  void initState() {
    super.initState();
    _loadProjectConfiguration();
    _installStatusSub = ApkInstallerService.statusStream.listen((status) {
      if (mounted) {
        setState(() => _isInstalling = false);
        final success = status['success'] == true;
        final message = status['message'] as String? ?? 'Status: ${status['status']}';
        AppToast.show(
          context,
          message,
          isError: !success,
          icon: success ? Icons.check_circle_rounded : Icons.error_outline_rounded,
        );
      }
    });
  }

  Future<void> _loadProjectConfiguration() async {
    final repo = ref.read(projectRepositoryProvider);
    final cfg = await repo.getConfiguration(widget.project.id) ??
        ProjectConfiguration(
          id: 'cfg_${widget.project.id}',
          projectId: widget.project.id,
          appName: widget.project.name,
          packageId: widget.project.packageId,
          versionName: widget.project.versionName,
          versionCode: widget.project.versionCode,
        );
    final perms = await repo.getApprovedPermissions(widget.project.id);

    String? warning;
    if (cfg.appName.trim().isEmpty) {
      warning = 'Application Name is empty. Please set a valid app name.';
    } else {
      final pkg = cfg.packageId.trim();
      final pkgRegex = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)+$');
      if (!pkgRegex.hasMatch(pkg)) {
        warning = 'Invalid Android Package ID ($pkg). Must have >= 2 segments without spaces or special characters.';
      } else if (cfg.versionCode < 1) {
        warning = 'Version Code must be a positive integer >= 1.';
      } else if (cfg.versionName.trim().isEmpty) {
        warning = 'Version Name cannot be empty.';
      }
    }

    if (mounted) {
      setState(() {
        _configuration = cfg.copyWith(approvedPermissions: perms);
        _approvedPermissions = perms;
        _validationWarning = warning;
        _isLoadingConfig = false;
      });
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _installStatusSub?.cancel();
    super.dispose();
  }

  Future<void> _chooseKeystore() async {
    final profile = await showDialog<SigningProfile>(
      context: context,
      builder: (ctx) => KeystoreManagementDialog(
        restrictDefault: _selectedBuildType == BuildType.releaseAab,
      ),
    );

    if (profile != null && mounted) {
      if (_selectedBuildType == BuildType.releaseAab && profile.isBuiltInDefault) {
        AppToast.show(
          context,
          'Default key is not allowed for Release AAB. Please generate or import a custom key.',
          isError: true,
        );
        return;
      }
      setState(() {
        _selectedSigningProfile = profile;
      });
    }
  }

  void _startBuild() async {
    if (_selectedBuildType == BuildType.releaseAab) {
      if (_selectedSigningProfile == null || _selectedSigningProfile!.isBuiltInDefault) {
        AppToast.show(
          context,
          'Release AAB requires a custom generated or imported keystore profile.',
          isError: true,
        );
        _chooseKeystore();
        return;
      }
    }

    setState(() {
      _isBuilding = true;
      _progress = 0.05;
      _currentStage = 'Starting';
      _statusMessage = 'Initializing local build engine...';
      _logs.clear();
      _finalOutputPath = null;
      _validationReport = null;
      _buildSuccess = false;
    });

    final projectRepo = ref.read(projectRepositoryProvider);
    final config = _configuration ??
        await projectRepo.getConfiguration(widget.project.id) ??
        ProjectConfiguration(
          id: 'cfg_${widget.project.id}',
          projectId: widget.project.id,
          appName: widget.project.name,
          packageId: widget.project.packageId,
          versionName: widget.project.versionName,
          versionCode: widget.project.versionCode,
        );

    final approvedPerms = _approvedPermissions.isNotEmpty
        ? _approvedPermissions
        : await projectRepo.getApprovedPermissions(widget.project.id);

    final engine = LocalBuildEngine();
    _sub = engine
        .build(
          project: widget.project.copyWith(
            name: config.appName,
            packageId: config.packageId,
            versionName: config.versionName,
            versionCode: config.versionCode,
          ),
          configuration: config.copyWith(approvedPermissions: approvedPerms),
          approvedPermissions: approvedPerms,
          activePlugins: BuiltinPlugins.list,
          buildType: _selectedBuildType,
          signingProfile: _selectedSigningProfile,
        )
        .listen(
          (event) {
            setState(() {
              _progress = event.progress;
              _currentStage = event.stage;
              _statusMessage = event.message;
              _logs.add('[${event.stage}] ${event.message}');

              if (event.artifactPath != null) {
                _finalOutputPath = event.artifactPath;
              }
              if (event.validationReport != null) {
                _validationReport = event.validationReport;
              }

              if (event.progress >= 1.0) {
                _isBuilding = false;
                if (!event.isError) {
                  _buildSuccess = true;
                  // Invalidate Riverpod build providers immediately so Builds tab updates live!
                  ref.invalidate(allBuildsProvider);
                  ref.invalidate(lastBuildRecordProvider);

                  if (_finalOutputPath == null) {
                    final match = RegExp(r'at:\s*(.*)').firstMatch(event.message);
                    if (match != null) {
                      _finalOutputPath = match.group(1);
                    }
                  }
                }
              }
            });
          },
          onError: (e) {
            setState(() {
              _isBuilding = false;
              _statusMessage = 'Error: $e';
              _logs.add('[ERROR] $e');
            });
          },
        );
  }

  Future<void> _installApk() async {
    if (_finalOutputPath == null || !File(_finalOutputPath!).existsSync()) {
      AppToast.show(
        context,
        'APK file not found on disk.',
        isError: true,
      );
      return;
    }

    setState(() => _isInstalling = true);

    try {
      final result = await ApkInstallerService.installApk(_finalOutputPath!);
      if (!mounted) return;

      if (result.requiresPermission) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.security, color: AppTheme.warning),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Install Permission Required',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: const Text(
              'Android requires you to grant "Install unknown apps" permission for HTML App Builder before installing packages.\n\nOpen Android Settings now to enable permission?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await ApkInstallerService.openInstallPermissionSettings();
                },
                child: const Text('Open Settings'),
              ),
            ],
          ),
        );
      } else if (!result.isSuccess) {
        AppToast.show(
          context,
          result.error ?? 'Installation failed.',
          isError: true,
        );
      } else {
        AppToast.show(
          context,
          'Package installer opened. Tap "More details" ➔ "Install anyway" if Play Protect appears.',
          isError: false,
          icon: Icons.install_mobile_rounded,
          duration: const Duration(seconds: 4),
        );
      }
    } finally {
      if (mounted) setState(() => _isInstalling = false);
    }
  }

  Future<void> _downloadApk() async {
    if (_finalOutputPath == null || !File(_finalOutputPath!).existsSync()) {
      AppToast.show(context, 'Artifact file not found on disk.', isError: true);
      return;
    }

    try {
      final sourceFile = File(_finalOutputPath!);
      final rawExt = p.extension(_finalOutputPath!);
      final safeAppName = (widget.project.name.isNotEmpty ? widget.project.name : 'App')
          .replaceAll(RegExp(r'[^\w\s\.-]'), '')
          .replaceAll(' ', '_');
      final targetFileName = '${safeAppName}_v${widget.project.versionName}$rawExt';

      final savedPath = await ApkInstallerService.saveToDownloads(
        sourcePath: sourceFile.path,
        fileName: targetFileName,
      );

      if (savedPath != null && mounted) {
        AppToast.show(
          context,
          'Saved to Downloads: ${p.basename(savedPath)}',
          icon: Icons.download_done,
        );
      } else if (mounted) {
        AppToast.show(
          context,
          'Save cancelled or could not complete.',
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) {
        AppToast.show(context, 'Failed to save to Downloads: $e', isError: true);
      }
    }
  }

  void _shareArtifact() {
    if (_finalOutputPath != null && File(_finalOutputPath!).existsSync()) {
      SharePlus.instance.share(
        ShareParams(
          files: [XFile(_finalOutputPath!)],
          text: 'Exported APK from HTML App Builder',
        ),
      );
    }
  }

  void _showDiagnostics() {
    if (_finalOutputPath == null) return;
    showDialog(
      context: context,
      builder: (ctx) => BuildDiagnosticsDialog(
        artifactPath: _finalOutputPath!,
        validationReport: _validationReport,
        signingAlias: _selectedSigningProfile?.keyAlias ?? 'androiddebugkey',
        logs: _logs.join('\n'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canInstall = _buildSuccess &&
        _finalOutputPath != null &&
        _finalOutputPath!.endsWith('.apk');

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(
                          Icons.build_circle,
                          color: AppTheme.primarySky,
                          size: 24,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Build Studio – ${widget.project.name}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!_isBuilding)
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                ],
              ),
              const SizedBox(height: 16),

              if (!_isBuilding && !_buildSuccess) ...[
                // Pre-Build Configuration Summary Card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.cardBg(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.borderCol(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.tune, color: AppTheme.primarySky, size: 18),
                              SizedBox(width: 8),
                              Text(
                                'Target Build Configuration',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            ],
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (ctx) => ProjectCustomizationScreen(project: widget.project),
                                ),
                              );
                              _loadProjectConfiguration();
                            },
                            icon: const Icon(Icons.edit, size: 14),
                            label: const Text('Customize', style: TextStyle(fontSize: 12)),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 16),
                      if (_isLoadingConfig)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
                        )
                      else ...[
                        Row(
                          children: [
                            const Text('App Name: ', style: TextStyle(color: AppTheme.mutedText, fontSize: 12)),
                            Expanded(
                              child: Text(
                                _configuration?.appName ?? widget.project.name,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Text('Package ID: ', style: TextStyle(color: AppTheme.mutedText, fontSize: 12)),
                            Expanded(
                              child: Text(
                                _configuration?.packageId ?? widget.project.packageId,
                                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Text('Version: ', style: TextStyle(color: AppTheme.mutedText, fontSize: 12)),
                            Text(
                              '${_configuration?.versionName ?? widget.project.versionName} (code: ${_configuration?.versionCode ?? widget.project.versionCode})',
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                            ),
                            const Spacer(),
                            const Text('Display: ', style: TextStyle(color: AppTheme.mutedText, fontSize: 12)),
                            Text(
                              _configuration?.displayMode ?? 'default',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Permissions: ', style: TextStyle(color: AppTheme.mutedText, fontSize: 12)),
                            Expanded(
                              child: Text(
                                _approvedPermissions.isEmpty
                                    ? 'None (offline only)'
                                    : '${_approvedPermissions.length} approved (${_approvedPermissions.map((p) => p.split('.').last).take(3).join(', ')}${_approvedPermissions.length > 3 ? '...' : ''})',
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (_validationWarning != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.error.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.error.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: AppTheme.error, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _validationWarning!,
                            style: const TextStyle(color: AppTheme.error, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),

                const Text(
                  'Artifact Format',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: AppTheme.mutedText,
                  ),
                ),
                const SizedBox(height: 8),
                RadioGroup<BuildType>(
                  groupValue: _selectedBuildType,
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedBuildType = val;
                        // If selecting AAB and current profile is default, reset it so user must pick/generate a key
                        if (val == BuildType.releaseAab &&
                            (_selectedSigningProfile == null || _selectedSigningProfile!.isBuiltInDefault)) {
                          _selectedSigningProfile = null;
                        }
                      });
                    }
                  },
                  child: Column(
                    children: const [
                      RadioListTile<BuildType>(
                        title: Text('Signed Release APK (Recommended)'),
                        subtitle: Text(
                          'Ready to install directly on physical Android phones or sideload.',
                        ),
                        value: BuildType.signedApk,
                      ),
                      RadioListTile<BuildType>(
                        title: Text('Debug APK'),
                        subtitle: Text('Signed with standard Android debug key for testing.'),
                        value: BuildType.debugApk,
                      ),
                      RadioListTile<BuildType>(
                        title: Text('Release AAB (Android App Bundle)'),
                        subtitle: Text(
                          'Publishing bundle format for Google Play Store upload.',
                        ),
                        value: BuildType.releaseAab,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Keystore profile selector for signed release / release AAB
                if (_selectedBuildType == BuildType.signedApk ||
                    _selectedBuildType == BuildType.releaseAab) ...[
                  Builder(
                    builder: (context) {
                      final isAab = _selectedBuildType == BuildType.releaseAab;
                      final isCustomKey = _selectedSigningProfile != null && !_selectedSigningProfile!.isBuiltInDefault;
                      final isAabMissingKey = isAab && !isCustomKey;

                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: isAabMissingKey
                              ? AppTheme.warning.withValues(alpha: 0.08)
                              : AppTheme.cardBg(context),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isAabMissingKey
                                ? AppTheme.warning.withValues(alpha: 0.6)
                                : isCustomKey
                                    ? AppTheme.success.withValues(alpha: 0.6)
                                    : AppTheme.borderCol(context),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: (isAabMissingKey
                                        ? AppTheme.warning
                                        : isCustomKey
                                            ? AppTheme.success
                                            : AppTheme.primarySky)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                isAabMissingKey
                                    ? Icons.warning_amber_rounded
                                    : isCustomKey
                                        ? Icons.verified_rounded
                                        : Icons.vpn_key_rounded,
                                color: isAabMissingKey
                                    ? AppTheme.warning
                                    : isCustomKey
                                        ? AppTheme.success
                                        : AppTheme.primarySky,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          isAabMissingKey
                                              ? 'Custom Keystore Required'
                                              : isCustomKey
                                                  ? _selectedSigningProfile!.profileName
                                                  : 'Unique App Signing Key (Auto)',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            color: isAabMissingKey ? AppTheme.warning : null,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (isAabMissingKey) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: AppTheme.warning.withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(4),
                                            border: Border.all(color: AppTheme.warning.withValues(alpha: 0.4)),
                                          ),
                                          child: const Text(
                                            'AAB Required',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: AppTheme.warning,
                                            ),
                                          ),
                                        ),
                                      ] else if (!isAab && !isCustomKey) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: AppTheme.success.withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(4),
                                            border: Border.all(color: AppTheme.success.withValues(alpha: 0.3)),
                                          ),
                                          child: const Text(
                                            'Unique Per App',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: AppTheme.success,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    isAabMissingKey
                                        ? 'Google Play requires developer-owned keystores. Default key cannot be used.'
                                        : isCustomKey
                                            ? 'Alias: ${_selectedSigningProfile!.keyAlias} • Developer Keystore'
                                            : 'Auto-generated per app • signature stays stable across rebuilds',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isAabMissingKey
                                          ? AppTheme.warning.withValues(alpha: 0.9)
                                          : AppTheme.mutedText,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            isAabMissingKey
                                ? ElevatedButton(
                                    onPressed: _chooseKeystore,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.warning,
                                      foregroundColor: Colors.black,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    child: const Text(
                                      'Choose Key',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  )
                                : OutlinedButton(
                                    onPressed: _chooseKeystore,
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    child: const Text('Change Keystore', style: TextStyle(fontSize: 12)),
                                  ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                ],
              ],

              // Progress Section
              if (_isBuilding || _buildSuccess) ...[
                LinearProgressIndicator(
                  value: _progress,
                  backgroundColor: AppTheme.darkCard,
                  color: _buildSuccess ? AppTheme.success : AppTheme.primarySky,
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _currentStage,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: _buildSuccess ? AppTheme.success : AppTheme.primarySky,
                      ),
                    ),
                    Text(
                      '${(_progress * 100).toInt()}%',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _statusMessage,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.mutedText,
                  ),
                ),
                const SizedBox(height: 14),

                // Validation Checklist Card (if report ready)
                if (_validationReport != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _validationReport!.isValid
                          ? AppTheme.success.withValues(alpha: 0.08)
                          : AppTheme.warning.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _validationReport!.isValid
                            ? AppTheme.success.withValues(alpha: 0.3)
                            : AppTheme.warning.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _validationReport!.isValid
                                      ? Icons.verified_user
                                      : Icons.warning_amber_rounded,
                                  color: _validationReport!.isValid
                                      ? AppTheme.success
                                      : AppTheme.warning,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _validationReport!.isValid
                                      ? 'Package Integrity Verified'
                                      : 'Validation Issues Detected',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: _validationReport!.isValid
                                        ? AppTheme.success
                                        : AppTheme.warning,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: (_validationReport!.isValid ? AppTheme.success : AppTheme.warning).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                _validationReport!.summaryText,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: _validationReport!.isValid ? AppTheme.success : AppTheme.warning,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Size: ${(_validationReport!.fileSizeBytes / 1024).toStringAsFixed(1)} KB • Android 15 Compatible',
                          style: const TextStyle(fontSize: 11, color: AppTheme.mutedText),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // Live Logs Terminal Box
                Container(
                  height: 130,
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.darkBorder),
                  ),
                  child: ListView.builder(
                    itemCount: _logs.length,
                    itemBuilder: (ctx, i) {
                      return Text(
                        _logs[i],
                        style: const TextStyle(
                          color: AppTheme.success,
                          fontFamily: 'monospace',
                          fontSize: 11,
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Play Protect Guide Banner on Successful APK Build
              if (_buildSuccess && _finalOutputPath != null && _finalOutputPath!.endsWith('.apk')) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppTheme.primarySky.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.primarySky.withValues(alpha: 0.25)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.shield_outlined, color: AppTheme.primarySky, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Google Play Protect Tip: When installing, Android may show an "Unrecognized developer" check. Tap "More details" ➔ "Install anyway" to install your locally built app.',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppTheme.primarySky.withValues(alpha: 0.95),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_buildSuccess && _finalOutputPath != null)
                    TextButton.icon(
                      onPressed: _showDiagnostics,
                      icon: const Icon(Icons.analytics_outlined, size: 16),
                      label: const Text('Diagnostics', style: TextStyle(fontSize: 12)),
                    )
                  else
                    const SizedBox.shrink(),

                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: [
                      if (!_isBuilding)
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(_buildSuccess ? 'Done' : 'Cancel'),
                        ),
                      if (!_isBuilding && !_buildSuccess)
                        ElevatedButton.icon(
                          onPressed: (_validationWarning == null && !_isLoadingConfig) ? _startBuild : null,
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Start Local Build'),
                        ),
                      if (_buildSuccess) ...[
                        OutlinedButton.icon(
                          onPressed: _downloadApk,
                          icon: const Icon(Icons.download, size: 16),
                          label: const Text('Download APK'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _shareArtifact,
                          icon: const Icon(Icons.share, size: 16),
                          label: const Text('Share / Export'),
                        ),
                        if (_finalOutputPath != null && _finalOutputPath!.endsWith('.apk'))
                          ElevatedButton.icon(
                            onPressed: (canInstall && !_isInstalling) ? _installApk : null,
                            icon: _isInstalling
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.install_mobile, size: 16),
                            label: const Text('Install on Device'),
                          ),
                      ],
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
