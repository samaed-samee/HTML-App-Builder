// ignore_for_file: deprecated_member_use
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

/// Full-screen, modern Project Customization Studio.
/// Replaces cramped modal dialogs with a fluid, responsive tabbed interface
/// and live device mockup.
class ProjectCustomizationScreen extends ConsumerStatefulWidget {
  final Project project;

  const ProjectCustomizationScreen({super.key, required this.project});

  @override
  ConsumerState<ProjectCustomizationScreen> createState() =>
      _ProjectCustomizationScreenState();
}

class _ProjectCustomizationScreenState extends ConsumerState<ProjectCustomizationScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  late TextEditingController _nameController;
  late TextEditingController _packageIdController;
  late TextEditingController _versionNameController;
  late TextEditingController _versionCodeController;
  late TextEditingController _statusBarColorController;
  late TextEditingController _navigationBarColorController;

  String _orientation = 'unspecified';
  String _themeMode = 'system';
  String _appIconPath = '';

  String _displayMode = 'default'; // 'default', 'fullscreen', 'custom'
  bool _showStatusBar = true;
  String _statusBarColor = '#212121';
  String _statusBarIconColor = 'auto'; // 'auto', 'light', 'dark'
  bool _showNavigationBar = true;
  String _navigationBarColor = '#212121';
  String _navigationBarIconColor = 'auto'; // 'auto', 'light', 'dark'

  bool _useNativeExitDialog = false;
  bool _preserveHtmlExitDialog = true;
  bool _enableHistoryNavigation = true;

  bool _requestPermissionsAtStartup = false;
  bool _requestPermissionsOnFeature = true;
  bool _showPermissionRationale = true;
  bool _allowManualPermissionRetry = true;

  String? _webUrl;
  bool _pullToRefresh = true;
  bool _showLoadingBar = true;
  bool _offlineCache = true;
  bool _enableVideoGestures = true;

  // Security & privacy — all default OFF.
  bool _allowBackup = false;
  bool _thirdPartyCookies = false;
  bool _allowMixedContent = false;
  bool _webContentsDebuggingEnabled = false;

  /// Website-only options (pull-to-refresh, loading bar, offline cache) are
  /// shown only for Website URL projects, not File/ZIP imports.
  bool get _isWebsiteProject => (_webUrl ?? '').trim().isNotEmpty;

  List<String> _approvedPermissions = [
    'android.permission.INTERNET',
    'android.permission.ACCESS_NETWORK_STATE',
  ];

  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _nameController = TextEditingController(text: widget.project.name);
    _packageIdController = TextEditingController(text: widget.project.packageId);
    _versionNameController = TextEditingController(text: widget.project.versionName);
    _versionCodeController = TextEditingController(text: widget.project.versionCode.toString());
    _statusBarColorController = TextEditingController(text: '#212121');
    _navigationBarColorController = TextEditingController(text: '#212121');
    _loadConfiguration();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nameController.dispose();
    _packageIdController.dispose();
    _versionNameController.dispose();
    _versionCodeController.dispose();
    _statusBarColorController.dispose();
    _navigationBarColorController.dispose();
    super.dispose();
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
          _enableVideoGestures = config.enableVideoGestures;
          _allowBackup = config.allowBackup;
          _thirdPartyCookies = config.thirdPartyCookies;
          _allowMixedContent = config.allowMixedContent;
          _webContentsDebuggingEnabled = config.webContentsDebuggingEnabled;
          _statusBarColorController.text = config.statusBarColor;
          _navigationBarColorController.text = config.navigationBarColor;
          _approvedPermissions =
              config.approvedPermissions.isNotEmpty ? config.approvedPermissions : perms;
        } else {
          _approvedPermissions = perms;
        }
        _isLoading = false;
      });
    }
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
          if (mounted) {
            AppToast.show(context, 'App icon selected & auto-cropped for adaptive mipmaps!');
          }
        }
      }
    } catch (e) {
      if (mounted) {
        AppToast.show(context, 'Failed to pick icon: $e', isError: true);
      }
    }
  }

  void _restoreDefaultIcon() {
    setState(() {
      _appIconPath = '';
    });
    AppToast.show(context, 'Default launcher icon restored.');
  }

  Future<void> _saveConfiguration() async {
    final appName = _nameController.text.trim();
    final pkg = _packageIdController.text.trim();
    final vName = _versionNameController.text.trim();
    final vCode = int.tryParse(_versionCodeController.text.trim()) ?? 1;

    if (appName.isEmpty) {
      AppToast.show(context, 'App Name cannot be empty.', isError: true);
      return;
    }
    final pkgRegex = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)+$');
    if (!pkgRegex.hasMatch(pkg)) {
      AppToast.show(
        context,
        'Invalid Package ID ($pkg). Must have at least 2 segments (e.g. com.example.app).',
        isError: true,
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final repo = ref.read(projectRepositoryProvider);
      final updatedConfig = ProjectConfiguration(
        id: 'cfg_${widget.project.id}',
        projectId: widget.project.id,
        appName: appName,
        packageId: pkg,
        versionName: vName,
        versionCode: vCode,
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
        enableVideoGestures: _enableVideoGestures,
        allowBackup: _allowBackup,
        thirdPartyCookies: _thirdPartyCookies,
        allowMixedContent: _allowMixedContent,
        webContentsDebuggingEnabled: _webContentsDebuggingEnabled,
      );

      await repo.updateConfiguration(updatedConfig);
      await repo.saveApprovedPermissions(widget.project.id, _approvedPermissions);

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
        setState(() => _isSaving = false);
        AppToast.show(context, 'Project configuration saved successfully!');
        Navigator.pop(context, updatedConfig);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        AppToast.show(context, 'Error saving configuration: $e', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surfaceBg(context),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Customize Application',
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
            tooltip: 'Features & Permissions',
            icon: const Icon(Icons.security_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (ctx) => UnifiedFeaturesPermissionsScreen(project: widget.project),
                ),
              ).then((_) => _loadConfiguration());
            },
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: ElevatedButton.icon(
              onPressed: _isSaving ? null : _saveConfiguration,
              icon: _isSaving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_outlined, size: 16),
              label: Text(_isSaving ? 'Saving...' : 'Save'),
            ),
          ),
          const SizedBox(width: 12),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppTheme.primaryAccent(context),
          unselectedLabelColor: AppTheme.textMuted(context),
          indicatorColor: AppTheme.primaryAccent(context),
          tabs: const [
            Tab(icon: Icon(Icons.badge_outlined, size: 20), text: 'Identity'),
            Tab(icon: Icon(Icons.tune_outlined, size: 20), text: 'Display'),
            Tab(icon: Icon(Icons.screen_rotation_outlined, size: 20), text: 'Orientation'),
            Tab(icon: Icon(Icons.alt_route_outlined, size: 20), text: 'Behavior'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildIdentityTab(context),
                _buildDisplayTab(context),
                _buildOrientationTab(context),
                _buildExitFlowTab(context),
              ],
            ),
    );
  }

  Widget _buildIdentityTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        // App Launcher Icon Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Application Launcher Icon',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 6),
                Text(
                  'Upload any PNG, JPG, or WEBP image. The generator automatically removes transparent padding, strips unwanted white borders, and outputs all edge-to-edge Android adaptive mipmaps.',
                  style: TextStyle(fontSize: 13, color: AppTheme.textMuted(context)),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppTheme.isDark(context)
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.borderCol(context), width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.1),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(15),
                        child: _appIconPath.isNotEmpty && File(_appIconPath).existsSync()
                            ? Image.file(File(_appIconPath), fit: BoxFit.cover)
                            : Image.asset('assets/icons/icon_option_1.png', fit: BoxFit.cover),
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          ElevatedButton.icon(
                            onPressed: _pickCustomIcon,
                            icon: const Icon(Icons.file_upload_outlined, size: 16),
                            label: const Text('Upload Icon'),
                          ),
                          if (_appIconPath.isNotEmpty)
                            OutlinedButton.icon(
                              onPressed: _restoreDefaultIcon,
                              icon: const Icon(Icons.restore, size: 16),
                              label: const Text('Default'),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // App Identity Fields
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Package & Identity',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Application Name',
                    hintText: 'e.g. Truth or Dare',
                    prefixIcon: Icon(Icons.title, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _packageIdController,
                  decoration: const InputDecoration(
                    labelText: 'Android Package ID',
                    hintText: 'e.g. com.mycompany.app',
                    prefixIcon: Icon(Icons.fingerprint, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _versionNameController,
                        decoration: const InputDecoration(
                          labelText: 'Version Name',
                          hintText: '1.0.0',
                          prefixIcon: Icon(Icons.label_outline, size: 20),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      flex: 1,
                      child: TextField(
                        controller: _versionCodeController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Build Code',
                          hintText: '1',
                          prefixIcon: Icon(Icons.numbers, size: 20),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDisplayTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Display Mode',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 12),
                RadioListTile<String>(
                  title: const Text('Default (Standard Android)'),
                  subtitle: const Text('Status bar and navigation bar remain visible.'),
                  value: 'default',
                  groupValue: _displayMode,
                  onChanged: (val) {
                    setState(() {
                      _displayMode = val!;
                      _showStatusBar = true;
                      _showNavigationBar = true;
                    });
                  },
                ),
                RadioListTile<String>(
                  title: const Text('Fullscreen (Immersive Game / Media)'),
                  subtitle: const Text('Hides status bar and navigation bar. Restored by swipe.'),
                  value: 'fullscreen',
                  groupValue: _displayMode,
                  onChanged: (val) {
                    setState(() {
                      _displayMode = val!;
                      _showStatusBar = false;
                      _showNavigationBar = false;
                    });
                  },
                ),
                RadioListTile<String>(
                  title: const Text('Custom System Bars'),
                  subtitle: const Text('Individually customize status and navigation bar colors.'),
                  value: 'custom',
                  groupValue: _displayMode,
                  onChanged: (val) {
                    setState(() {
                      _displayMode = val!;
                    });
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        if (_displayMode != 'fullscreen') ...[
          // Status Bar Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Status Bar',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Switch(
                        value: _showStatusBar,
                        onChanged: (val) => setState(() => _showStatusBar = val),
                      ),
                    ],
                  ),
                  if (_showStatusBar) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _statusBarColorController,
                      decoration: const InputDecoration(
                        labelText: 'Status Bar Hex Color',
                        hintText: '#212121 or transparent',
                        prefixIcon: Icon(Icons.palette_outlined, size: 20),
                      ),
                      onChanged: (val) => setState(() => _statusBarColor = val),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Text('Icon Brightness: '),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('Auto'),
                          selected: _statusBarIconColor == 'auto',
                          onSelected: (_) => setState(() => _statusBarIconColor = 'auto'),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: const Text('Light'),
                          selected: _statusBarIconColor == 'light',
                          onSelected: (_) => setState(() => _statusBarIconColor = 'light'),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: const Text('Dark'),
                          selected: _statusBarIconColor == 'dark',
                          onSelected: (_) => setState(() => _statusBarIconColor = 'dark'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Navigation Bar Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Navigation Bar',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Switch(
                        value: _showNavigationBar,
                        onChanged: (val) => setState(() => _showNavigationBar = val),
                      ),
                    ],
                  ),
                  if (_showNavigationBar) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _navigationBarColorController,
                      decoration: const InputDecoration(
                        labelText: 'Navigation Bar Hex Color',
                        hintText: '#212121',
                        prefixIcon: Icon(Icons.palette_outlined, size: 20),
                      ),
                      onChanged: (val) => setState(() => _navigationBarColor = val),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildOrientationTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.screen_rotation_outlined, color: AppTheme.primaryAccent(context), size: 24),
                    const SizedBox(width: 12),
                    const Text(
                      'Screen Orientation Lock',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Choose whether to lock the application orientation or allow automatic rotation. In Auto-Rotate mode, our runtime configChanges engine guarantees the web view NEVER reloads or loses state on rotation.',
                  style: TextStyle(fontSize: 13, color: AppTheme.textMuted(context)),
                ),
                const SizedBox(height: 16),
                RadioListTile<String>(
                  title: const Text('Portrait (Lock Vertical)'),
                  subtitle: const Text('Forces standard vertical phone orientation.'),
                  value: 'portrait',
                  groupValue: _orientation,
                  onChanged: (val) => setState(() => _orientation = val!),
                ),
                RadioListTile<String>(
                  title: const Text('Landscape (Lock Horizontal)'),
                  subtitle: const Text('Forces landscape orientation (perfect for games, dashboards, video).'),
                  value: 'landscape',
                  groupValue: _orientation,
                  onChanged: (val) => setState(() => _orientation = val!),
                ),
                RadioListTile<String>(
                  title: const Text('Auto-Rotate (Sensor)'),
                  subtitle: const Text('Rotates with the device. HTML state preserved without page reload.'),
                  value: 'unspecified',
                  groupValue: _orientation,
                  onChanged: (val) => setState(() => _orientation = val!),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildExitFlowTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        // Website-only options — hidden for File/ZIP projects.
        if (_isWebsiteProject) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.web_rounded, color: AppTheme.primaryAccent(context), size: 24),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Website Experience & Offline Cache',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Configure native pull-to-refresh, top loading progress indicator, and smart offline caching for Website-to-APK builds.',
                    style: TextStyle(fontSize: 13, color: AppTheme.textMuted(context)),
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    title: const Text('Pull-to-Refresh Gesture'),
                    subtitle: const Text('Swipe down from the top of the page to reload.'),
                    value: _pullToRefresh,
                    onChanged: (val) => setState(() => _pullToRefresh = val),
                  ),
                  const Divider(),
                  SwitchListTile(
                    title: const Text('Top Loading Progress Bar'),
                    subtitle: const Text('Shows a sleek Chrome-style progress bar while pages load.'),
                    value: _showLoadingBar,
                    onChanged: (val) => setState(() => _showLoadingBar = val),
                  ),
                  const Divider(),
                  SwitchListTile(
                    title: const Text('Smart Offline Cache'),
                    subtitle: const Text(
                      'Serves previously visited pages from local cache when offline, with automatic reconnect & retry fallback.',
                    ),
                    value: _offlineCache,
                    onChanged: (val) => setState(() => _offlineCache = val),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        // Video Player Gestures (optional toggle for all projects)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.swipe_vertical_rounded, color: AppTheme.primaryAccent(context), size: 24),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Video Player Gestures',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Automatically adds smooth right-side volume and left-side screen brightness slide gestures to HTML5 video players.',
                  style: TextStyle(fontSize: 13, color: AppTheme.textMuted(context)),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  title: const Text('Volume & Brightness Slide HUD'),
                  subtitle: const Text('Turn OFF if your web app already provides its own swipe controls.'),
                  value: _enableVideoGestures,
                  onChanged: (val) => setState(() => _enableVideoGestures = val),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        // Security & privacy — visible for every project type; all three
        // default OFF, enable on demand.
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.security_rounded, color: AppTheme.primaryAccent(context), size: 24),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Security & Privacy',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _isWebsiteProject
                      ? 'All toggles stay OFF by default — enable only what your app really needs.'
                      : 'ZIP builds block third-party cookies and mixed content permanently (secure by default). Cloud Backup and WebView Debugging default OFF.',
                  style: TextStyle(fontSize: 13, color: AppTheme.textMuted(context)),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  title: const Text('Cloud Backup'),
                  subtitle: const Text('App data (preferences, web storage) joins Android device backups.'),
                  value: _allowBackup,
                  onChanged: (val) => setState(() => _allowBackup = val),
                ),
                const Divider(),
                SwitchListTile(
                  title: const Text('WebView Debugging'),
                  subtitle: const Text('Allows Chrome DevTools inspection (WebContentsDebuggingEnabled). Keep OFF for release apps.'),
                  value: _webContentsDebuggingEnabled,
                  onChanged: (val) => setState(() => _webContentsDebuggingEnabled = val),
                ),
                // Third-party cookies & mixed content are runtime WebView
                // settings of the website runtime — ZIP builds have no such
                // switch (the bare runtime blocks both permanently).
                if (_isWebsiteProject) ...[
                  const Divider(),
                  SwitchListTile(
                    title: const Text('Third-Party Cookies'),
                    subtitle: const Text('Allows embedded frames (e.g. YouTube) to use their own cookies.'),
                    value: _thirdPartyCookies,
                    onChanged: (val) => setState(() => _thirdPartyCookies = val),
                  ),
                  const Divider(),
                  SwitchListTile(
                    title: const Text('HTTP Video Links (Mixed Content)'),
                    subtitle: const Text('Lets http:// video/audio links play on the secure origin. Keep OFF unless you paste HTTP links.'),
                    value: _allowMixedContent,
                    onChanged: (val) => setState(() => _allowMixedContent = val),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        // Permission Prompting Option Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _requestPermissionsAtStartup ? Icons.bolt_rounded : Icons.touch_app_outlined,
                      color: AppTheme.primaryAccent(context),
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Startup Permission Behavior',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Choose whether to request all runtime permissions upfront when the app launches, or ask on-demand when features are clicked.',
                  style: TextStyle(fontSize: 13, color: AppTheme.textMuted(context)),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  title: const Text('Request Permissions at Startup'),
                  subtitle: Text(
                    _requestPermissionsAtStartup
                        ? 'ON: Prompts user with a permission dialog immediately on launch.'
                        : 'OFF (Recommended): Prompts on-demand only when a feature (mic, camera, etc.) is clicked.',
                  ),
                  value: _requestPermissionsAtStartup,
                  onChanged: (val) => setState(() => _requestPermissionsAtStartup = val),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.touch_app_outlined, color: AppTheme.primaryAccent(context), size: 24),
                    const SizedBox(width: 12),
                    const Text(
                      'Back Button & Exit Handshake',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Configure how the Android hardware back button and gesture navigation interact with your HTML/JS code.',
                  style: TextStyle(fontSize: 13, color: AppTheme.textMuted(context)),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  title: const Text('Preserve HTML Exit Dialogs'),
                  subtitle: const Text(
                    'Uses the web app\'s own modal dialog (e.g. "Do you want to quit?") for the back button. Its Exit button closes the app. Enabled by default.',
                  ),
                  value: _preserveHtmlExitDialog,
                  onChanged: (val) => setState(() {
                    _preserveHtmlExitDialog = val;
                    if (val) _useNativeExitDialog = false;
                  }),
                ),
                const Divider(),
                SwitchListTile(
                  title: const Text('Enable Web History Navigation'),
                  subtitle: const Text(
                    'Pressing Back navigates previous web pages via window.history.back() before exiting.',
                  ),
                  value: _enableHistoryNavigation,
                  onChanged: (val) => setState(() => _enableHistoryNavigation = val),
                ),
                const Divider(),
                SwitchListTile(
                  title: const Text('Native Material 3 Exit Dialog'),
                  subtitle: const Text(
                    'Material confirmation dialog used only when the page has no HTML exit dialog. Optional, off by default; enabling it turns Preserve off. Both can be disabled.',
                  ),
                  value: _useNativeExitDialog,
                  onChanged: (val) => setState(() {
                    _useNativeExitDialog = val;
                    if (val) _preserveHtmlExitDialog = false;
                  }),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
