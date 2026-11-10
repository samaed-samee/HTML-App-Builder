package com.localbuilder.webapp;

import android.Manifest;
import android.app.Activity;
import android.app.AlertDialog;
import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ActivityInfo;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.content.res.ColorStateList;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.ConnectivityManager;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.webkit.CookieManager;
import android.webkit.GeolocationPermissions;
import android.webkit.PermissionRequest;
import android.webkit.URLUtil;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;

import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.URLConnection;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Native runtime for "Website URL" APKs built by Local Web APK Builder.
 *
 * Features: pull-to-refresh, top loading bar, offline cache fallback with a
 * native retry screen, runtime permissions for mic/camera/location requested
 * by the website, HTML5 fullscreen video with auto landscape, file upload,
 * external app links and history-based back navigation.
 *
 * Configuration is read from assets/public/app_display_config.json, which the
 * builder injects at packaging time.
 */
public class MainActivity extends Activity {

    private static final String ASSET_HOST = "appassets.androidplatform.net";
    private static final String DEFAULT_START = "https://" + ASSET_HOST + "/assets/public/index.html";

    private static final int REQ_STARTUP_PERMS = 100;
    private static final int REQ_WEB_PERMS = 101;
    private static final int REQ_GEO_PERMS = 102;
    private static final int REQ_FILE_CHOOSER = 103;

    private JSONObject config = new JSONObject();
    private boolean pullToRefreshEnabled = true;
    private boolean loadingBarEnabled = true;
    private boolean offlineCacheEnabled = true;
    private boolean historyNavigation = true;
    private boolean nativeExitDialog = false;
    private boolean hideStatusBar = false;
    private boolean hideNavigationBar = false;
    private int statusBarColor = Color.parseColor("#212121");
    private int navigationBarColor = Color.parseColor("#212121");
    private String statusBarIconMode = "auto";
    private String navigationBarIconMode = "auto";

    private WebView webView;
    private PullToRefreshLayout refreshLayout;
    private ProgressBar loadingBar;
    private View offlineView;
    private View topInsetView;
    private View bottomInsetView;

    private View customView;
    private WebChromeClient.CustomViewCallback customViewCallback;
    private int orientationBeforeFullscreen = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED;

    private boolean mainFrameFailed = false;
    private boolean triedCacheFallback = false;
    private String failedUrl;

    private PermissionRequest pendingWebPermission;
    private String[] pendingWebResources;
    private GeolocationPermissions.Callback pendingGeoCallback;
    private String pendingGeoOrigin;
    private ValueCallback<Uri[]> fileCallback;

    private ConnectivityManager.NetworkCallback networkCallback;

    // ------------------------------------------------------------------ lifecycle

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        loadConfig();
        buildLayout();
        configureWebView();
        applySystemBars(false);
        registerNetworkCallback();

        String startUrl = config.optString("webUrl", "");
        if (startUrl == null || startUrl.trim().isEmpty() || "null".equals(startUrl)) {
            startUrl = DEFAULT_START;
        }
        updateCacheMode();
        webView.loadUrl(startUrl.trim());

        if (config.optBoolean("requestPermissionsAtStartup", false)) {
            requestStartupPermissions();
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (webView != null) webView.onResume();
    }

    @Override
    protected void onPause() {
        if (webView != null) webView.onPause();
        CookieManager.getInstance().flush();
        super.onPause();
    }

    @Override
    protected void onDestroy() {
        unregisterNetworkCallback();
        if (webView != null) {
            webView.stopLoading();
            webView.destroy();
            webView = null;
        }
        super.onDestroy();
    }

    @Override
    public void onBackPressed() {
        if (customView != null) {
            hideCustomView();
            return;
        }
        if (historyNavigation && webView != null && webView.canGoBack()) {
            webView.goBack();
            return;
        }
        if (nativeExitDialog) {
            new AlertDialog.Builder(this)
                    .setMessage("Exit app?")
                    .setPositiveButton("Exit", (d, w) -> finish())
                    .setNegativeButton("Cancel", null)
                    .show();
            return;
        }
        super.onBackPressed();
    }

    // ------------------------------------------------------------------ config

