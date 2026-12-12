/// Metadata definition for a registered Android permission.
class AndroidPermissionMeta {
  final String permission;
  final String label;
  final String category; // 'Camera', 'Location', 'Audio', 'Storage', 'Notifications', 'Connectivity', 'Security'
  final bool isDangerous; // Requires runtime prompt
  final int minSdk;
  final int? maxSdk;
  final String description;
  final bool isDeprecated;

  const AndroidPermissionMeta({
    required this.permission,
    required this.label,
    required this.category,
    required this.isDangerous,
    this.minSdk = 1,
    this.maxSdk,
    required this.description,
    this.isDeprecated = false,
  });
}

/// Deterministic registry of standard Android permissions and compatibility rules.
class AndroidPermissionRegistry {
  static const Map<String, AndroidPermissionMeta> registry = {
    'android.permission.CAMERA': AndroidPermissionMeta(
      permission: 'android.permission.CAMERA',
      label: 'Camera',
      category: 'Hardware',
      isDangerous: true,
      minSdk: 1,
      description: 'Required to be able to access the camera device for photo/video capture.',
    ),
    'android.permission.RECORD_AUDIO': AndroidPermissionMeta(
      permission: 'android.permission.RECORD_AUDIO',
      label: 'Microphone',
      category: 'Audio',
      isDangerous: true,
      minSdk: 1,
      description: 'Allows an application to record audio from microphone hardware.',
    ),
    'android.permission.MODIFY_AUDIO_SETTINGS': AndroidPermissionMeta(
      permission: 'android.permission.MODIFY_AUDIO_SETTINGS',
      label: 'Audio Volume & Routing',
      category: 'Audio',
      isDangerous: false,
      minSdk: 1,
      description: 'Allows modifying device media volume and audio routing settings.',
    ),
    'android.permission.ACCESS_FINE_LOCATION': AndroidPermissionMeta(
      permission: 'android.permission.ACCESS_FINE_LOCATION',
      label: 'Precise Location (GPS)',
      category: 'Location',
      isDangerous: true,
      minSdk: 1,
      description: 'Allows an app to access precise location from GPS and cell towers.',
    ),
    'android.permission.ACCESS_COARSE_LOCATION': AndroidPermissionMeta(
      permission: 'android.permission.ACCESS_COARSE_LOCATION',
      label: 'Approximate Location',
      category: 'Location',
      isDangerous: true,
      minSdk: 1,
      description: 'Allows an app to access approximate location derived from network signals.',
    ),
    'android.permission.POST_NOTIFICATIONS': AndroidPermissionMeta(
      permission: 'android.permission.POST_NOTIFICATIONS',
      label: 'Push & Status Notifications',
      category: 'Notifications',
      isDangerous: true,
      minSdk: 33,
      description: 'Required to display notifications on Android 13+ (API 33+).',
    ),
    'android.permission.SCHEDULE_EXACT_ALARM': AndroidPermissionMeta(
      permission: 'android.permission.SCHEDULE_EXACT_ALARM',
      label: 'Schedule Exact Alarms',
      category: 'Notifications',
      isDangerous: false,
      minSdk: 31,
      description: 'Allows scheduling alarms and timely local notifications.',
    ),
    'android.permission.READ_EXTERNAL_STORAGE': AndroidPermissionMeta(
      permission: 'android.permission.READ_EXTERNAL_STORAGE',
      label: 'Read Storage (Legacy)',
      category: 'Storage',
      isDangerous: true,
      minSdk: 16,
      maxSdk: 32,
      description: 'Allows an application to read from external storage (Android 12 and lower).',
    ),
    'android.permission.WRITE_EXTERNAL_STORAGE': AndroidPermissionMeta(
      permission: 'android.permission.WRITE_EXTERNAL_STORAGE',
      label: 'Write Storage (Legacy)',
      category: 'Storage',
      isDangerous: true,
      minSdk: 4,
      maxSdk: 29,
      description: 'Allows an application to write to external storage (Android 9 and lower).',
    ),
    'android.permission.READ_MEDIA_IMAGES': AndroidPermissionMeta(
      permission: 'android.permission.READ_MEDIA_IMAGES',
      label: 'Read Images from Gallery',
      category: 'Storage',
      isDangerous: true,
      minSdk: 33,
      description: 'Allows granular access to photo and image collections on Android 13+.',
    ),
    'android.permission.READ_MEDIA_VIDEO': AndroidPermissionMeta(
      permission: 'android.permission.READ_MEDIA_VIDEO',
      label: 'Read Videos from Gallery',
      category: 'Storage',
      isDangerous: true,
      minSdk: 33,
      description: 'Allows granular access to video files on Android 13+.',
    ),
    'android.permission.READ_MEDIA_AUDIO': AndroidPermissionMeta(
      permission: 'android.permission.READ_MEDIA_AUDIO',
      label: 'Read Audio from Device',
      category: 'Storage',
      isDangerous: true,
      minSdk: 33,
      description: 'Allows granular access to audio files on Android 13+.',
    ),
    'android.permission.ACCESS_NETWORK_STATE': AndroidPermissionMeta(
      permission: 'android.permission.ACCESS_NETWORK_STATE',
      label: 'Network Connectivity State',
      category: 'Connectivity',
      isDangerous: false,
      minSdk: 1,
      description: 'Allows applications to access information about networks (WiFi/Cellular).',
    ),
    'android.permission.INTERNET': AndroidPermissionMeta(
      permission: 'android.permission.INTERNET',
      label: 'Full Internet Access',
      category: 'Connectivity',
      isDangerous: false,
      minSdk: 1,
      description: 'Allows applications to open network sockets for web data and APIs.',
    ),
    'android.permission.VIBRATE': AndroidPermissionMeta(
      permission: 'android.permission.VIBRATE',
      label: 'Haptics / Vibration',
      category: 'Hardware',
      isDangerous: false,
      minSdk: 1,
      description: 'Allows access to the vibrator hardware for tactile haptics.',
    ),
    'android.permission.USE_BIOMETRIC': AndroidPermissionMeta(
      permission: 'android.permission.USE_BIOMETRIC',
      label: 'Biometric Authentication',
      category: 'Security',
      isDangerous: false,
      minSdk: 28,
      description: 'Allows an app to use device biometric hardware (fingerprint, face).',
    ),
    'android.permission.USE_FINGERPRINT': AndroidPermissionMeta(
      permission: 'android.permission.USE_FINGERPRINT',
      label: 'Fingerprint Sensor',
      category: 'Security',
      isDangerous: false,
      minSdk: 23,
      description: 'Allows an app to use fingerprint hardware on Android 6.0 through 8.1.',
    ),
    'android.permission.WAKE_LOCK': AndroidPermissionMeta(
      permission: 'android.permission.WAKE_LOCK',
      label: 'Wake Lock',
      category: 'System',
      isDangerous: false,
      minSdk: 1,
      description: 'Allows using PowerManager WakeLocks to keep processor awake for push notifications.',
    ),
    'android.permission.FOREGROUND_SERVICE': AndroidPermissionMeta(
      permission: 'android.permission.FOREGROUND_SERVICE',
      label: 'Background Connection Service',
      category: 'Notifications',
      isDangerous: false,
      minSdk: 28,
      description: 'Keeps live rooms and real-time notifications active while the app is minimized.',
    ),
    'android.permission.FOREGROUND_SERVICE_REMOTE_MESSAGING': AndroidPermissionMeta(
      permission: 'android.permission.FOREGROUND_SERVICE_REMOTE_MESSAGING',
      label: 'Background Messaging Keep-Alive',
      category: 'Notifications',
      isDangerous: false,
      minSdk: 34,
      description: 'Required on Android 14+ to keep real-time messaging notifications working while minimized.',
    ),
    'android.permission.BLUETOOTH_SCAN': AndroidPermissionMeta(
      permission: 'android.permission.BLUETOOTH_SCAN',
      label: 'Bluetooth Scanning',
      category: 'Connectivity',
      isDangerous: true,
      minSdk: 31,
      description: 'Required to be able to discover and pair nearby Bluetooth LE devices on Android 12+.',
    ),
    'android.permission.BLUETOOTH_CONNECT': AndroidPermissionMeta(
      permission: 'android.permission.BLUETOOTH_CONNECT',
      label: 'Bluetooth Connection',
      category: 'Connectivity',
      isDangerous: true,
      minSdk: 31,
      description: 'Required to be able to connect to paired Bluetooth devices on Android 12+.',
    ),
  };

  /// Returns metadata for a given permission name, or null if unknown.
  static AndroidPermissionMeta? getPermissionInfo(String permission) {
    return registry[permission.trim()];
  }

  /// Validates whether a permission string is well-formed.
  static bool isValidPermissionName(String permission) {
    final trimmed = permission.trim();
    return trimmed.startsWith('android.permission.') &&
        RegExp(r'^android\.permission\.[A-Z0-9_]+$').hasMatch(trimmed);
  }

  /// Generates AndroidManifest XML `<uses-permission>` tags with maxSdkVersion attributes if applicable.
  static String generateManifestTag(String permission) {
    final info = getPermissionInfo(permission);
    if (info != null && info.maxSdk != null) {
      return '<uses-permission android:name="$permission" android:maxSdkVersion="${info.maxSdk}" />';
    }
    return '<uses-permission android:name="$permission" />';
  }
}

