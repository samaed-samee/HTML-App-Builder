import 'dart:convert';

/// Application configuration and customization settings.
class ProjectConfiguration {
  final String id;
  final String projectId;
  final String appName;
  final String packageId;
  final String versionName;
  final int versionCode;
  final String orientation; // unspecified, portrait, landscape
  final String themeMode; // system, dark, light
  final String? appIconPath;
  final Map<String, dynamic> webviewSettings;

  // Display & System Bars Customization
  final String displayMode; // 'default', 'fullscreen', 'custom'
  final bool showStatusBar;
  final String statusBarColor; // hex color e.g. '#808080'
  final String statusBarIconColor; // 'auto', 'light', 'dark'
  final bool showNavigationBar;
  final String navigationBarColor; // hex color e.g. '#808080'
  final String navigationBarIconColor; // 'auto', 'light', 'dark'

  // Back Button & Exit Behavior
  final bool useNativeExitDialog; // default false; fallback used only when preserve is off
  final bool preserveHtmlExitDialog; // default true
  final bool enableHistoryNavigation; // default true

  // Permission Behavior
  final bool requestPermissionsAtStartup; // default false
  final bool requestPermissionsOnFeature; // default true
  final bool showPermissionRationale; // default true
  final bool allowManualPermissionRetry; // default true

  // Approved Android Permissions
  final List<String> approvedPermissions;

  // Website URL (if imported from web link)
  final String? webUrl;

  // Website runtime features (used only by Website URL projects)
  final bool pullToRefresh; // default true
  final bool showLoadingBar; // default true
  final bool offlineCache; // default true

  // Universal video player slide gestures (left = brightness, right = volume)
  final bool enableVideoGestures; // default true

  // Security & privacy toggles — every one defaults OFF. The user enables
  // only what the app really needs.
  final bool allowBackup; // default false (Android manifest, build time)
  final bool thirdPartyCookies; // default false (runtime WebView)
  final bool allowMixedContent; // default false (runtime WebView)
  final bool webContentsDebuggingEnabled; // default false (runtime WebView)

  const ProjectConfiguration({
    required this.id,
    required this.projectId,
    required this.appName,
    required this.packageId,
    required this.versionName,
    required this.versionCode,
    this.orientation = 'unspecified',
    this.themeMode = 'system',
    this.appIconPath,
    this.webviewSettings = const {
      'allowMixedContent': false,
      'javaScriptEnabled': true,
      'domStorageEnabled': true,
      'backgroundColor': '#FFFFFF',
    },
    this.displayMode = 'default',
    this.showStatusBar = true,
    this.statusBarColor = '#212121',
    this.statusBarIconColor = 'auto',
    this.showNavigationBar = true,
    this.navigationBarColor = '#212121',
    this.navigationBarIconColor = 'auto',
    this.useNativeExitDialog = false,
    this.preserveHtmlExitDialog = true,
    this.enableHistoryNavigation = true,
    this.requestPermissionsAtStartup = false,
    this.requestPermissionsOnFeature = true,
    this.showPermissionRationale = true,
    this.allowManualPermissionRetry = true,
    this.approvedPermissions = const [
      'android.permission.INTERNET',
      'android.permission.ACCESS_NETWORK_STATE',
    ],
    this.webUrl,
    this.pullToRefresh = true,
    this.showLoadingBar = true,
    this.offlineCache = true,
    this.enableVideoGestures = true,
    this.allowBackup = false,
    this.thirdPartyCookies = false,
    this.allowMixedContent = false,
    this.webContentsDebuggingEnabled = false,
  });

  /// Material exit dialog is only usable when the HTML exit dialog is not
  /// preserved. Both may be off; both may never be on at the same time.
  bool get effectiveUseNativeExitDialog =>
      useNativeExitDialog && !preserveHtmlExitDialog;