    private void loadConfig() {
        try (InputStream in = getAssets().open("public/app_display_config.json")) {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buf = new byte[4096];
            int n;
            while ((n = in.read(buf)) != -1) out.write(buf, 0, n);
            config = new JSONObject(out.toString("UTF-8"));
        } catch (Exception ignored) {
            config = new JSONObject();
        }
        pullToRefreshEnabled = config.optBoolean("pullToRefresh", true);
        loadingBarEnabled = config.optBoolean("showLoadingBar", true);
        offlineCacheEnabled = config.optBoolean("offlineCache", true);
        historyNavigation = config.optBoolean("enableHistoryNavigation", true);
        nativeExitDialog = config.optBoolean("useNativeExitDialog", false);

        String displayMode = config.optString("displayMode", "default");
        boolean fullscreen = "fullscreen".equals(displayMode);
        hideStatusBar = fullscreen || !config.optBoolean("showStatusBar", true);
        hideNavigationBar = fullscreen || !config.optBoolean("showNavigationBar", true);
        statusBarColor = parseColor(config.optString("statusBarColor", "#212121"), statusBarColor);
        navigationBarColor = parseColor(config.optString("navigationBarColor", "#212121"), navigationBarColor);
        statusBarIconMode = config.optString("statusBarIconColor", "auto");
        navigationBarIconMode = config.optString("navigationBarIconColor", "auto");

        String orientation = config.optString("orientation", "unspecified");
        if ("portrait".equals(orientation)) {
            setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_PORTRAIT);
        } else if ("landscape".equals(orientation)) {
            setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE);
        } else if ("auto".equals(orientation) || "sensor".equals(orientation)) {
            setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_FULL_USER);
        }
    }

    private static int parseColor(String value, int fallback) {
        try {
            return Color.parseColor(value);
        } catch (Exception e) {
            return fallback;
        }
    }

    // ------------------------------------------------------------------ layout

    private int dp(float v) {
        return Math.round(v * getResources().getDisplayMetrics().density);
    }

    private void buildLayout() {
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(Color.WHITE);

        topInsetView = new View(this);
        topInsetView.setBackgroundColor(statusBarColor);
        root.addView(topInsetView, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0));

        FrameLayout content = new FrameLayout(this);
        root.addView(content, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f));

        bottomInsetView = new View(this);
        bottomInsetView.setBackgroundColor(navigationBarColor);
        root.addView(bottomInsetView, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0));

        webView = new WebView(this);
        refreshLayout = new PullToRefreshLayout(this, webView);
        refreshLayout.setEnabledPull(pullToRefreshEnabled);
        refreshLayout.setOnRefreshListener(() -> {
            if (offlineView.getVisibility() == View.VISIBLE) {
                retry();
            } else {
                updateCacheMode();
                webView.reload();
            }
        });
        content.addView(refreshLayout, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        loadingBar = new ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal);
        loadingBar.setMax(100);
        loadingBar.setIndeterminate(false);
        loadingBar.setProgressTintList(ColorStateList.valueOf(Color.parseColor("#1A73E8")));
        loadingBar.setProgressBackgroundTintList(ColorStateList.valueOf(Color.TRANSPARENT));
        loadingBar.setVisibility(View.GONE);
        FrameLayout.LayoutParams barLp = new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(3));
        barLp.gravity = Gravity.TOP;
        // Horizontal ProgressBar has internal padding; pull it up so the bar hugs the top edge.
        barLp.topMargin = -dp(6);
        barLp.height = dp(14);
        content.addView(loadingBar, barLp);

        offlineView = buildOfflineView();
        offlineView.setVisibility(View.GONE);
        content.addView(offlineView, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        root.setOnApplyWindowInsetsListener((v, insets) -> {
            updateInsetViews(insets);
            return insets;
        });
        setContentView(root);
    }

    private void updateInsetViews(WindowInsets insets) {
        int top = 0;
        int bottom = 0;
        if (customView == null) {
            if (Build.VERSION.SDK_INT >= 30) {
                top = hideStatusBar ? 0 : insets.getInsets(WindowInsets.Type.statusBars()).top;
                int nav = hideNavigationBar ? 0 : insets.getInsets(WindowInsets.Type.navigationBars()).bottom;
                int ime = insets.getInsets(WindowInsets.Type.ime()).bottom;
                bottom = Math.max(nav, ime);
            } else {
                top = hideStatusBar ? 0 : insets.getSystemWindowInsetTop();
                bottom = insets.getSystemWindowInsetBottom();
            }
        }
        setHeight(topInsetView, top);
        setHeight(bottomInsetView, bottom);
    }

    private static void setHeight(View v, int h) {
        ViewGroup.LayoutParams lp = v.getLayoutParams();
        if (lp.height != h) {
            lp.height = h;
            v.setLayoutParams(lp);
        }
    }

    private View buildOfflineView() {
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setGravity(Gravity.CENTER);
        box.setBackgroundColor(Color.parseColor("#0F172A"));
        box.setPadding(dp(32), dp(32), dp(32), dp(32));
        box.setClickable(true);

        TextView icon = new TextView(this);
        icon.setText("\u26A0");
        icon.setTextSize(44);
        icon.setTextColor(Color.parseColor("#38BDF8"));
        icon.setGravity(Gravity.CENTER);
        box.addView(icon);

        TextView title = new TextView(this);
        title.setText("No Internet Connection");
        title.setTextSize(20);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        title.setTextColor(Color.WHITE);
        title.setGravity(Gravity.CENTER);
        title.setPadding(0, dp(16), 0, dp(8));
        box.addView(title);

        TextView msg = new TextView(this);
        msg.setText("This page isn't available offline yet. Check your connection and try again.");
        msg.setTextSize(14);
        msg.setTextColor(Color.parseColor("#94A3B8"));
        msg.setGravity(Gravity.CENTER);
        msg.setPadding(0, 0, 0, dp(24));
        box.addView(msg);

        Button retry = new Button(this);
        retry.setText("Retry");
        retry.setAllCaps(false);
        retry.setTextColor(Color.WHITE);
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(Color.parseColor("#0284C7"));
        bg.setCornerRadius(dp(24));
        retry.setBackground(bg);
        retry.setPadding(dp(32), 0, dp(32), 0);
        retry.setOnClickListener(v -> retry());
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT, dp(48));
        lp.gravity = Gravity.CENTER_HORIZONTAL;
        box.addView(retry, lp);
        return box;
    }

    // ------------------------------------------------------------------ system bars

    @SuppressWarnings("deprecation")
    private void applySystemBars(boolean immersive) {
        Window window = getWindow();
        boolean hideStatus = immersive || hideStatusBar;
        boolean hideNav = immersive || hideNavigationBar;

        window.setStatusBarColor(Color.TRANSPARENT);
        window.setNavigationBarColor(Color.TRANSPARENT);
        topInsetView.setBackgroundColor(statusBarColor);
        bottomInsetView.setBackgroundColor(navigationBarColor);

        boolean lightStatus = useDarkIcons(statusBarIconMode, statusBarColor);
        boolean lightNav = useDarkIcons(navigationBarIconMode, navigationBarColor);

        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false);
            WindowInsetsController c = window.getInsetsController();
            if (c != null) {
                c.setSystemBarsAppearance(
                        (lightStatus ? WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS : 0)
                                | (lightNav ? WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS : 0),
                        WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                                | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS);
                c.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
                if (hideStatus) c.hide(WindowInsets.Type.statusBars()); else c.show(WindowInsets.Type.statusBars());
                if (hideNav) c.hide(WindowInsets.Type.navigationBars()); else c.show(WindowInsets.Type.navigationBars());
            }
        } else {
            int flags = View.SYSTEM_UI_FLAG_LAYOUT_STABLE | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN;
            if (hideStatus) flags |= View.SYSTEM_UI_FLAG_FULLSCREEN;
            if (hideNav) flags |= View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION;
            if (hideStatus || hideNav) flags |= View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY;
            if (lightStatus && Build.VERSION.SDK_INT >= 23) flags |= View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR;
            if (lightNav && Build.VERSION.SDK_INT >= 26) flags |= View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR;
            window.getDecorView().setSystemUiVisibility(flags);
        }
        View root = window.getDecorView();
        root.requestApplyInsets();
    }

    private static boolean useDarkIcons(String mode, int background) {
        if ("dark".equals(mode)) return true;
        if ("light".equals(mode)) return false;
        double lum = (0.299 * Color.red(background) + 0.587 * Color.green(background) + 0.114 * Color.blue(background)) / 255.0;
        return lum > 0.6;
    }

    // ------------------------------------------------------------------ webview

    private void configureWebView() {
        WebSettings s = webView.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setJavaScriptCanOpenWindowsAutomatically(true);
        s.setSupportMultipleWindows(false);
        s.setUseWideViewPort(true);
        s.setLoadWithOverviewMode(true);
        s.setBuiltInZoomControls(true);
        s.setDisplayZoomControls(false);
        s.setGeolocationEnabled(true);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(true);
        s.setMixedContentMode(WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE);

        CookieManager cookies = CookieManager.getInstance();
        cookies.setAcceptCookie(true);
        cookies.setAcceptThirdPartyCookies(webView, true);

        webView.setWebViewClient(new RuntimeWebViewClient());
        webView.setWebChromeClient(new RuntimeChromeClient());
        webView.setDownloadListener((url, userAgent, contentDisposition, mimeType, contentLength) -> {
            if (url == null || url.startsWith("blob:") || url.startsWith("data:")) return;
            openExternal(Uri.parse(url));
        });
    }

    private boolean isOnline() {
        ConnectivityManager cm = (ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE);
        if (cm == null) return true;
        Network n = cm.getActiveNetwork();
        if (n == null) return false;
        NetworkCapabilities caps = cm.getNetworkCapabilities(n);
        return caps != null && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET);
    }

    /** Online: normal HTTP caching. Offline: serve whatever is cached, even if stale. */
    private void updateCacheMode() {
        if (webView == null) return;
        int mode = WebSettings.LOAD_DEFAULT;
        if (offlineCacheEnabled && !isOnline()) {
            mode = WebSettings.LOAD_CACHE_ELSE_NETWORK;
        }
        webView.getSettings().setCacheMode(mode);
    }

    private void handleMainFrameError(String url) {
        mainFrameFailed = true;
        if (offlineCacheEnabled && !triedCacheFallback && url != null && url.startsWith("http")) {
            // Second attempt: load strictly from the WebView HTTP cache.
            triedCacheFallback = true;
            webView.getSettings().setCacheMode(WebSettings.LOAD_CACHE_ONLY);
            final String target = url;
            webView.post(() -> {
                mainFrameFailed = false;
                webView.loadUrl(target);
            });
            return;
        }
        failedUrl = url;
        showOffline(true);
    }

    private void showOffline(boolean show) {
        offlineView.setVisibility(show ? View.VISIBLE : View.GONE);
        if (show) {
            loadingBar.setVisibility(View.GONE);
            refreshLayout.setRefreshing(false);
        }
    }

    private void retry() {
        triedCacheFallback = false;
        mainFrameFailed = false;
        updateCacheMode();
        String target = failedUrl;
        if (target == null) target = webView.getUrl();
        if (target == null) target = DEFAULT_START;
        String current = webView.getUrl();
        if (current != null && current.equals(target)) {
            webView.reload();
        } else {
            webView.loadUrl(target);
        }
    }

    private void registerNetworkCallback() {
        ConnectivityManager cm = (ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE);
        if (cm == null) return;
        networkCallback = new ConnectivityManager.NetworkCallback() {
            @Override
            public void onAvailable(Network network) {
                runOnUiThread(() -> {
                    updateCacheMode();
                    if (offlineView != null && offlineView.getVisibility() == View.VISIBLE) {
                        retry();
                    }
                });
            }

            @Override
            public void onLost(Network network) {
                runOnUiThread(MainActivity.this::updateCacheMode);
            }
        };
        try {
            cm.registerDefaultNetworkCallback(networkCallback);
        } catch (Exception ignored) {
            networkCallback = null;
        }
    }

    private void unregisterNetworkCallback() {
        if (networkCallback == null) return;
        ConnectivityManager cm = (ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE);
        try {
            if (cm != null) cm.unregisterNetworkCallback(networkCallback);
        } catch (Exception ignored) {
        }
        networkCallback = null;
    }

    private void openExternal(Uri uri) {
        try {
            Intent i = new Intent(Intent.ACTION_VIEW, uri);
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            startActivity(i);
        } catch (ActivityNotFoundException ignored) {
        }
    }

    private WebResourceResponse loadLocalAsset(Uri uri) {
        String path = uri.getPath();
        if (path == null || !path.startsWith("/assets/")) return null;
        String assetPath = path.substring("/assets/".length());
        try {
            InputStream in = getAssets().open(assetPath);
            String mime = guessMime(assetPath);
            WebResourceResponse r = new WebResourceResponse(mime, "UTF-8", in);
            Map<String, String> headers = new HashMap<>();
            headers.put("Access-Control-Allow-Origin", "*");
            r.setResponseHeaders(headers);
            return r;
        } catch (Exception e) {
            return new WebResourceResponse("text/plain", "UTF-8", 404, "Not Found",
                    new HashMap<>(), new java.io.ByteArrayInputStream(new byte[0]));
        }
    }

    private static String guessMime(String path) {
        String lower = path.toLowerCase();
        if (lower.endsWith(".html") || lower.endsWith(".htm")) return "text/html";
        if (lower.endsWith(".js") || lower.endsWith(".mjs")) return "application/javascript";
        if (lower.endsWith(".css")) return "text/css";
        if (lower.endsWith(".json")) return "application/json";
        if (lower.endsWith(".svg")) return "image/svg+xml";
        if (lower.endsWith(".wasm")) return "application/wasm";
        if (lower.endsWith(".webp")) return "image/webp";
        String m = URLConnection.guessContentTypeFromName(path);
        return m != null ? m : "application/octet-stream";
    }

    private class RuntimeWebViewClient extends WebViewClient {
        @Override
        public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
            Uri uri = request.getUrl();
            if (uri != null && ASSET_HOST.equals(uri.getHost())) {
                return loadLocalAsset(uri);
            }
            return null;
        }

        @Override
        public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
            Uri uri = request.getUrl();
            String scheme = uri.getScheme() == null ? "" : uri.getScheme().toLowerCase();
            switch (scheme) {
                case "http":
                case "https":
                case "about":
                case "data":
                case "blob":
                case "javascript":
                    return false;
                case "intent":
                    try {
                        Intent intent = Intent.parseUri(uri.toString(), Intent.URI_INTENT_SCHEME);
                        intent.addCategory(Intent.CATEGORY_BROWSABLE);
                        intent.setComponent(null);
                        intent.setSelector(null);
                        startActivity(intent);
                    } catch (Exception e) {
                        try {
                            Intent intent = Intent.parseUri(uri.toString(), Intent.URI_INTENT_SCHEME);
                            String fallback = intent.getStringExtra("browser_fallback_url");
                            if (fallback != null && URLUtil.isNetworkUrl(fallback)) {
                                view.loadUrl(fallback);
                            }
                        } catch (Exception ignored) {
                        }
                    }
                    return true;
                default:
                    // tel:, mailto:, whatsapp:, market:, upi:, etc.
                    openExternal(uri);
                    return true;
            }
        }

        @Override
        public void onPageStarted(WebView view, String url, Bitmap favicon) {
            mainFrameFailed = false;
            if (loadingBarEnabled) {
                loadingBar.setProgress(5);
                loadingBar.setVisibility(View.VISIBLE);
            }
        }

        @Override
        public void onPageFinished(WebView view, String url) {
            loadingBar.setVisibility(View.GONE);
            refreshLayout.setRefreshing(false);
            CookieManager.getInstance().flush();
            if (!mainFrameFailed) {
                showOffline(false);
                failedUrl = null;
                if (triedCacheFallback) {
                    // Page came from cache; go back to normal mode for the next navigation.
                    triedCacheFallback = false;
                    updateCacheMode();
                }
            }
        }

        @Override
        public void onReceivedError(WebView view, WebResourceRequest request, WebResourceError error) {
            if (request.isForMainFrame()) {
                handleMainFrameError(request.getUrl().toString());
            }
        }
    }

    // ------------------------------------------------------------------ chrome client

    private class RuntimeChromeClient extends WebChromeClient {
        @Override
        public void onProgressChanged(WebView view, int newProgress) {
            if (!loadingBarEnabled) return;
            if (newProgress >= 100) {
                loadingBar.setVisibility(View.GONE);
                refreshLayout.setRefreshing(false);
            } else {
                loadingBar.setVisibility(View.VISIBLE);
                loadingBar.setProgress(Math.max(5, newProgress));
            }
        }

        @Override
        public void onPermissionRequest(final PermissionRequest request) {
            runOnUiThread(() -> handleWebPermissionRequest(request));
        }

        @Override
        public void onPermissionRequestCanceled(PermissionRequest request) {
            if (pendingWebPermission == request) {
                pendingWebPermission = null;
                pendingWebResources = null;
            }
        }

        @Override
        public void onGeolocationPermissionsShowPrompt(String origin, GeolocationPermissions.Callback callback) {
            if (hasPermission(Manifest.permission.ACCESS_FINE_LOCATION)
                    || hasPermission(Manifest.permission.ACCESS_COARSE_LOCATION)) {
                callback.invoke(origin, true, false);
                return;
            }
            pendingGeoOrigin = origin;
            pendingGeoCallback = callback;
            requestPermissions(new String[]{
                    Manifest.permission.ACCESS_FINE_LOCATION,
                    Manifest.permission.ACCESS_COARSE_LOCATION}, REQ_GEO_PERMS);
        }

        @Override
        public void onShowCustomView(View view, CustomViewCallback callback) {
            showCustomView(view, callback);
        }

        @Override
        public void onHideCustomView() {
            hideCustomView();
        }

        @Override
        public Bitmap getDefaultVideoPoster() {
            // Avoids the grey placeholder (and a crash on some devices when null is returned).
            return Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888);
        }

        @Override
        public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> callback, FileChooserParams params) {
            if (fileCallback != null) {
                fileCallback.onReceiveValue(null);
            }
            fileCallback = callback;
            try {
                Intent intent = params.createIntent();
                if (params.getMode() == FileChooserParams.MODE_OPEN_MULTIPLE) {
                    intent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
                }
                startActivityForResult(intent, REQ_FILE_CHOOSER);
                return true;
            } catch (Exception e) {
                fileCallback = null;
                return false;
            }
        }
    }

    // ------------------------------------------------------------------ fullscreen video

    private void showCustomView(View view, WebChromeClient.CustomViewCallback callback) {
        if (customView != null) {
            callback.onCustomViewHidden();
            return;
        }
        customView = view;
        customViewCallback = callback;
        orientationBeforeFullscreen = getRequestedOrientation();
        refreshLayout.setEnabledPull(false);

        FrameLayout decor = (FrameLayout) getWindow().getDecorView();
        view.setBackgroundColor(Color.BLACK);
        decor.addView(view, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        applySystemBars(true);
        setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE);
    }

    private void hideCustomView() {
        if (customView == null) return;
        FrameLayout decor = (FrameLayout) getWindow().getDecorView();
        decor.removeView(customView);
        customView = null;
        if (customViewCallback != null) {
            customViewCallback.onCustomViewHidden();
            customViewCallback = null;
        }
        setRequestedOrientation(orientationBeforeFullscreen);
        refreshLayout.setEnabledPull(pullToRefreshEnabled);
        applySystemBars(false);
    }

    // ------------------------------------------------------------------ permissions

    private boolean hasPermission(String perm) {
        return checkSelfPermission(perm) == PackageManager.PERMISSION_GRANTED;
    }

    private List<String> declaredPermissions() {
        try {
            PackageInfo info = getPackageManager().getPackageInfo(getPackageName(), PackageManager.GET_PERMISSIONS);
            if (info.requestedPermissions != null) return Arrays.asList(info.requestedPermissions);
        } catch (Exception ignored) {
        }
        return new ArrayList<>();
    }

    private void handleWebPermissionRequest(PermissionRequest request) {
        List<String> declared = declaredPermissions();
        List<String> needed = new ArrayList<>();
        List<String> resources = new ArrayList<>();
        for (String res : request.getResources()) {
            if (PermissionRequest.RESOURCE_AUDIO_CAPTURE.equals(res)) {
                resources.add(res);
                if (!hasPermission(Manifest.permission.RECORD_AUDIO)
                        && declared.contains(Manifest.permission.RECORD_AUDIO)) {
                    needed.add(Manifest.permission.RECORD_AUDIO);
                }
            } else if (PermissionRequest.RESOURCE_VIDEO_CAPTURE.equals(res)) {
                resources.add(res);
                if (!hasPermission(Manifest.permission.CAMERA)
                        && declared.contains(Manifest.permission.CAMERA)) {
                    needed.add(Manifest.permission.CAMERA);
                }
            } else if (PermissionRequest.RESOURCE_PROTECTED_MEDIA_ID.equals(res)) {
                resources.add(res);
            }
        }
        if (resources.isEmpty()) {
            request.deny();
            return;
        }
        if (needed.isEmpty()) {
            grantAllowed(request, resources.toArray(new String[0]));
            return;
        }
        if (pendingWebPermission != null) {
            pendingWebPermission.deny();
        }
        pendingWebPermission = request;
        pendingWebResources = resources.toArray(new String[0]);
        requestPermissions(needed.toArray(new String[0]), REQ_WEB_PERMS);
    }

    /** Grants only the web resources whose Android permission is actually granted. */
    private void grantAllowed(PermissionRequest request, String[] resources) {
        List<String> allowed = new ArrayList<>();
        for (String res : resources) {
            if (PermissionRequest.RESOURCE_AUDIO_CAPTURE.equals(res)) {
                if (hasPermission(Manifest.permission.RECORD_AUDIO)) allowed.add(res);
            } else if (PermissionRequest.RESOURCE_VIDEO_CAPTURE.equals(res)) {
                if (hasPermission(Manifest.permission.CAMERA)) allowed.add(res);
            } else {
                allowed.add(res);
            }
        }
        try {
            if (allowed.isEmpty()) {
                request.deny();
            } else {
                request.grant(allowed.toArray(new String[0]));
            }
        } catch (Exception ignored) {
        }
    }

    private void requestStartupPermissions() {
        List<String> declared = declaredPermissions();
        String[] dangerous = {
                Manifest.permission.RECORD_AUDIO,
                Manifest.permission.CAMERA,
                Manifest.permission.ACCESS_FINE_LOCATION,
                Manifest.permission.ACCESS_COARSE_LOCATION,
                "android.permission.POST_NOTIFICATIONS",
        };
        List<String> toRequest = new ArrayList<>();
        for (String p : dangerous) {
            if ("android.permission.POST_NOTIFICATIONS".equals(p) && Build.VERSION.SDK_INT < 33) continue;
            if (declared.contains(p) && !hasPermission(p)) toRequest.add(p);
        }
        if (!toRequest.isEmpty()) {
            requestPermissions(toRequest.toArray(new String[0]), REQ_STARTUP_PERMS);
        }
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        if (requestCode == REQ_WEB_PERMS && pendingWebPermission != null) {
            PermissionRequest req = pendingWebPermission;
            String[] res = pendingWebResources;
            pendingWebPermission = null;
            pendingWebResources = null;
            grantAllowed(req, res);
        } else if (requestCode == REQ_GEO_PERMS && pendingGeoCallback != null) {
            boolean granted = hasPermission(Manifest.permission.ACCESS_FINE_LOCATION)
                    || hasPermission(Manifest.permission.ACCESS_COARSE_LOCATION);
            pendingGeoCallback.invoke(pendingGeoOrigin, granted, false);
            pendingGeoCallback = null;
            pendingGeoOrigin = null;
        }
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode != REQ_FILE_CHOOSER || fileCallback == null) return;
        Uri[] result = null;
        if (resultCode == RESULT_OK && data != null) {
            if (data.getClipData() != null) {
                int count = data.getClipData().getItemCount();
                result = new Uri[count];
                for (int i = 0; i < count; i++) result[i] = data.getClipData().getItemAt(i).getUri();
            } else if (data.getData() != null) {
                result = new Uri[]{data.getData()};
            }
        }
        fileCallback.onReceiveValue(result);
        fileCallback = null;
    }

    // ------------------------------------------------------------------ pull to refresh

    interface OnRefreshListener {
        void onRefresh();
    }

    /**
     * Minimal dependency-free pull-to-refresh container. Intercepts a downward
     * drag only when the WebView is already scrolled to the very top.
     */
    static class PullToRefreshLayout extends FrameLayout {
        private final View target;
        private final FrameLayout indicator;
        private final int touchSlop;
        private final int indicatorSize;
        private final int triggerDistance;
        private final int maxDistance;

        private OnRefreshListener listener;
        private boolean enabledPull = true;
        private boolean refreshing = false;
        private boolean dragging = false;
        private boolean canPull = false;
        private float startX;
        private float startY;
        private float pullDistance;

        PullToRefreshLayout(Context context, View target) {
            super(context);
            this.target = target;
            float d = context.getResources().getDisplayMetrics().density;
            touchSlop = ViewConfiguration.get(context).getScaledTouchSlop();
            indicatorSize = Math.round(40 * d);
            triggerDistance = Math.round(80 * d);
            maxDistance = Math.round(120 * d);

            addView(target, new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT));

            indicator = new FrameLayout(context);
            GradientDrawable circle = new GradientDrawable();
            circle.setShape(GradientDrawable.OVAL);
            circle.setColor(Color.WHITE);
            indicator.setBackground(circle);
            indicator.setElevation(6 * d);
            ProgressBar spinner = new ProgressBar(context);
            spinner.setIndeterminateTintList(ColorStateList.valueOf(Color.parseColor("#1A73E8")));
            int pad = Math.round(8 * d);
            LayoutParams spinLp = new LayoutParams(indicatorSize - pad * 2, indicatorSize - pad * 2);
            spinLp.gravity = Gravity.CENTER;
            indicator.addView(spinner, spinLp);
            LayoutParams indLp = new LayoutParams(indicatorSize, indicatorSize);
            indLp.gravity = Gravity.TOP | Gravity.CENTER_HORIZONTAL;
            addView(indicator, indLp);
            resetIndicator(false);
        }

        void setOnRefreshListener(OnRefreshListener l) {
            listener = l;
        }

        void setEnabledPull(boolean enabled) {
            enabledPull = enabled;
            if (!enabled) setRefreshing(false);
        }

        void setRefreshing(boolean value) {
            refreshing = value;
            if (value) {
                indicator.setVisibility(VISIBLE);
                indicator.animate().translationY(triggerDistance * 0.6f).alpha(1f).setDuration(150).start();
            } else {
                resetIndicator(true);
            }
        }

        private void resetIndicator(boolean animate) {
            if (animate) {
                indicator.animate().translationY(-indicatorSize).alpha(0f).setDuration(200)
                        .withEndAction(() -> {
                            if (!refreshing) indicator.setVisibility(INVISIBLE);
                        }).start();
            } else {
                indicator.setTranslationY(-indicatorSize);
                indicator.setAlpha(0f);
                indicator.setVisibility(INVISIBLE);
            }
        }

        @Override
        public void requestDisallowInterceptTouchEvent(boolean disallowIntercept) {
            // WebView requests this while scrolling; we still need to see the
            // events to detect a pull at the top, so the request is ignored.
        }

        @Override
        public boolean onInterceptTouchEvent(MotionEvent ev) {
            if (!enabledPull || refreshing) return false;
            switch (ev.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    startX = ev.getX();
                    startY = ev.getY();
                    dragging = false;
                    canPull = !target.canScrollVertically(-1);
                    break;
                case MotionEvent.ACTION_MOVE:
                    if (!canPull) break;
                    float dy = ev.getY() - startY;
                    float dx = Math.abs(ev.getX() - startX);
                    if (dy > touchSlop * 2 && dy > dx * 2 && !target.canScrollVertically(-1)) {
                        dragging = true;
                        startY = ev.getY();
                        indicator.setVisibility(VISIBLE);
                        return true;
                    }
                    if (dy < -touchSlop || dx > touchSlop * 2) canPull = false;
                    break;
                case MotionEvent.ACTION_UP:
                case MotionEvent.ACTION_CANCEL:
                    dragging = false;
                    break;
                default:
                    break;
            }
            return false;
        }

        @Override
        public boolean onTouchEvent(MotionEvent ev) {
            if (!dragging) return super.onTouchEvent(ev);
            switch (ev.getActionMasked()) {
                case MotionEvent.ACTION_MOVE:
                    pullDistance = Math.max(0, Math.min(maxDistance, (ev.getY() - startY) * 0.5f));
                    indicator.setTranslationY(-indicatorSize + pullDistance);
                    indicator.setAlpha(Math.min(1f, pullDistance / triggerDistance));
                    indicator.setRotation(pullDistance * 2);
                    return true;
                case MotionEvent.ACTION_UP:
                case MotionEvent.ACTION_CANCEL:
                    dragging = false;
                    if (pullDistance >= triggerDistance * 0.75f && ev.getActionMasked() == MotionEvent.ACTION_UP) {
                        setRefreshing(true);
                        if (listener != null) listener.onRefresh();
                    } else {
                        resetIndicator(true);
                    }
                    pullDistance = 0;
                    return true;
                default:
                    return true;
            }
        }
    }
}
