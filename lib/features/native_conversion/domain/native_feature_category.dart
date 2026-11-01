/// Categories of browser functionality converted into native Android features.
enum NativeFeatureCategory {
  dialogs,
  email,
  appLifecycle,
  externalLinks,
  filesAndDownloads,
  clipboard,
  share,
  cameraAndMedia,
  deviceAndNetwork,
  other;

  String get displayName {
    switch (this) {
      case NativeFeatureCategory.dialogs:
        return 'Dialogs & Prompts';
      case NativeFeatureCategory.email:
        return 'Email Integration';
      case NativeFeatureCategory.appLifecycle:
        return 'App Lifecycle & Back Navigation';
      case NativeFeatureCategory.externalLinks:
        return 'External Links & Intents';
      case NativeFeatureCategory.filesAndDownloads:
        return 'Files & Downloads';
      case NativeFeatureCategory.clipboard:
        return 'Clipboard';
      case NativeFeatureCategory.share:
        return 'Share Sheet';
      case NativeFeatureCategory.cameraAndMedia:
        return 'Camera & Media';
      case NativeFeatureCategory.deviceAndNetwork:
        return 'Device & Network APIs';
      case NativeFeatureCategory.other:
        return 'Other Browser APIs';
    }
  }

  String get iconName {
    switch (this) {
      case NativeFeatureCategory.dialogs:
        return 'chat';
      case NativeFeatureCategory.email:
        return 'email';
      case NativeFeatureCategory.appLifecycle:
        return 'power_settings_new';
      case NativeFeatureCategory.externalLinks:
        return 'open_in_new';
      case NativeFeatureCategory.filesAndDownloads:
        return 'folder';
      case NativeFeatureCategory.clipboard:
        return 'content_copy';
      case NativeFeatureCategory.share:
        return 'share';
      case NativeFeatureCategory.cameraAndMedia:
        return 'camera_alt';
      case NativeFeatureCategory.deviceAndNetwork:
        return 'devices';
      case NativeFeatureCategory.other:
        return 'extension';
    }
  }
}