  ProjectConfiguration copyWith({
    String? id,
    String? projectId,
    String? appName,
    String? packageId,
    String? versionName,
    int? versionCode,
    String? orientation,
    String? themeMode,
    String? appIconPath,
    Map<String, dynamic>? webviewSettings,
    String? displayMode,
    bool? showStatusBar,
    String? statusBarColor,
    String? statusBarIconColor,
    bool? showNavigationBar,
    String? navigationBarColor,
    String? navigationBarIconColor,
    bool? useNativeExitDialog,
    bool? preserveHtmlExitDialog,
    bool? enableHistoryNavigation,
    bool? requestPermissionsAtStartup,
    bool? requestPermissionsOnFeature,
    bool? showPermissionRationale,
    bool? allowManualPermissionRetry,
    List<String>? approvedPermissions,
    String? webUrl,
    bool? pullToRefresh,
    bool? showLoadingBar,
    bool? offlineCache,
    bool? enableVideoGestures,
    bool? allowBackup,
    bool? thirdPartyCookies,
    bool? allowMixedContent,
    bool? webContentsDebuggingEnabled,
  }) {
    return ProjectConfiguration(
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      appName: appName ?? this.appName,
      packageId: packageId ?? this.packageId,
      versionName: versionName ?? this.versionName,
      versionCode: versionCode ?? this.versionCode,
      orientation: orientation ?? this.orientation,
      themeMode: themeMode ?? this.themeMode,
      appIconPath: appIconPath ?? this.appIconPath,
      webviewSettings: webviewSettings ?? this.webviewSettings,
      displayMode: displayMode ?? this.displayMode,
      showStatusBar: showStatusBar ?? this.showStatusBar,
      statusBarColor: statusBarColor ?? this.statusBarColor,
      statusBarIconColor: statusBarIconColor ?? this.statusBarIconColor,
      showNavigationBar: showNavigationBar ?? this.showNavigationBar,
      navigationBarColor: navigationBarColor ?? this.navigationBarColor,
      navigationBarIconColor: navigationBarIconColor ?? this.navigationBarIconColor,
      useNativeExitDialog: useNativeExitDialog ?? this.useNativeExitDialog,
      preserveHtmlExitDialog: preserveHtmlExitDialog ?? this.preserveHtmlExitDialog,
      enableHistoryNavigation: enableHistoryNavigation ?? this.enableHistoryNavigation,
      requestPermissionsAtStartup: requestPermissionsAtStartup ?? this.requestPermissionsAtStartup,
      requestPermissionsOnFeature: requestPermissionsOnFeature ?? this.requestPermissionsOnFeature,
      showPermissionRationale: showPermissionRationale ?? this.showPermissionRationale,
      allowManualPermissionRetry: allowManualPermissionRetry ?? this.allowManualPermissionRetry,
      approvedPermissions: approvedPermissions ?? this.approvedPermissions,
      webUrl: webUrl ?? this.webUrl,
      pullToRefresh: pullToRefresh ?? this.pullToRefresh,
      showLoadingBar: showLoadingBar ?? this.showLoadingBar,
      offlineCache: offlineCache ?? this.offlineCache,
      enableVideoGestures: enableVideoGestures ?? this.enableVideoGestures,
      allowBackup: allowBackup ?? this.allowBackup,
      thirdPartyCookies: thirdPartyCookies ?? this.thirdPartyCookies,
      allowMixedContent: allowMixedContent ?? this.allowMixedContent,
      webContentsDebuggingEnabled:
          webContentsDebuggingEnabled ?? this.webContentsDebuggingEnabled,
    );
  }

