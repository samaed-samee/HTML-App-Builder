import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../../../core/config/app_theme.dart';
import '../../../core/filesystem/file_storage_service.dart';
import '../../../models/project.dart';
import '../../../models/project_configuration.dart';
import '../../../shared/providers.dart';
import '../../ai_permissions/presentation/unified_features_permissions_screen.dart';
import '../../native_conversion/presentation/native_compatibility_screen.dart';
import 'widgets/device_preview_mockup.dart';

class ProjectCustomizationDialog extends ConsumerStatefulWidget {
  final Project project;

  const ProjectCustomizationDialog({super.key, required this.project});

  @override
  ConsumerState<ProjectCustomizationDialog> createState() => _ProjectCustomizationDialogState();
}

class _ProjectCustomizationDialogState extends ConsumerState<ProjectCustomizationDialog> {
  late TextEditingController _nameController;
  late TextEditingController _packageIdController;
  late TextEditingController _versionNameController;
  late TextEditingController _versionCodeController;
  late TextEditingController _statusBarColorController;
  late TextEditingController _navigationBarColorController;

  String _orientation = 'unspecified';
  String _themeMode = 'system';
  String _appIconPath = '';

  // Display & System Bars configuration
  String _displayMode = 'default'; // 'default', 'fullscreen', 'custom'
  bool _showStatusBar = true;
  String _statusBarColor = '#212121';
  String _statusBarIconColor = 'auto'; // 'auto', 'light', 'dark'
  bool _showNavigationBar = true;
  String _navigationBarColor = '#212121';
  String _navigationBarIconColor = 'auto'; // 'auto', 'light', 'dark'

  // Back Button & Exit Behavior
  bool _useNativeExitDialog = false;
  bool _preserveHtmlExitDialog = true;
  bool _enableHistoryNavigation = true;

  // Permission Behavior
  bool _requestPermissionsAtStartup = false;
  bool _requestPermissionsOnFeature = true;
  bool _showPermissionRationale = true;
  bool _allowManualPermissionRetry = true;

  String? _webUrl;
  bool _pullToRefresh = true;
  bool _showLoadingBar = true;
  bool _offlineCache = true;

  // Security & privacy — all three default OFF.
  bool _allowBackup = false;
  bool _thirdPartyCookies = false;
  bool _allowMixedContent = false;

  /// Website-only options (pull-to-refresh, loading bar, offline cache) are
  /// shown only for Website URL projects, not File/ZIP imports.
  bool get _isWebsiteProject => (_webUrl ?? '').trim().isNotEmpty;

  List<String> _approvedPermissions = [
    'android.permission.INTERNET',
    'android.permission.ACCESS_NETWORK_STATE',
  ];

