import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import '../../../core/filesystem/file_storage_service.dart';
import '../../../models/project.dart';
import '../../../models/project_configuration.dart';
import '../../permission_manager/domain/android_permission_registry.dart';
import '../../plugin_manager/domain/plugin_model.dart';

/// Result of generating a Capacitor 8 native Android project.
class GenerationResult {
  final Directory projectDir;
  final Directory wwwDir;
  final Directory androidDir;
  final File manifestFile;
  final File capacitorConfigFile;
  final List<String> copiedFiles;
  final List<String> warnings;

  const GenerationResult({
    required this.projectDir,
    required this.wwwDir,
    required this.androidDir,
    required this.manifestFile,
    required this.capacitorConfigFile,
    required this.copiedFiles,
    this.warnings = const [],
  });
}

/// Generates production-ready Capacitor 8 native Android projects on-device.
class CapacitorProjectGenerator {
  final FileStorageService _fileStorageService;

  CapacitorProjectGenerator({FileStorageService? fileStorageService})
      : _fileStorageService = fileStorageService ?? FileStorageService();

  /// Assembles the complete Capacitor 8 project structure.
  Future<GenerationResult> generateProject({
    required Project project,
    required ProjectConfiguration configuration,
    required List<String> approvedPermissions,
    required List<CapacitorPluginModel> activePlugins,
  }) async {
    final capDir = await _fileStorageService.getProjectCapacitorDir(project.id);
    final warnings = <String>[];
    final copiedFiles = <String>[];

    // Clean previous output if exists
    if (await capDir.exists()) {
      await capDir.delete(recursive: true);
    }
    await capDir.create(recursive: true);

    // 1. Create www directory and copy web assets
    final wwwDir = Directory(p.join(capDir.path, 'www'));
    await wwwDir.create(recursive: true);

    final sourceDir = Directory(
      project.webRootPath.isNotEmpty
          ? p.join(project.sourcePath, project.webRootPath)
          : project.sourcePath,
    );

    if (await sourceDir.exists()) {
      await for (final entity in sourceDir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          final rel = p.relative(entity.path, from: sourceDir.path);
          final dest = File(p.join(wwwDir.path, rel));
          await dest.parent.create(recursive: true);
          await entity.copy(dest.path);
          copiedFiles.add(rel);
        }
      }
    }

    // Ensure fallback index.html exists in www if empty
    final destIndex = File(p.join(wwwDir.path, 'index.html'));
    if (!await destIndex.exists()) {
      await destIndex.writeAsString('''<!DOCTYPE html>
<html>
<head><title>${configuration.appName}</title></head>
<body><h1>${configuration.appName}</h1></body>
</html>''');
      copiedFiles.add('index.html');
    }

    // Write app_display_config.json into wwwDir
    final displayConfigFile = File(p.join(wwwDir.path, 'app_display_config.json'));
    await displayConfigFile.writeAsString(jsonEncode(configuration.toDisplayConfigJson()));
    copiedFiles.add('app_display_config.json');

    // Write app_permissions_config.json into wwwDir for runtime onboarding & explanation
    final permConfigFile = File(p.join(wwwDir.path, 'app_permissions_config.json'));
    final explanations = <String, String>{
      'android.permission.RECORD_AUDIO': 'Microphone: Needed for audio recording and voice input.',
      'android.permission.CAMERA': 'Camera: Needed for taking photos and live video stream.',
      'android.permission.ACCESS_FINE_LOCATION': 'Location: Needed for GPS and location-based features.',
      'android.permission.ACCESS_COARSE_LOCATION': 'Location: Needed for approximate location services.',
      'android.permission.POST_NOTIFICATIONS': 'Notifications: Needed to deliver important updates.',
      'android.permission.READ_MEDIA_IMAGES': 'Photos: Needed to select photos and images from your device.',
      'android.permission.READ_EXTERNAL_STORAGE': 'Storage: Needed to access files and media.',
      'android.permission.VIBRATE': 'Haptics: Needed for tactile feedback.',
    };
    final permConfig = {
      'approvedPermissions': approvedPermissions,
      'explanations': explanations,
      'requiresOnboarding': configuration.requestPermissionsAtStartup &&
          approvedPermissions.any((p) =>
              p.contains('RECORD_AUDIO') || p.contains('CAMERA') || p.contains('LOCATION') || p.contains('POST_NOTIFICATIONS')),
      'requestPermissionsAtStartup': configuration.requestPermissionsAtStartup,
      'requestPermissionsOnFeature': configuration.requestPermissionsOnFeature,
      'showPermissionRationale': configuration.showPermissionRationale,
      'allowManualPermissionRetry': configuration.allowManualPermissionRetry,
    };
    await permConfigFile.writeAsString(jsonEncode(permConfig));
    copiedFiles.add('app_permissions_config.json');