  Map<String, dynamic> toMap() {
    final mergedWebview = Map<String, dynamic>.from(webviewSettings);
    mergedWebview['displayMode'] = displayMode;
    mergedWebview['showStatusBar'] = showStatusBar;
    mergedWebview['statusBarColor'] = statusBarColor;
    mergedWebview['statusBarIconColor'] = statusBarIconColor;
    mergedWebview['showNavigationBar'] = showNavigationBar;
    mergedWebview['navigationBarColor'] = navigationBarColor;
    mergedWebview['navigationBarIconColor'] = navigationBarIconColor;
    mergedWebview['useNativeExitDialog'] = effectiveUseNativeExitDialog;
    mergedWebview['preserveHtmlExitDialog'] = preserveHtmlExitDialog;
    mergedWebview['enableHistoryNavigation'] = enableHistoryNavigation;
    mergedWebview['requestPermissionsAtStartup'] = requestPermissionsAtStartup;
    mergedWebview['requestPermissionsOnFeature'] = requestPermissionsOnFeature;
    mergedWebview['showPermissionRationale'] = showPermissionRationale;
    mergedWebview['allowManualPermissionRetry'] = allowManualPermissionRetry;
    mergedWebview['approvedPermissions'] = approvedPermissions;
    if (webUrl != null && webUrl!.isNotEmpty) {
      mergedWebview['webUrl'] = webUrl;
    }
    mergedWebview['pullToRefresh'] = pullToRefresh;
    mergedWebview['showLoadingBar'] = showLoadingBar;
    mergedWebview['offlineCache'] = offlineCache;
    mergedWebview['enableVideoGestures'] = enableVideoGestures;
    mergedWebview['allowBackup'] = allowBackup;
    mergedWebview['thirdPartyCookies'] = thirdPartyCookies;
    mergedWebview['allowMixedContent'] = allowMixedContent;
    mergedWebview['webContentsDebuggingEnabled'] = webContentsDebuggingEnabled;

    return {
      'id': id,
      'project_id': projectId,
      'app_name': appName,
      'package_id': packageId,
      'version_name': versionName,
      'version_code': versionCode,
      'orientation': orientation,
      'theme_mode': themeMode,
      'app_icon_path': appIconPath,
      'webview_settings_json': jsonEncode(mergedWebview),
    };
  }

  Map<String, dynamic> toDisplayConfigJson() {
    return {
      'orientation': orientation,
      'displayMode': displayMode,
      'webUrl': webUrl,
      'showStatusBar': showStatusBar,
      'statusBarColor': statusBarColor,
      'statusBarIconColor': statusBarIconColor,
      'showNavigationBar': showNavigationBar,
      'navigationBarColor': navigationBarColor,
      'navigationBarIconColor': navigationBarIconColor,
      'useNativeExitDialog': effectiveUseNativeExitDialog,
      'preserveHtmlExitDialog': preserveHtmlExitDialog,
      'enableHistoryNavigation': enableHistoryNavigation,
      'requestPermissionsAtStartup': requestPermissionsAtStartup,
      'requestPermissionsOnFeature': requestPermissionsOnFeature,
      'showPermissionRationale': showPermissionRationale,
      'allowManualPermissionRetry': allowManualPermissionRetry,
      'pullToRefresh': pullToRefresh,
      'showLoadingBar': showLoadingBar,
      'offlineCache': offlineCache,
      'enableVideoGestures': enableVideoGestures,
      'allowBackup': allowBackup,
      'thirdPartyCookies': thirdPartyCookies,
      'allowMixedContent': allowMixedContent,
      'webContentsDebuggingEnabled': webContentsDebuggingEnabled,
      'approvedPermissions': approvedPermissions,
    };
  }