  bool _isLoading = true;
  bool _hasAttemptedSave = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.project.name);
    _packageIdController = TextEditingController(text: widget.project.packageId);
    _versionNameController = TextEditingController(text: widget.project.versionName);
    _versionCodeController = TextEditingController(text: widget.project.versionCode.toString());
    _statusBarColorController = TextEditingController(text: '#212121');
    _navigationBarColorController = TextEditingController(text: '#212121');
    _loadConfiguration();
  }

  Future<void> _loadConfiguration() async {
    final repo = ref.read(projectRepositoryProvider);
    final config = await repo.getConfiguration(widget.project.id);
    final perms = await repo.getApprovedPermissions(widget.project.id);

    if (mounted) {
      setState(() {
        if (config != null) {
          _nameController.text = config.appName;
          _packageIdController.text = config.packageId;
          _versionNameController.text = config.versionName;
          _versionCodeController.text = config.versionCode.toString();
          _orientation = config.orientation;
          _themeMode = config.themeMode;
          _appIconPath = config.appIconPath ?? '';
          _displayMode = config.displayMode;
          _showStatusBar = config.showStatusBar;
          _statusBarColor = config.statusBarColor;
          _statusBarIconColor = config.statusBarIconColor;
          _showNavigationBar = config.showNavigationBar;
          _navigationBarColor = config.navigationBarColor;
          _navigationBarIconColor = config.navigationBarIconColor;
          _useNativeExitDialog = config.useNativeExitDialog;
          _preserveHtmlExitDialog = config.preserveHtmlExitDialog;
          // Invariant: preserve and material may never both be on.
          if (_preserveHtmlExitDialog) {
            _useNativeExitDialog = false;
          }
          _enableHistoryNavigation = config.enableHistoryNavigation;
          _requestPermissionsAtStartup = config.requestPermissionsAtStartup;
          _requestPermissionsOnFeature = config.requestPermissionsOnFeature;
          _showPermissionRationale = config.showPermissionRationale;
          _allowManualPermissionRetry = config.allowManualPermissionRetry;
          _webUrl = config.webUrl;
          _pullToRefresh = config.pullToRefresh;
          _showLoadingBar = config.showLoadingBar;
          _offlineCache = config.offlineCache;
          _allowBackup = config.allowBackup;
          _thirdPartyCookies = config.thirdPartyCookies;
          _allowMixedContent = config.allowMixedContent;
          _statusBarColorController.text = config.statusBarColor;
          _navigationBarColorController.text = config.navigationBarColor;
          _approvedPermissions = config.approvedPermissions.isNotEmpty ? config.approvedPermissions : perms;
        } else {
          _approvedPermissions = perms;
        }
        _isLoading = false;
      });
    }
  }

  String? _validatePackageId(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return 'Package ID cannot be empty';
    if (trimmed.contains(' ')) return 'Package ID cannot contain spaces';
    final regex = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)+$');
    if (!regex.hasMatch(trimmed)) {
      return 'Invalid package format (e.g. com.example.myapp). Must have >= 2 segments.';
    }
    return null;
  }

  String? _validateVersionCode(String value) {
    final trimmed = value.trim();
    final code = int.tryParse(trimmed);
    if (code == null || code < 1) {
      return 'Version code must be a positive integer >= 1';
    }
    return null;
  }

  String? _validateAppName(String value) {
    if (value.trim().isEmpty) return 'Application name cannot be empty';
    return null;
  }

  String? _validateVersionName(String value) {
    if (value.trim().isEmpty) return 'Version name cannot be empty';
    return null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _packageIdController.dispose();
    _versionNameController.dispose();
    _versionCodeController.dispose();
    _statusBarColorController.dispose();
    _navigationBarColorController.dispose();
    super.dispose();
  }

  Future<void> _pickCustomIcon() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
      );

      if (file != null && file.path != null) {
        final pickedFile = File(file.path!);
        if (await pickedFile.exists()) {
          final storage = FileStorageService();
          final projDir = await storage.getProjectDirectory(widget.project.id);
          final ext = p.extension(pickedFile.path).toLowerCase();
          final permanentFile = File(p.join(projDir.path, 'app_icon$ext'));
          await pickedFile.copy(permanentFile.path);
          setState(() {
            _appIconPath = permanentFile.path;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        AppToast.show(
          context,
          'Failed to pick icon: $e',
          isError: true,
        );
      }
    }
  }

  void _restoreDefaultIcon() {
    setState(() {
      _appIconPath = '';
    });
  }

  Future<void> _saveConfiguration() async {
    setState(() => _hasAttemptedSave = true);

    final appNameErr = _validateAppName(_nameController.text);
    final packageIdErr = _validatePackageId(_packageIdController.text);
    final versionNameErr = _validateVersionName(_versionNameController.text);
    final versionCodeErr = _validateVersionCode(_versionCodeController.text);

    final firstError = appNameErr ?? packageIdErr ?? versionNameErr ?? versionCodeErr;
    if (firstError != null) {
      AppToast.show(
        context,
        firstError,
        isError: true,
      );
      return;
    }

    final repo = ref.read(projectRepositoryProvider);
    final updatedConfig = ProjectConfiguration(
      id: 'cfg_${widget.project.id}',
      projectId: widget.project.id,
      appName: _nameController.text.trim(),
      packageId: _packageIdController.text.trim(),
      versionName: _versionNameController.text.trim(),
      versionCode: int.tryParse(_versionCodeController.text.trim()) ?? 1,
      orientation: _orientation,
      themeMode: _themeMode,
      appIconPath: _appIconPath,
      displayMode: _displayMode,
      showStatusBar: _showStatusBar,
      statusBarColor: _statusBarColor,
      statusBarIconColor: _statusBarIconColor,
      showNavigationBar: _showNavigationBar,
      navigationBarColor: _navigationBarColor,
      navigationBarIconColor: _navigationBarIconColor,
      useNativeExitDialog: _useNativeExitDialog,
      preserveHtmlExitDialog: _preserveHtmlExitDialog,
      enableHistoryNavigation: _enableHistoryNavigation,
      requestPermissionsAtStartup: _requestPermissionsAtStartup,
      requestPermissionsOnFeature: _requestPermissionsOnFeature,
      showPermissionRationale: _showPermissionRationale,
      allowManualPermissionRetry: _allowManualPermissionRetry,
      approvedPermissions: _approvedPermissions,
      webUrl: _webUrl,
      pullToRefresh: _pullToRefresh,
      showLoadingBar: _showLoadingBar,
      offlineCache: _offlineCache,
      allowBackup: _allowBackup,
      thirdPartyCookies: _thirdPartyCookies,
      allowMixedContent: _allowMixedContent,
    );

    await repo.updateConfiguration(updatedConfig);
    await repo.saveApprovedPermissions(widget.project.id, _approvedPermissions);

    // Also update project table fields
    final updatedProject = widget.project.copyWith(
      name: updatedConfig.appName,
      packageId: updatedConfig.packageId,
      versionName: updatedConfig.versionName,
      versionCode: updatedConfig.versionCode,
      updatedAt: DateTime.now(),
    );
    await repo.updateProject(updatedProject);
    await ref.read(projectsProvider.notifier).refresh();

    if (mounted) {
      Navigator.of(context).pop(updatedConfig);
      AppToast.show(
        context,
        'Project configuration saved!',
        icon: Icons.check_circle_rounded,
      );
    }
  }

  Color _parseColor(String hex) {
    try {
      final clean = hex.replaceAll('#', '').trim().toLowerCase();
      if (clean == 'transparent' || clean == '00000000') return Colors.transparent;
      if (clean.length == 6) return Color(int.parse('FF$clean', radix: 16));
      if (clean.length == 8) return Color(int.parse(clean, radix: 16));
    } catch (_) {}
    return const Color(0xFF808080);
  }

  Widget _buildDisplayModeTile({
    required String mode,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final isSelected = _displayMode == mode;
    return InkWell(
      onTap: () {
        setState(() {
          _displayMode = mode;
          if (mode == 'default') {
            _showStatusBar = true;
            _showNavigationBar = true;
          } else if (mode == 'fullscreen') {
            _showStatusBar = false;
            _showNavigationBar = false;
          }
        });
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primarySky.withValues(alpha: 0.12) : AppTheme.darkCard,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? AppTheme.primarySky : AppTheme.darkBorder,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isSelected ? AppTheme.primarySky.withValues(alpha: 0.2) : Colors.black26,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: isSelected ? AppTheme.primarySky : AppTheme.mutedText, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                          color: isSelected ? Colors.white : Colors.white70,
                        ),
                      ),
                      if (mode == 'default') ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.primarySky.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text('Default', style: TextStyle(fontSize: 9, color: AppTheme.primarySky, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 11, color: AppTheme.mutedText),
                  ),
                ],
              ),
            ),
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? AppTheme.primarySky : AppTheme.mutedText,
                  width: 2,
                ),
              ),
              child: isSelected
                  ? Center(
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTheme.primarySky,
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildColorPresetChip({
    required String label,
    required String hexValue,
    required String currentValue,
    required ValueChanged<String> onSelected,
    bool isTransparent = false,
  }) {
    final isSelected = currentValue.toLowerCase() == hexValue.toLowerCase();
    final color = isTransparent ? Colors.transparent : _parseColor(hexValue);
    return GestureDetector(
      onTap: () => onSelected(hexValue),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primarySky.withValues(alpha: 0.18) : AppTheme.darkCard,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? AppTheme.primarySky : AppTheme.darkBorder,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white38, width: 1),
              ),
              child: isTransparent
                  ? const Icon(Icons.block, size: 10, color: Colors.white70)
                  : null,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? AppTheme.primarySky : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIconContrastSelector({
    required String currentValue,
    required ValueChanged<String> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Icon Contrast',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.mutedText),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: const Text('Auto Contrast (Recommended)'),
              selected: currentValue == 'auto',
              onSelected: (sel) {
                if (sel) onChanged('auto');
              },
            ),
            ChoiceChip(
              label: const Text('Light / White Icons'),
              selected: currentValue == 'light',
              onSelected: (sel) {
                if (sel) onChanged('light');
              },
            ),
            ChoiceChip(
              label: const Text('Dark / Black Icons'),
              selected: currentValue == 'dark',
              onSelected: (sel) {
                if (sel) onChanged('dark');
              },
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Dialog(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Loading settings...'),
            ],
          ),
        ),
      );
    }

    final hasCustomIcon = _appIconPath.isNotEmpty && File(_appIconPath).existsSync();

    final isFullscreen = _displayMode == 'fullscreen';
    final isCustom = _displayMode == 'custom';
    final effectiveShowStatusBar = isFullscreen ? false : (isCustom ? _showStatusBar : true);
    final effectiveShowNavBar = isFullscreen ? false : (isCustom ? _showNavigationBar : true);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        constraints: BoxConstraints(
          maxWidth: 580,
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
                  const Expanded(
                    child: Text(
                      'App Customization',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Application Launcher Icon
              const Text(
                'Application Launcher Icon',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.mutedText),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.darkCard,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.darkBorder),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: Colors.black38,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.primarySky.withValues(alpha: 0.3)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: hasCustomIcon
                          ? Image.file(
                              File(_appIconPath),
                              fit: BoxFit.cover,
                            )
                          : const Center(
                              child: Icon(
                                Icons.android,
                                color: AppTheme.primarySky,
                                size: 36,
                              ),
                            ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hasCustomIcon ? 'Custom Icon Selected' : 'Default Capacitor Icon',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            hasCustomIcon
                                ? 'Auto-scaled to mdpi, hdpi, xhdpi, xxhdpi & xxxhdpi.'
                                : 'Upload a 512x512 PNG/JPG icon to brand your Android app.',
                            style: const TextStyle(fontSize: 11, color: AppTheme.mutedText),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _pickCustomIcon,
                                icon: const Icon(Icons.upload_file, size: 16),
                                label: Text(hasCustomIcon ? 'Change Icon' : 'Select Icon'),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  textStyle: const TextStyle(fontSize: 12),
                                ),
                              ),
                              if (hasCustomIcon)
                                TextButton(
                                  onPressed: _restoreDefaultIcon,
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                    textStyle: const TextStyle(fontSize: 12, color: AppTheme.mutedText),
                                  ),
                                  child: const Text('Restore Default'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              TextField(
                controller: _nameController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'App Name',
                  hintText: 'e.g. My Shopping App',
                  prefixIcon: const Icon(Icons.badge_outlined),
                  errorText: _hasAttemptedSave ? _validateAppName(_nameController.text) : null,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _packageIdController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Android Package ID',
                  hintText: 'com.company.app',
                  prefixIcon: const Icon(Icons.fingerprint),
                  errorText: _hasAttemptedSave ? _validatePackageId(_packageIdController.text) : null,
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (ctx, constraints) {
                  if (constraints.maxWidth < 360) {
                    return Column(
                      children: [
                        TextField(
                          controller: _versionNameController,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Version Name',
                            hintText: '1.0.0',
                            errorText: _hasAttemptedSave ? _validateVersionName(_versionNameController.text) : null,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _versionCodeController,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Version Code',
                            hintText: '1',
                            errorText: _hasAttemptedSave ? _validateVersionCode(_versionCodeController.text) : null,
                          ),
                        ),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _versionNameController,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Version Name',
                            hintText: '1.0.0',
                            errorText: _hasAttemptedSave ? _validateVersionName(_versionNameController.text) : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _versionCodeController,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Version Code',
                            hintText: '1',
                            errorText: _hasAttemptedSave ? _validateVersionCode(_versionCodeController.text) : null,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),

              // Permissions Section in Customize Dialog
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.security, color: AppTheme.primarySky, size: 20),
                            const SizedBox(width: 8),
                            const Text(
                              'Android Permissions',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppTheme.primarySky.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${_approvedPermissions.length} approved',
                            style: const TextStyle(
                              color: AppTheme.primarySky,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _approvedPermissions.isEmpty
                          ? 'No permissions currently approved. Only basic offline WebView will operate.'
                          : _approvedPermissions.map((p) => p.split('.').last).join(', '),
                      style: const TextStyle(fontSize: 11, color: AppTheme.mutedText),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (ctx) => UnifiedFeaturesPermissionsScreen(project: widget.project),
                          ),
                        );
                        final saved = await ref.read(projectRepositoryProvider).getApprovedPermissions(widget.project.id);
                        if (mounted) {
                          setState(() {
                            _approvedPermissions = saved;
                          });
                        }
                      },
                      icon: const Icon(Icons.security_outlined, size: 16),
                      label: const Text('Configure Permissions & Features', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Native Android Feature Conversion Section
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.transform, color: AppTheme.primarySky, size: 20),
                            SizedBox(width: 8),
                            Text(
                              'Native Feature Conversion',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'Active Bridge',
                            style: TextStyle(
                              color: Colors.greenAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Converts HTML/JS alert(), prompt(), confirm(), mailto:, tel:, file uploads, downloads, clipboard, and Web Share to native Android APIs.',
                      style: TextStyle(fontSize: 11, color: AppTheme.mutedText),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (ctx) => NativeCompatibilityScreen(project: widget.project),
                          ),
                        );
                      },
                      icon: const Icon(Icons.bolt, size: 16),
                      label: const Text('Review & Configure Native Conversion', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Screen Orientation',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.mutedText),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: _orientation,
                decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 12)),
                items: const [
                  DropdownMenuItem(value: 'unspecified', child: Text('Default / Auto Rotate')),
                  DropdownMenuItem(value: 'portrait', child: Text('Portrait Only')),
                  DropdownMenuItem(value: 'landscape', child: Text('Landscape Only')),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _orientation = val);
                },
              ),

              const SizedBox(height: 24),
              const Divider(color: AppTheme.darkBorder),
              const SizedBox(height: 16),

              // ==========================================
              // SECTION: DISPLAY & SYSTEM BARS
              // ==========================================
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppTheme.primarySky.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(Icons.smartphone, size: 20, color: AppTheme.primarySky),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Display & System Bars',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        Text(
                          'Configure Android 15 edge-to-edge window insets, status bar, and bottom navigation bar.',
                          style: TextStyle(fontSize: 11, color: AppTheme.mutedText),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Interactive Live Device Preview Mockup
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.darkBorder),
                ),
                child: DevicePreviewMockup(
                  appName: _nameController.text.trim().isNotEmpty ? _nameController.text.trim() : widget.project.name,
                  displayMode: _displayMode,
                  showStatusBar: _showStatusBar,
                  statusBarColor: _statusBarColor,
                  statusBarIconColor: _statusBarIconColor,
                  showNavigationBar: _showNavigationBar,
                  navigationBarColor: _navigationBarColor,
                  navigationBarIconColor: _navigationBarIconColor,
                  appIconPath: _appIconPath,
                ),
              ),
              const SizedBox(height: 18),

              // Display Mode Options
              const Text(
                'Display Mode',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.mutedText),
              ),
              const SizedBox(height: 8),

              _buildDisplayModeTile(
                mode: 'default',
                title: 'Default Mode',
                subtitle: 'Status bar & bottom navigation bar visible. Web content displayed between system bars respecting Android safe areas.',
                icon: Icons.fit_screen,
              ),
              const SizedBox(height: 8),

              _buildDisplayModeTile(
                mode: 'fullscreen',
                title: 'Fullscreen Mode',
                subtitle: 'Hides status and navigation bars completely in immersive sticky mode. Content occupies 100% of the display.',
                icon: Icons.fullscreen,
              ),
              const SizedBox(height: 8),

              _buildDisplayModeTile(
                mode: 'custom',
                title: 'Custom Mode',
                subtitle: 'Independently control visibility of the status bar and bottom navigation bar.',
                icon: Icons.tune,
              ),

              // Custom Mode Controls
              if (isCustom) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.darkCard,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.primarySky.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Independent System Bar Visibility',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.primarySky),
                      ),
                      const SizedBox(height: 4),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Status Bar', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                        subtitle: Text(
                          _showStatusBar ? 'Status bar is visible' : 'Status bar is hidden',
                          style: const TextStyle(fontSize: 11, color: AppTheme.mutedText),
                        ),
                        value: _showStatusBar,
                        activeThumbColor: AppTheme.primarySky,
                        onChanged: (val) => setState(() => _showStatusBar = val),
                      ),
                      const Divider(height: 8, color: AppTheme.darkBorder),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Bottom Navigation Bar', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                        subtitle: Text(
                          _showNavigationBar ? 'Bottom navigation bar is visible' : 'Bottom navigation bar is hidden',
                          style: const TextStyle(fontSize: 11, color: AppTheme.mutedText),
                        ),
                        value: _showNavigationBar,
                        activeThumbColor: AppTheme.primarySky,
                        onChanged: (val) => setState(() => _showNavigationBar = val),
                      ),
                    ],
                  ),
                ),
              ],

              // Fullscreen Mode Note
              if (isFullscreen) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.primarySky.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.primarySky.withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline, size: 18, color: AppTheme.primarySky),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Immersive sticky mode will hide system bars. A swipe from the screen edge reveals transient bars that automatically auto-hide.',
                          style: TextStyle(fontSize: 11, color: Colors.white70),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Status Bar Appearance Section
              if (effectiveShowStatusBar) ...[
                const SizedBox(height: 20),
                const Text(
                  'Status Bar Appearance',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.mutedText),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.darkCard,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.darkBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Background Color Presets',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white70),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _buildColorPresetChip(
                            label: 'Dark Grey (Default)',
                            hexValue: '#212121',
                            currentValue: _statusBarColor,
                            onSelected: (val) {
                              setState(() {
                                _statusBarColor = val;
                                _statusBarColorController.text = val;
                              });
                            },
                          ),
                          _buildColorPresetChip(
                            label: 'Medium Grey',
                            hexValue: '#808080',
                            currentValue: _statusBarColor,
                            onSelected: (val) {
                              setState(() {
                                _statusBarColor = val;
                                _statusBarColorController.text = val;
                              });
                            },
                          ),
                          _buildColorPresetChip(
                            label: 'Black',
                            hexValue: '#000000',
                            currentValue: _statusBarColor,
                            onSelected: (val) {
                              setState(() {
                                _statusBarColor = val;
                                _statusBarColorController.text = val;
                              });
                            },
                          ),
                          _buildColorPresetChip(
                            label: 'White',
                            hexValue: '#FFFFFF',
                            currentValue: _statusBarColor,
                            onSelected: (val) {
                              setState(() {
                                _statusBarColor = val;
                                _statusBarColorController.text = val;
                              });
                            },
                          ),
                          _buildColorPresetChip(
                            label: 'Sky Blue',
                            hexValue: '#0284C7',
                            currentValue: _statusBarColor,
                            onSelected: (val) {
                              setState(() {
                                _statusBarColor = val;
                                _statusBarColorController.text = val;
                              });
                            },
                          ),
                          _buildColorPresetChip(
                            label: 'Dark Slate',
                            hexValue: '#0F172A',
                            currentValue: _statusBarColor,
                            onSelected: (val) {
                              setState(() {
                                _statusBarColor = val;
                                _statusBarColorController.text = val;
                              });
                            },
                          ),
                          _buildColorPresetChip(
                            label: 'Transparent',
                            hexValue: 'transparent',
                            currentValue: _statusBarColor,
                            isTransparent: true,
                            onSelected: (val) {
                              setState(() {
                                _statusBarColor = val;
                                _statusBarColorController.text = val;
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: _parseColor(_statusBarColor),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.white30),
                            ),
                            child: _statusBarColor.toLowerCase() == 'transparent'
                                ? const Icon(Icons.block, size: 16, color: Colors.white70)
                                : null,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _statusBarColorController,
                              decoration: const InputDecoration(
                                labelText: 'Custom Status Bar Color (HEX or "transparent")',
                                hintText: '#808080',
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                              ),
                              onChanged: (val) {
                                final clean = val.trim();
                                if (clean.isNotEmpty) {
                                  setState(() => _statusBarColor = clean);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _buildIconContrastSelector(
                        currentValue: _statusBarIconColor,
                        onChanged: (val) => setState(() => _statusBarIconColor = val),
                      ),
                    ],
                  ),
                ),
              ],

              // Bottom Navigation Bar Appearance Section
              if (effectiveShowNavBar) ...[
                const SizedBox(height: 20),
                const Text(
                  'Bottom Navigation Bar Appearance',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.mutedText),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.darkCard,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.darkBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Background Color Presets',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white70),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _buildColorPresetChip(
                            label: 'Dark Grey (Default)',
                            hexValue: '#212121',
                            currentValue: _navigationBarColor,
                            onSelected: (val) {
                              setState(() {
                                _navigationBarColor = val;
                                _navigationBarColorController.text = val;
                              });
                            },
                          ),
                          _buildColorPresetChip(
                            label: 'Medium Grey',
                            hexValue: '#808080',
                            currentValue: _navigationBarColor,
                            onSelected: (val) {
                              setState(() {
                                _navigationBarColor = val;
                                _navigationBarColorController.text = val;
                              });
                            },
                          ),
                          _buildColorPresetChip(
                            label: 'Black',
                            hexValue: '#000000',
                            currentValue: _navigationBarColor,
                            onSelected: (val) {
                              setState(() {
                                _navigationBarColor = val;
                                _navigationBarColorController.text = val;
                              });
                            },
                          ),
                          _buildColorPresetChip(
                            label: 'White',
                            hexValue: '#FFFFFF',
                            currentValue: _navigationBarColor,
                            onSelected: (val) {
                              setState(() {
                                _navigationBarColor = val;
                                _navigationBarColorController.text = val;
                              });
                            },
                          ),
                          _buildColorPresetChip(
                            label: 'Sky Blue',
                            hexValue: '#0284C7',
                            currentValue: _navigationBarColor,
                            onSelected: (val) {
                              setState(() {
                                _navigationBarColor = val;
                                _navigationBarColorController.text = val;
                              });
                            },
                          ),
                          _buildColorPresetChip(
                            label: 'Dark Slate',
                            hexValue: '#0F172A',
                            currentValue: _navigationBarColor,
                            onSelected: (val) {
                              setState(() {
                                _navigationBarColor = val;
                                _navigationBarColorController.text = val;
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: _parseColor(_navigationBarColor),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.white30),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _navigationBarColorController,
                              decoration: const InputDecoration(
                                labelText: 'Custom Navigation Bar Color (HEX)',
                                hintText: '#808080',
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                              ),
                              onChanged: (val) {
                                final clean = val.trim();
                                if (clean.isNotEmpty) {
                                  setState(() => _navigationBarColor = clean);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _buildIconContrastSelector(
                        currentValue: _navigationBarIconColor,
                        onChanged: (val) => setState(() => _navigationBarIconColor = val),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 24),
              const Divider(color: AppTheme.darkBorder),
              const SizedBox(height: 16),

              // ==========================================
              // SECTION: BACK BUTTON & EXIT BEHAVIOR
              // ==========================================
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppTheme.primarySky.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(Icons.arrow_back, size: 20, color: AppTheme.primarySky),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Back Button & Exit Behavior',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        Text(
                          'Configure Android physical, gesture, and 3-button back behavior without duplicate dialogs.',
                          style: TextStyle(fontSize: 11, color: AppTheme.mutedText),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.darkCard,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.darkBorder),
                ),
                child: Column(
                  children: [
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Preserve HTML Custom Exit Dialog', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      subtitle: const Text('Uses the web application\'s own exit dialog when Back is pressed on the root screen. Its Exit button closes the app. Enabled by default.', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                      value: _preserveHtmlExitDialog,
                      onChanged: (val) => setState(() {
                        _preserveHtmlExitDialog = val;
                        if (val) _useNativeExitDialog = false;
                      }),
                    ),
                    const Divider(height: 16),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Use Native Exit Confirmation Dialog', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      subtitle: const Text('Material confirmation dialog used only when the page has no HTML exit dialog. Optional, off by default; enabling it turns Preserve off. Both can be disabled.', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                      value: _useNativeExitDialog,
                      onChanged: (val) => setState(() {
                        _useNativeExitDialog = val;
                        if (val) _preserveHtmlExitDialog = false;
                      }),
                    ),
                    const Divider(height: 16),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Enable WebView Back Navigation', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      subtitle: const Text('Navigates backwards in web page history when Back is pressed before triggering exit.', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                      value: _enableHistoryNavigation,
                      onChanged: (val) => setState(() => _enableHistoryNavigation = val),
                    ),
                    // Website-only options — hidden for File/ZIP projects.
                    if (_isWebsiteProject) ...[
                      const Divider(height: 16),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Pull-to-Refresh Gesture', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                        subtitle: const Text('Swipe down at the top of the page to reload.', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                        value: _pullToRefresh,
                        onChanged: (val) => setState(() => _pullToRefresh = val),
                      ),
                      const Divider(height: 16),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Top Loading Progress Bar', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                        subtitle: const Text('Displays a thin progress bar at the top edge while pages load.', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                        value: _showLoadingBar,
                        onChanged: (val) => setState(() => _showLoadingBar = val),
                      ),
                      const Divider(height: 16),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Smart Offline Cache', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                        subtitle: const Text('Loads cached pages when offline and falls back to native retry screen.', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                        value: _offlineCache,
                        onChanged: (val) => setState(() => _offlineCache = val),
                      ),
                    ],
                    // Security & privacy — Cloud Backup shows for every
                    // project type; cookies/mixed content are website-build
                    // options only (ZIP builds block both permanently).
                    const Divider(height: 16),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Cloud Backup', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      subtitle: const Text('App data (preferences, web storage) joins Android device backups.', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                      value: _allowBackup,
                      onChanged: (val) => setState(() => _allowBackup = val),
                    ),
                    if (_isWebsiteProject) ...[
                      const Divider(height: 16),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Third-Party Cookies', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                        subtitle: const Text('Allows embedded frames (e.g. YouTube) to use their own cookies.', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                        value: _thirdPartyCookies,
                        onChanged: (val) => setState(() => _thirdPartyCookies = val),
                      ),
                      const Divider(height: 16),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('HTTP Video Links (Mixed Content)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                        subtitle: const Text('Lets http:// video/audio links play on the secure origin. Keep OFF unless you paste HTTP links.', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                        value: _allowMixedContent,
                        onChanged: (val) => setState(() => _allowMixedContent = val),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 24),
              const Divider(color: AppTheme.darkBorder),
              const SizedBox(height: 16),

              // ==========================================
              // SECTION: PERMISSION BEHAVIOR
              // ==========================================
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppTheme.primarySky.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(Icons.security, size: 20, color: AppTheme.primarySky),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Permission Behavior',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        Text(
                          'Control when and how runtime permissions (Microphone, Camera, Location) are requested.',
                          style: TextStyle(fontSize: 11, color: AppTheme.mutedText),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.darkCard,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.darkBorder),
                ),
                child: Column(
                  children: [
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Request Permissions at Startup', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      subtitle: const Text('OFF by default. When disabled, permissions are never forced upon opening the app.', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                      value: _requestPermissionsAtStartup,
                      onChanged: (val) => setState(() => _requestPermissionsAtStartup = val),
                    ),
                    const Divider(height: 16),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Request Permissions When Feature is Used', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      subtitle: const Text('Prompts for permission on-demand when user clicks Mic, Camera, or Location.', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                      value: _requestPermissionsOnFeature,
                      onChanged: (val) => setState(() => _requestPermissionsOnFeature = val),
                    ),
                    const Divider(height: 16),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Show Permission Explanation Before Request', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      subtitle: const Text('Explains why the permission is needed to increase user grant rates.', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                      value: _showPermissionRationale,
                      onChanged: (val) => setState(() => _showPermissionRationale = val),
                    ),
                    const Divider(height: 16),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Allow Manual Permission Retry', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      subtitle: const Text('Provides an Open Settings shortcut if permissions were permanently denied.', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                      value: _allowManualPermissionRetry,
                      onChanged: (val) => setState(() => _allowManualPermissionRetry = val),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: _saveConfiguration,
                    child: const Text('Save Settings'),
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