    // 2. Generate package.json with Capacitor 8 dependencies
    final packageJsonFile = File(p.join(capDir.path, 'package.json'));
    final dependencies = <String, String>{
      '@capacitor/core': '^8.0.0',
      '@capacitor/android': '^8.0.0',
    };
    for (final plugin in activePlugins.where((p) => p.isEnabled)) {
      dependencies[plugin.packageName] = plugin.version;
    }

    final packageJsonContent = const JsonEncoder.withIndent('  ').convert({
      'name': configuration.appName.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '').toLowerCase(),
      'version': configuration.versionName,
      'private': true,
      'dependencies': dependencies,
    });
    await packageJsonFile.writeAsString(packageJsonContent);

    // 3. Generate capacitor.config.ts & capacitor.config.json
    final capConfigTsFile = File(p.join(capDir.path, 'capacitor.config.ts'));
    final hasRemoteUrl = configuration.webUrl != null && configuration.webUrl!.isNotEmpty;
    final remoteUrlLine = hasRemoteUrl ? "\n    url: '${configuration.webUrl!}',\n    cleartext: true," : '';
    final capConfigTs = '''import type { CapacitorConfig } from '@capacitor/cli';

const config: CapacitorConfig = {
  appId: '${configuration.packageId}',
  appName: '${configuration.appName}',
  webDir: 'www',
  server: {
    androidScheme: 'https'$remoteUrlLine
  },
  android: {
    webContentsDebuggingEnabled: ${configuration.webContentsDebuggingEnabled}
  }
};

export default config;
''';
    await capConfigTsFile.writeAsString(capConfigTs);

    final capConfigJsonFile = File(p.join(capDir.path, 'capacitor.config.json'));
    final serverConfig = <String, dynamic>{'androidScheme': 'https'};
    if (hasRemoteUrl) {
      serverConfig['url'] = configuration.webUrl;
      serverConfig['cleartext'] = true;
    }
    await capConfigJsonFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'appId': configuration.packageId,
        'appName': configuration.appName,
        'webDir': 'www',
        'server': serverConfig,
        'android': {
          'webContentsDebuggingEnabled': configuration.webContentsDebuggingEnabled,
        },
      }),
    );

    // 4. Generate Android native project structure
    final androidDir = Directory(p.join(capDir.path, 'android'));
    final appSrcMain = Directory(p.join(androidDir.path, 'app', 'src', 'main'));
    final resValues = Directory(p.join(appSrcMain.path, 'res', 'values'));
    final packagePath = configuration.packageId.replaceAll('.', '/');
    final javaSrcDir = Directory(p.join(appSrcMain.path, 'java', packagePath));

    await resValues.create(recursive: true);
    await javaSrcDir.create(recursive: true);

    // android assets/public/app_display_config.json
    final androidAssetsPublic = Directory(p.join(appSrcMain.path, 'assets', 'public'));
    await androidAssetsPublic.create(recursive: true);
    final androidDisplayConfigFile = File(p.join(androidAssetsPublic.path, 'app_display_config.json'));
    await androidDisplayConfigFile.writeAsString(jsonEncode(configuration.toDisplayConfigJson()));

    // AndroidManifest.xml
    final manifestFile = File(p.join(appSrcMain.path, 'AndroidManifest.xml'));
    final manifestContent = _generateAndroidManifest(
      configuration: configuration,
      approvedPermissions: approvedPermissions,
      activePlugins: activePlugins,
    );
    await manifestFile.writeAsString(manifestContent);

    // strings.xml
    final stringsFile = File(p.join(resValues.path, 'strings.xml'));
    await stringsFile.writeAsString('''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">${configuration.appName}</string>
    <string name="title_activity_main">${configuration.appName}</string>
    <string name="package_name">${configuration.packageId}</string>
</resources>
''');

    // styles.xml
    final stylesFile = File(p.join(resValues.path, 'styles.xml'));
    await stylesFile.writeAsString('''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="AppTheme" parent="Theme.AppCompat.Light.DarkActionBar">
        <item name="colorPrimary">#0284C7</item>
        <item name="colorPrimaryDark">#0F172A</item>
        <item name="colorAccent">#38BDF8</item>
    </style>
    <style name="AppTheme.NoActionBar" parent="Theme.AppCompat.DayNight.NoActionBar">
        <item name="windowActionBar">false</item>
        <item name="windowNoTitle">true</item>
        <item name="android:background">#0F172A</item>
    </style>
</resources>
''');

    // MainActivity.java with native Display Mode and System Bar support
    final mainActivityFile = File(p.join(javaSrcDir.path, 'MainActivity.java'));
    await mainActivityFile.writeAsString('''package ${configuration.packageId};

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.media.AudioManager;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.view.View;
import android.view.Window;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.WebView;
import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.core.view.WindowInsetsControllerCompat;
import com.getcapacitor.BridgeActivity;
import org.json.JSONObject;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;

public class MainActivity extends BridgeActivity {
    private String displayMode = "${configuration.displayMode}";
    private boolean showStatusBar = ${configuration.showStatusBar};
    private String statusBarColor = "${configuration.statusBarColor}";
    private String statusBarIconColor = "${configuration.statusBarIconColor}";
    private boolean showNavigationBar = ${configuration.showNavigationBar};
    private String navigationBarColor = "${configuration.navigationBarColor}";
    private String navigationBarIconColor = "${configuration.navigationBarIconColor}";
    private boolean useNativeExitDialog = ${configuration.effectiveUseNativeExitDialog};
    private boolean preserveHtmlExitDialog = ${configuration.preserveHtmlExitDialog};
    private boolean enableHistoryNavigation = ${configuration.enableHistoryNavigation};
    private boolean webContentsDebuggingEnabled = ${configuration.webContentsDebuggingEnabled};
    private static final int REQ_NOTIF_PERM = 9105;
    private static final String NOTIF_CHANNEL_ID = "local_app_notifications";
    private final AtomicInteger notifIdCounter = new AtomicInteger(3000);
    private final List<String[]> pendingNotifications = new ArrayList<>();

    /** VISIBLE when the page is currently showing its own dialog/modal. */
    private static final String DIALOG_PROBE_JS =
        "(function(){"
      + "var sel='dialog[open],[role=dialog],[role=alertdialog],[aria-modal=true],[data-exit-dialog],[data-exit-modal],[id*=exit],[id*=quit],[id*=modal],[id*=dialog],[id*=popup],[id*=overlay],[id*=confirm],[class*=exit],[class*=quit],[class*=modal],[class*=dialog],[class*=popup],[class*=overlay],[class*=backdrop],[class*=confirm]';"
      + "var list;try{list=document.querySelectorAll(sel);}catch(e){return 'HIDDEN';}"
      + "for(var i=0;i<list.length;i++){var el=list[i];if(!el||el.nodeType!==1)continue;"
      + "var s=null;try{s=window.getComputedStyle(el);}catch(e){}if(!s)continue;"
      + "if(s.display==='none'||s.visibility==='hidden'||parseFloat(s.opacity)<0.05)continue;"
      + "var r=el.getBoundingClientRect();if(r.width<8||r.height<8)continue;"
      + "var tag=(el.tagName||'').toUpperCase();var role=(el.getAttribute('role')||'').toLowerCase();"
      + "if(tag==='DIALOG'||role==='dialog'||role==='alertdialog'||(el.getAttribute('aria-modal')||'').toLowerCase()==='true')return 'VISIBLE';"
      + "var pos=s.position;if(pos==='fixed'||pos==='absolute')return 'VISIBLE';}"
      + "return 'HIDDEN';})()";

    /** Replays the back-button signals a history/popstate based page listens to. */
    private static final String BACK_DISPATCH_JS =
        "(function(){"
      + "try{window.dispatchEvent(new PopStateEvent('popstate',{state:window.history.state}));}"
      + "catch(e){try{var ev=document.createEvent('PopStateEvent');ev.initPopStateEvent('popstate',false,false,window.history.state);window.dispatchEvent(ev);}catch(_){}}"
      + "try{document.dispatchEvent(new CustomEvent('appexitrequest',{cancelable:true,bubbles:true}));}catch(e){}"
      + "try{document.dispatchEvent(new CustomEvent('backbutton',{cancelable:true,bubbles:true}));}catch(e){}"
      + "return 'OK';})()";

    @Override
    public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        loadDisplayConfig();
        WebView.setWebContentsDebuggingEnabled(webContentsDebuggingEnabled);
        applyDisplaySettings();
        setupModernBackNavigation();
        try {
            if (getBridge() != null && getBridge().getWebView() != null) {
                getBridge().getWebView().addJavascriptInterface(new MediaBridge(), "__LocalBuilderNative");
                getBridge().getWebView().addJavascriptInterface(new NotificationBridge(), "__LocalBuilderNotifications");
            }
        } catch (Exception ignored) {}
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        if (requestCode == REQ_NOTIF_PERM || hasNotifPermission()) {
            notifyWebPermissionsUpdated();
            flushPendingNotifications();
        }
    }

    private boolean hasNotifPermission() {
        if (Build.VERSION.SDK_INT < 33) return true;
        return checkSelfPermission("android.permission.POST_NOTIFICATIONS") == PackageManager.PERMISSION_GRANTED;
    }

    private List<String> declaredPermissionsList() {
        try {
            PackageInfo info = getPackageManager().getPackageInfo(getPackageName(), PackageManager.GET_PERMISSIONS);
            if (info.requestedPermissions != null) return Arrays.asList(info.requestedPermissions);
        } catch (Exception ignored) {}
        return new ArrayList<>();
    }

    private void requestNotifPermission() {
        if (Build.VERSION.SDK_INT < 33 || hasNotifPermission() || !declaredPermissionsList().contains("android.permission.POST_NOTIFICATIONS")) {
            notifyWebPermissionsUpdated();
            flushPendingNotifications();
            return;
        }
        requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"}, REQ_NOTIF_PERM);
    }

    private void notifyWebPermissionsUpdated() {
        try {
            if (getBridge() != null && getBridge().getWebView() != null) {
                WebView wv = getBridge().getWebView();
                wv.post(() -> wv.evaluateJavascript(
                        "if(window.NativeApp&&typeof window.NativeApp.onPermissionChanged==='function')window.NativeApp.onPermissionChanged();",
                        null));
            }
        } catch (Exception ignored) {}
    }

    private void handleShowNotification(String title, String body, String tag, String iconUrl) {
        if (Build.VERSION.SDK_INT >= 33 && !hasNotifPermission() && declaredPermissionsList().contains("android.permission.POST_NOTIFICATIONS")) {
            pendingNotifications.add(new String[]{title, body, tag, iconUrl});
            requestNotifPermission();
            return;
        }
        postNativeNotification(title, body, tag);
    }

    private void flushPendingNotifications() {
        if (pendingNotifications.isEmpty() || !hasNotifPermission()) {
            pendingNotifications.clear();
            return;
        }
        List<String[]> queued = new ArrayList<>(pendingNotifications);
        pendingNotifications.clear();
        for (String[] item : queued) postNativeNotification(item[0], item[1], item[2]);
    }

    @SuppressWarnings("deprecation")
    private void postNativeNotification(String title, String body, String tag) {
        try {
            NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
            if (nm == null) return;
            if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(NOTIF_CHANNEL_ID) == null) {
                NotificationChannel ch = new NotificationChannel(NOTIF_CHANNEL_ID, "App Notifications", NotificationManager.IMPORTANCE_HIGH);
                ch.enableVibration(true);
                nm.createNotificationChannel(ch);
            }
            String safeTitle = (title == null || title.trim().isEmpty()) ? "Notification" : title.trim();
            String safeBody = body == null ? "" : body.trim();
            String safeTag = tag == null ? "" : tag.trim();
            int notifId = !safeTag.isEmpty() ? (safeTag.hashCode() & 0x7fffffff) : notifIdCounter.getAndIncrement();
            Intent launch = getPackageManager().getLaunchIntentForPackage(getPackageName());
            if (launch == null) launch = new Intent(this, getClass());
            launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
            int flags = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 23 ? PendingIntent.FLAG_IMMUTABLE : 0);
            PendingIntent pi = PendingIntent.getActivity(this, notifId, launch, flags);
            int iconRes = getApplicationInfo().icon != 0 ? getApplicationInfo().icon : android.R.drawable.ic_dialog_info;
            Notification.Builder b = Build.VERSION.SDK_INT >= 26 ? new Notification.Builder(this, NOTIF_CHANNEL_ID) : new Notification.Builder(this);
            b.setSmallIcon(iconRes).setContentTitle(safeTitle).setAutoCancel(true).setContentIntent(pi);
            if (!safeBody.isEmpty()) {
                b.setContentText(safeBody);
                b.setStyle(new Notification.BigTextStyle().bigText(safeBody));
            }
            if (Build.VERSION.SDK_INT < 26) b.setPriority(Notification.PRIORITY_HIGH).setDefaults(Notification.DEFAULT_ALL);
            nm.notify(notifId, b.build());
        } catch (Exception ignored) {}
    }

    public class NotificationBridge {
        @JavascriptInterface
        public void showNotification(String title, String body, String tag, String iconUrl) {
            runOnUiThread(() -> handleShowNotification(title, body, tag, iconUrl));
        }

        @JavascriptInterface
        public void cancelNotification(String tag) {
            if (tag == null || tag.trim().isEmpty()) return;
            runOnUiThread(() -> {
                try {
                    NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
                    if (nm != null) nm.cancel(tag.trim().hashCode() & 0x7fffffff);
                } catch (Exception ignored) {}
            });
        }

        @JavascriptInterface
        public boolean isNotificationPermissionGranted() {
            return hasNotifPermission();
        }

        @JavascriptInterface
        public void requestNotificationPermission() {
            runOnUiThread(() -> requestNotifPermission());
        }
    }

    public class MediaBridge {
        @JavascriptInterface
        public float getVolume() {
            try {
                AudioManager am = (AudioManager) getSystemService(Context.AUDIO_SERVICE);
                if (am == null) return 1.0f;
                int max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC);
                if (max <= 0) return 1.0f;
                return Math.max(0f, Math.min(1f, (float) am.getStreamVolume(AudioManager.STREAM_MUSIC) / (float) max));
            } catch (Exception e) { return 1.0f; }
        }

        @JavascriptInterface
        public void setVolume(float level) {
            final float clamped = Math.max(0f, Math.min(1f, level));
            try {
                AudioManager am = (AudioManager) getSystemService(Context.AUDIO_SERVICE);
                if (am == null) return;
                int max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC);
                if (max <= 0) return;
                int target = Math.round(clamped * max);
                if (am.getStreamVolume(AudioManager.STREAM_MUSIC) != target) {
                    am.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0);
                }
            } catch (Exception ignored) {}
        }

        @JavascriptInterface
        public float getBrightness() {
            try {
                Window w = getWindow();
                if (w != null && w.getAttributes() != null && w.getAttributes().screenBrightness >= 0f) {
                    return Math.max(0.01f, Math.min(1f, w.getAttributes().screenBrightness));
                }
                int sys = Settings.System.getInt(getContentResolver(), Settings.System.SCREEN_BRIGHTNESS, 128);
                float scale = sys > 1023 ? 4095f : (sys > 255 ? 1023f : 255f);
                return Math.max(0.01f, Math.min(1f, sys / scale));
            } catch (Exception e) { return 0.5f; }
        }

        @JavascriptInterface
        public void setBrightness(float level) {
            final float clamped = Math.max(0.01f, Math.min(1f, level));
            runOnUiThread(() -> {
                try {
                    Window w = getWindow();
                    if (w == null) return;
                    WindowManager.LayoutParams lp = w.getAttributes();
                    lp.screenBrightness = clamped;
                    w.setAttributes(lp);
                } catch (Exception ignored) {}
            });
        }

        @JavascriptInterface
        public void resetBrightness() {
            runOnUiThread(() -> {
                try {
                    Window w = getWindow();
                    if (w == null) return;
                    WindowManager.LayoutParams lp = w.getAttributes();
                    lp.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE;
                    w.setAttributes(lp);
                } catch (Exception ignored) {}
            });
        }
    }

    @Override
    public void onResume() {
        super.onResume();
        applyDisplaySettings();
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) {
            applyDisplaySettings();
        }
    }

    private void loadDisplayConfig() {
        try {
            InputStream is = getAssets().open("public/app_display_config.json");
            int size = is.available();
            byte[] buffer = new byte[size];
            is.read(buffer);
            is.close();
            String jsonStr = new String(buffer, StandardCharsets.UTF_8);
            JSONObject json = new JSONObject(jsonStr);

            displayMode = json.optString("displayMode", displayMode);
            showStatusBar = json.optBoolean("showStatusBar", showStatusBar);
            statusBarColor = json.optString("statusBarColor", statusBarColor);
            statusBarIconColor = json.optString("statusBarIconColor", statusBarIconColor);
            showNavigationBar = json.optBoolean("showNavigationBar", showNavigationBar);
            navigationBarColor = json.optString("navigationBarColor", navigationBarColor);
            navigationBarIconColor = json.optString("navigationBarIconColor", navigationBarIconColor);
            preserveHtmlExitDialog = json.optBoolean("preserveHtmlExitDialog", preserveHtmlExitDialog);
            // Invariant: preserve and material may never both be on. Both off is valid.
            useNativeExitDialog = json.optBoolean("useNativeExitDialog", useNativeExitDialog) && !preserveHtmlExitDialog;
            enableHistoryNavigation = json.optBoolean("enableHistoryNavigation", enableHistoryNavigation);
            webContentsDebuggingEnabled = json.optBoolean("webContentsDebuggingEnabled", webContentsDebuggingEnabled);
        } catch (Exception ignored) {
        }
    }

    private void applyDisplaySettings() {
        Window window = getWindow();
        if (window == null) return;
        View decorView = window.getDecorView();
        WindowInsetsControllerCompat controller = WindowCompat.getInsetsController(window, decorView);

        boolean hideStatus = false;
        boolean hideNav = false;

        if ("fullscreen".equalsIgnoreCase(displayMode)) {
            hideStatus = true;
            hideNav = true;
        } else if ("custom".equalsIgnoreCase(displayMode)) {
            hideStatus = !showStatusBar;
            hideNav = !showNavigationBar;
        } else {
            hideStatus = false;
            hideNav = false;
        }

        if (controller != null) {
            controller.setSystemBarsBehavior(WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);

            if (hideStatus) {
                controller.hide(WindowInsetsCompat.Type.statusBars());
            } else {
                controller.show(WindowInsetsCompat.Type.statusBars());
            }

            if (hideNav) {
                controller.hide(WindowInsetsCompat.Type.navigationBars());
            } else {
                controller.show(WindowInsetsCompat.Type.navigationBars());
            }
        }

        boolean isTransparentStatus = "transparent".equalsIgnoreCase(statusBarColor) || "#00000000".equals(statusBarColor);
        WindowCompat.setDecorFitsSystemWindows(window, false);

        int statusColorInt = parseColor(statusBarColor, Color.parseColor("#212121"));
        int navColorInt = parseColor(navigationBarColor, Color.parseColor("#212121"));

        View contentView = findViewById(android.R.id.content);
        if (contentView != null) {
            contentView.setBackgroundColor(statusColorInt);
            final boolean finalHideStatus = hideStatus;
            final boolean finalHideNav = hideNav;
            final boolean finalIsTransparent = isTransparentStatus;
            ViewCompat.setOnApplyWindowInsetsListener(contentView, (v, windowInsets) -> {
                Insets insets = windowInsets.getInsets(WindowInsetsCompat.Type.systemBars());
                Insets imeInsets = windowInsets.getInsets(WindowInsetsCompat.Type.ime());
                int topPadding = (finalHideStatus || finalIsTransparent) ? 0 : insets.top;
                int navBottom = finalHideNav ? 0 : insets.bottom;
                int bottomPadding = Math.max(navBottom, imeInsets.bottom);
                v.setPadding(insets.left, topPadding, insets.right, bottomPadding);
                return windowInsets;
            });
        }

        try {
            window.addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS);
            window.clearFlags(WindowManager.LayoutParams.FLAG_TRANSLUCENT_STATUS | WindowManager.LayoutParams.FLAG_TRANSLUCENT_NAVIGATION);

            if (!hideStatus) {
                window.setStatusBarColor(statusColorInt);

                if (controller != null) {
                    boolean darkIcons;
                    if ("dark".equalsIgnoreCase(statusBarIconColor)) {
                        darkIcons = true;
                    } else if ("light".equalsIgnoreCase(statusBarIconColor)) {
                        darkIcons = false;
                    } else {
                        darkIcons = isBrightColor(statusColorInt);
                    }
                    controller.setAppearanceLightStatusBars(darkIcons);
                }
            }

            if (!hideNav) {
                window.setNavigationBarColor(navColorInt);

                if (controller != null) {
                    boolean darkIcons;
                    if ("dark".equalsIgnoreCase(navigationBarIconColor)) {
                        darkIcons = true;
                    } else if ("light".equalsIgnoreCase(navigationBarIconColor)) {
                        darkIcons = false;
                    } else {
                        darkIcons = isBrightColor(navColorInt);
                    }
                    controller.setAppearanceLightNavigationBars(darkIcons);
                }
            }
        } catch (Exception ignored) {
        }
    }

    private int parseColor(String hex, int fallback) {
        if (hex == null || hex.trim().isEmpty()) return fallback;
        try {
            String clean = hex.trim();
            if (clean.equalsIgnoreCase("transparent")) return Color.TRANSPARENT;
            if (!clean.startsWith("#")) clean = "#" + clean;
            return Color.parseColor(clean);
        } catch (Exception e) {
            return fallback;
        }
    }

    private boolean isBrightColor(int color) {
        if (Color.alpha(color) < 50) return false;
        int r = Color.red(color);
        int g = Color.green(color);
        int b = Color.blue(color);
        double luminance = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0;
        return luminance > 0.5;
    }

    private void setupModernBackNavigation() {
        getOnBackPressedDispatcher().addCallback(this, new androidx.activity.OnBackPressedCallback(true) {
            @Override
            public void handleOnBackPressed() {
                performBackPressedFlow();
            }
        });
    }

    private void performBackPressedFlow() {
        if (getBridge() == null || getBridge().getWebView() == null) {
            if (useNativeExitDialog) {
                showNativeExitConfirmation();
            } else {
                finish();
            }
            return;
        }

        getBridge().getWebView().evaluateJavascript(
            "typeof window.NativeApp !== 'undefined' && typeof window.NativeApp.handleBackPress === 'function' ? window.NativeApp.handleBackPress() : 'NOT_HANDLED';",
            result -> {
                String clean = result != null ? result.replace(String.valueOf('"'), "").trim() : "NOT_HANDLED";
                if ("MODAL_CLOSED".equalsIgnoreCase(clean) || "HANDSHAKE_STARTED".equalsIgnoreCase(clean) || "HANDLED_BY_WEB_APP".equalsIgnoreCase(clean)) {
                    return;
                }
                if (enableHistoryNavigation && getBridge().getWebView().canGoBack()) {
                    getBridge().getWebView().goBack();
                    return;
                }
                giveWebAppLastBackChance();
            }
        );
    }

    /**
     * Gives the page one last chance to present its own exit dialog.
     *
     * On a cold start Chromium marks same-document history entries created
     * without a user gesture as "skippable", so a page whose back handler is a
     * history sentinel (pushState on load + popstate) has that entry skipped by
     * the hardware back button. popstate never fires and canGoBack() is false,
     * so exiting here would close the app without ever asking the user.
     *
     * We synthesize the events such pages listen to, then fall back to the
     * platform exit dialog when nothing appears. An already open page dialog is
     * simply dismissed by the press.
     */
    private void giveWebAppLastBackChance() {
        com.getcapacitor.Bridge bridge = getBridge();
        android.webkit.WebView view = bridge == null ? null : bridge.getWebView();
        if (view == null) {
            if (useNativeExitDialog) {
                showNativeExitConfirmation();
            } else {
                finishAffinity();
            }
            return;
        }

        view.evaluateJavascript(DIALOG_PROBE_JS, probe -> {
            boolean dialogOpen = probe != null && probe.contains("VISIBLE");
            view.evaluateJavascript(BACK_DISPATCH_JS, null);
            if (dialogOpen) {
                // The press dismissed the page's own dialog; stay in the app.
                return;
            }
            view.postDelayed(() -> {
                if (isFinishing() || isDestroyed()) return;
                view.evaluateJavascript(DIALOG_PROBE_JS, after -> {
                    if (isFinishing() || isDestroyed()) return;
                    if (after != null && after.contains("VISIBLE")) return;
                    if (preserveHtmlExitDialog || useNativeExitDialog) {
                        showNativeExitConfirmation();
                    } else {
                        finishAffinity();
                    }
                });
            }, 450L);
        });
    }

    private void showNativeExitConfirmation() {
        new androidx.appcompat.app.AlertDialog.Builder(this)
            .setTitle("Exit Application")
            .setMessage("Are you sure you want to exit?")
            .setPositiveButton("Exit", (dialog, which) -> finishAffinity())
            .setNegativeButton("Cancel", (dialog, which) -> dialog.dismiss())
            .setCancelable(true)
            .show();
    }
}
''');

    // android/gradle.properties
    final gradlePropertiesFile = File(p.join(androidDir.path, 'gradle.properties'));
    await gradlePropertiesFile.writeAsString('''org.gradle.jvmargs=-Xmx2048m -XX:MaxMetaspaceSize=512m
android.useAndroidX=true
android.enableJetifier=true
android.suppressUnsupportedCompileSdk=35
''');

    // android/settings.gradle
    final settingsGradleFile = File(p.join(androidDir.path, 'settings.gradle'));
    await settingsGradleFile.writeAsString('''include ':app'
rootProject.name = "${configuration.appName.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '')}"
''');

    // android/build.gradle
    final rootGradleFile = File(p.join(androidDir.path, 'build.gradle'));
    await rootGradleFile.writeAsString('''buildscript {
    repositories {
        google()
        mavenCentral()
    }
    dependencies {
        classpath 'com.android.tools.build:gradle:8.2.2'
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}
''');

    // app/build.gradle
    final appGradleFile = File(p.join(androidDir.path, 'app', 'build.gradle'));
    await appGradleFile.writeAsString('''apply plugin: 'com.android.application'

android {
    namespace "${configuration.packageId}"
    compileSdkVersion 35
    defaultConfig {
        applicationId "${configuration.packageId}"
        minSdkVersion 22
        targetSdkVersion 35
        versionCode ${configuration.versionCode}
        versionName "${configuration.versionName}"
        testInstrumentationRunner "androidx.test.runner.AndroidJUnitRunner"
    }
    buildTypes {
        release {
            minifyEnabled false
            proguardFiles getDefaultProguardFile('proguard-android.txt'), 'proguard-rules.pro'
        }
    }
}

dependencies {
    implementation fileTree(dir: 'libs', include: ['*.jar'])
    implementation 'androidx.appcompat:appcompat:1.6.1'
}
''');

    return GenerationResult(
      projectDir: capDir,
      wwwDir: wwwDir,
      androidDir: androidDir,
      manifestFile: manifestFile,
      capacitorConfigFile: capConfigTsFile,
      copiedFiles: copiedFiles,
      warnings: warnings,
    );
  }

  String _generateAndroidManifest({
    required ProjectConfiguration configuration,
    required List<String> approvedPermissions,
    required List<CapacitorPluginModel> activePlugins,
  }) {
    final permissionsBuffer = StringBuffer();

    // Default internet permission
    permissionsBuffer.writeln('    <uses-permission android:name="android.permission.INTERNET" />');

    // Add approved user permissions
    final cleanApproved = approvedPermissions.toSet();
    cleanApproved.remove('android.permission.INTERNET');

    for (final perm in cleanApproved) {
      permissionsBuffer.writeln('    ${AndroidPermissionRegistry.generateManifestTag(perm)}');
    }

    // Hardware features from active plugins
    final featuresBuffer = StringBuffer();
    for (final plugin in activePlugins.where((p) => p.isEnabled)) {
      for (final tag in plugin.manifestTags) {
        featuresBuffer.writeln('    $tag');
      }
    }

    String orientationAttr = '';
    if (configuration.orientation == 'portrait') {
      orientationAttr = 'android:screenOrientation="portrait"';
    } else if (configuration.orientation == 'landscape') {
      orientationAttr = 'android:screenOrientation="landscape"';
    }

    return '''<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

$permissionsBuffer
$featuresBuffer
    <application
        android:allowBackup="true"
        android:icon="@mipmap/ic_launcher"
        android:label="@string/app_name"
        android:roundIcon="@mipmap/ic_launcher_round"
        android:supportsRtl="true"
        android:theme="@style/AppTheme.NoActionBar">

        <activity
            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|locale|smallestScreenSize|screenLayout|uiMode"
            android:name="${configuration.packageId}.MainActivity"
            android:label="@string/title_activity_main"
            android:theme="@style/AppTheme.NoActionBar"
            android:launchMode="singleTask"
            android:windowSoftInputMode="adjustResize"
            $orientationAttr
            android:exported="true">

            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>

        </activity>

    </application>

</manifest>
''';
  }
}