  factory ProjectConfiguration.fromMap(Map<String, dynamic> map) {
    Map<String, dynamic> settings = {};
    if (map['webview_settings_json'] != null) {
      try {
        settings = jsonDecode(map['webview_settings_json'] as String) as Map<String, dynamic>;
      } catch (_) {}
    }

    final displayMode = settings['displayMode'] as String? ?? 'default';
    final showStatusBar = settings['showStatusBar'] as bool? ?? true;
    final statusBarColor = settings['statusBarColor'] as String? ?? '#212121';
    final statusBarIconColor = settings['statusBarIconColor'] as String? ?? 'auto';
    final showNavigationBar = settings['showNavigationBar'] as bool? ?? true;
    final navigationBarColor = settings['navigationBarColor'] as String? ?? '#212121';
    final navigationBarIconColor = settings['navigationBarIconColor'] as String? ?? 'auto';

    final preserveHtmlExitDialog = settings['preserveHtmlExitDialog'] as bool? ?? true;
    final rawUseNativeExitDialog = settings['useNativeExitDialog'] as bool? ?? !preserveHtmlExitDialog;
    // Invariant: preserve and material may never both be on. Both off is valid.
    final useNativeExitDialog = preserveHtmlExitDialog ? false : rawUseNativeExitDialog;
    final enableHistoryNavigation = settings['enableHistoryNavigation'] as bool? ?? true;

    final requestPermissionsAtStartup = settings['requestPermissionsAtStartup'] as bool? ?? false;
    final requestPermissionsOnFeature = settings['requestPermissionsOnFeature'] as bool? ?? true;
    final showPermissionRationale = settings['showPermissionRationale'] as bool? ?? true;
    final allowManualPermissionRetry = settings['allowManualPermissionRetry'] as bool? ?? true;

    final webUrl = settings['webUrl'] as String?;
    final pullToRefresh = settings['pullToRefresh'] as bool? ?? true;
    final showLoadingBar = settings['showLoadingBar'] as bool? ?? true;
    final offlineCache = settings['offlineCache'] as bool? ?? true;
    final enableVideoGestures = settings['enableVideoGestures'] as bool? ?? true;
    // Security & privacy toggles: always default OFF. Old saved configs
    // without these keys stay safe too.
    final allowBackup = settings['allowBackup'] as bool? ?? false;
    final thirdPartyCookies = settings['thirdPartyCookies'] as bool? ?? false;
    final allowMixedContent = settings['allowMixedContent'] as bool? ?? false;
    final webContentsDebuggingEnabled =
        settings['webContentsDebuggingEnabled'] as bool? ?? false;

    List<String> approvedPerms = const [
      'android.permission.INTERNET',
      'android.permission.ACCESS_NETWORK_STATE',
    ];
    if (settings['approvedPermissions'] != null) {
      try {
        final list = settings['approvedPermissions'] as List<dynamic>;
        approvedPerms = list.map((e) => e.toString()).toList();
      } catch (_) {}
    }

    return ProjectConfiguration(
      id: map['id'] as String,
      projectId: map['project_id'] as String,
      appName: map['app_name'] as String,
      packageId: map['package_id'] as String,
      versionName: map['version_name'] as String,
      versionCode: map['version_code'] as int,
      orientation: map['orientation'] as String? ?? 'unspecified',
      themeMode: map['theme_mode'] as String? ?? 'system',
      appIconPath: map['app_icon_path'] as String?,
      webviewSettings: settings.isEmpty
          ? const {
              'allowMixedContent': false,
              'javaScriptEnabled': true,
              'domStorageEnabled': true,
              'backgroundColor': '#FFFFFF',
            }
          : settings,
      displayMode: displayMode,
      showStatusBar: showStatusBar,
      statusBarColor: statusBarColor,
      statusBarIconColor: statusBarIconColor,
      showNavigationBar: showNavigationBar,
      navigationBarColor: navigationBarColor,
      navigationBarIconColor: navigationBarIconColor,
      useNativeExitDialog: useNativeExitDialog,
      preserveHtmlExitDialog: preserveHtmlExitDialog,
      enableHistoryNavigation: enableHistoryNavigation,
      requestPermissionsAtStartup: requestPermissionsAtStartup,
      requestPermissionsOnFeature: requestPermissionsOnFeature,
      showPermissionRationale: showPermissionRationale,
      allowManualPermissionRetry: allowManualPermissionRetry,
      approvedPermissions: approvedPerms,
      webUrl: webUrl,
      pullToRefresh: pullToRefresh,
      showLoadingBar: showLoadingBar,
      offlineCache: offlineCache,
      enableVideoGestures: enableVideoGestures,
      allowBackup: allowBackup,
      thirdPartyCookies: thirdPartyCookies,
      allowMixedContent: allowMixedContent,
      webContentsDebuggingEnabled: webContentsDebuggingEnabled,
    );
  }
}
