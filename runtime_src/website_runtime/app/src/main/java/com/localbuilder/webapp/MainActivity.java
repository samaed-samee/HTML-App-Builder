package com.localbuilder.webapp;

import android.Manifest;
import android.app.Activity;
import android.app.AlertDialog;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.ContentValues;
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
import android.provider.MediaStore;
import android.util.Log;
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
import android.widget.Toast;
import android.webkit.JavascriptInterface;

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

    /** Logcat tag shared with the Capacitor runtime, so on-device back presses are traceable. */
    private static final String TAG = "LocalAppBuilder";

    /** Window in which a second back press exits while "preserve HTML exit dialog" is on. */
    private static final long BACK_EXIT_WINDOW_MS = 2000L;

    /**
     * Shared DOM probe: finds a visible dialog/modal, including custom markup
     * whose id/class merely contains keywords such as exit, quit, modal or popup.
     * Top-level same-origin iframes are scanned as well.
     */
    private static final String DIALOG_PROBE_JS =
            "  var __sel='dialog[open],[role=\"dialog\"],[role=\"alertdialog\"],[aria-modal=\"true\"],[data-exit-dialog],[data-exit-modal],[id*=\"exit\"],[id*=\"quit\"],[id*=\"modal\"],[id*=\"dialog\"],[id*=\"popup\"],[id*=\"overlay\"],[id*=\"confirm\"],[class*=\"exit\"],[class*=\"quit\"],[class*=\"modal\"],[class*=\"dialog\"],[class*=\"popup\"],[class*=\"overlay\"],[class*=\"backdrop\"],[class*=\"confirm\"]';"
          + "  function __docs(){var out=[document];try{for(var i=0;i<window.frames.length;i++){try{if(window.frames[i].document)out.push(window.frames[i].document);}catch(e){}}}catch(e){}return out;}"
          + "  function __dialogLike(el,doc){"
          + "    if(!el||el.nodeType!==1)return false;"
          + "    var tag=(el.tagName||'').toUpperCase();"
          + "    var role=(el.getAttribute('role')||'').toLowerCase();"
          + "    var ariaModal=(el.getAttribute('aria-modal')||'').toLowerCase()==='true';"
          + "    var win=doc.defaultView||window;"
          + "    var s=win.getComputedStyle(el);"
          + "    if(!s)return false;"
          + "    if(s.display==='none'||s.visibility==='hidden')return false;"
          + "    var r=el.getBoundingClientRect();"
          + "    if(r.width<8||r.height<8)return false;"
          + "    var name=((el.id||'')+' '+(typeof el.className==='string'?el.className:'')).toLowerCase();"
          + "    var parent=el.parentElement;"
          + "    var pname=parent?((parent.id||'')+' '+(typeof parent.className==='string'?parent.className:'')).toLowerCase():'';"
          + "    var tokens=/\\b(show|shown|open|opened|is-open|isopen|is-visible|visible|active-modal|modal-open|modal--open)\\b/;"
          + "    var opening=tokens.test(name)||tokens.test(pname)"
          + "      ||el.hasAttribute('open')||(parent&&parent.hasAttribute&&parent.hasAttribute('open'));"
          + "    if(parseFloat(s.opacity)<0.05){"
          + "      /* Mid fade-in: the app already applied its open-state marker/class, but"
          + "         the fade-in transition has not been painted yet (same JS task). */"
          + "      if(!opening)return false;"
          + "      if(s.pointerEvents==='none')return false;"
          + "    }"
          + "    if(tag==='DIALOG'&&el.hasAttribute('open'))return true;"
          + "    if(role==='dialog'||role==='alertdialog'||ariaModal)return true;"
          + "    if(!/exit|quit|leave|confirm|modal|dialog|popup|overlay|backdrop|sheet|drawer/.test(name+pname))return false;"
          + "    if(s.position==='fixed'||s.position==='absolute')return true;"
          + "    return r.width>=160&&r.height>=60;"
          + "  }"
          + "  function __snapshot(){var out=[];var docs=__docs();for(var d=0;d<docs.length;d++){try{var list=docs[d].querySelectorAll(__sel);for(var i=0;i<list.length;i++){if(__dialogLike(list[i],docs[d]))out.push(list[i]);}}catch(e){}}return out;}"
          + "  function __fire(name){var docs=__docs();for(var d=0;d<docs.length;d++){try{var t=docs[d];var w=t.defaultView||window;var ev;try{ev=new w.CustomEvent(name,{cancelable:true,bubbles:true});}catch(e){ev=t.createEvent('Event');ev.initEvent(name,true,true);}t.dispatchEvent(ev);}catch(e){}}}"
          + "  function __popstate(){try{window.dispatchEvent(new PopStateEvent('popstate',{state:window.history.state}));}catch(e){try{var ev=document.createEvent('PopStateEvent');ev.initPopStateEvent('popstate',false,false,window.history.state);window.dispatchEvent(ev);}catch(_){}}}";

    /**
     * Hands the hardware back gesture to the loaded web application.
     *
     * Triggers every convention a web app may use for its own exit dialog:
     * a global handler (handleHardwareBackButton / onBackButton / ...),
     * the "appexitrequest" and Cordova "backbutton" events, and finally a
     * synthetic "popstate" for history/sentinel based dialogs.
     *
     * Returns:
     *   DIALOG_OPEN   - a web dialog is now visible
     *   DIALOG_CLOSED - the press dismissed an already open web dialog
     *   NOT_HANDLED   - the page ignored the press; native double-press exit applies
     */
    private static final String BACK_EVENT_JS =
            "(function(){"
          + DIALOG_PROBE_JS
          + "  var before=__snapshot();"
          + "  try{"
          + "    var names=['handleHardwareBackButton','onBackButton','handleBackButton','onBackPressed','handleBackPress','onHardwareBackPressed','handleAndroidBackButton'];"
          + "    for(var i=0;i<names.length;i++){var fn=window[names[i]];if(typeof fn==='function'){try{fn.call(window);}catch(e){}break;}}"
          + "  }catch(e){}"
          + "  __fire('appexitrequest');"
          + "  __fire('backbutton');"
          + "  if(__snapshot().length===0||before.length>0){__popstate();}"
          + "  var after=__snapshot();"
          + "  if(after.length>0)return 'DIALOG_OPEN';"
          + "  if(before.length>0)return 'DIALOG_CLOSED';"
          + "  return 'NOT_HANDLED';"
          + "})()";

    /** Returns VISIBLE when the page is already showing a dialog/modal. */
    private static final String DIALOG_VISIBLE_JS =
            "(function(){"
          + DIALOG_PROBE_JS
          + "  return __snapshot().length>0?'VISIBLE':'HIDDEN';"
          + "})()";

    /**
     * Exit bridge injected into every loaded Website page.
     *
     * Mirrors the Capacitor runtime's native_feature_bridge.js: overrides
     * window.close(), provides AndroidBridge/NativeApp exit shims and wires the
     * confirm/cancel buttons of the page's own exit dialog to the native
     * implementation, so "Exit" in the HTML dialog actually closes the app.
     */
    private static final String EXIT_BRIDGE_JS =
            "(function(){"
          + "  if(window.__lbExitBridge)return;"
          + "  window.__lbExitBridge=true;"
          + "  var DIALOG='#app-exit-modal,#exit-dialog,#exit-modal,#leave-confirm-modal,#confirm-exit,#quit-dialog,#exitModal,#exitDialog,#quitModal,#exitConfirm,.exit-modal,.exit-dialog,.confirm-exit,.quit-dialog,[data-exit-dialog],[data-exit-modal]';"
          + "  function dialog(){try{return document.querySelector(DIALOG);}catch(e){return null;}}"
          + "  function visible(el){if(!el)return false;try{var s=window.getComputedStyle(el);if(!s)return false;if(s.display==='none'||s.visibility==='hidden'||parseFloat(s.opacity)<0.05)return false;var r=el.getBoundingClientRect();return r.width>4&&r.height>4;}catch(e){return false;}}"
          + "  function exitApp(){try{if(window.__LocalBuilderNative&&window.__LocalBuilderNative.exitApp)window.__LocalBuilderNative.exitApp();}catch(e){}}"
          + "  function hide(el){if(!el)return;try{if(typeof el.close==='function')el.close();}catch(e){}try{el.classList.add('hidden');el.classList.remove('show','open','is-open');el.style.display='none';el.setAttribute('aria-hidden','true');}catch(e){}}"
          + "  function confirmExit(){exitApp();}"
          + "  function cancelExit(){hide(dialog());try{document.dispatchEvent(new CustomEvent('appexitcancelled',{bubbles:true}));}catch(e){}}"
          + "  window.confirmExitApp=confirmExit;"
          + "  window.cancelExitApp=cancelExit;"
          + "  try{window.close=function(){confirmExit();};}catch(e){}"
          + "  try{"
          + "    if(!window.AndroidBridge)window.AndroidBridge={};"
          + "    if(typeof window.AndroidBridge.confirmExit!=='function')window.AndroidBridge.confirmExit=confirmExit;"
          + "    if(typeof window.AndroidBridge.exitApp!=='function')window.AndroidBridge.exitApp=confirmExit;"
          + "    if(typeof window.AndroidBridge.cancelExit!=='function')window.AndroidBridge.cancelExit=cancelExit;"
          + "    window.AndroidBridge.onHtmlExitHandshakeStarted=function(){};"
          + "  }catch(e){}"
          + "  try{window.NativeApp=window.NativeApp||{};window.NativeApp.confirmExit=confirmExit;window.NativeApp.exitApp=confirmExit;}catch(e){}"
          + "  document.addEventListener('appexitconfirm',confirmExit);"
          + "  document.addEventListener('appexitcancel',cancelExit);"
          + "  document.addEventListener('click',function(e){"
          + "    try{"
          + "      var t=e.target;"
          + "      while(t&&t!==document.body){"
          + "        if(t.id==='source-camera-btn'||t.id==='camera-capture-input'||(t.getAttribute&&t.hasAttribute('capture'))){"
          + "          try{if(window.__LocalBuilderNative&&window.__LocalBuilderNative.setCaptureMode)window.__LocalBuilderNative.setCaptureMode();}catch(_){}"
          + "          break;"
          + "        }"
          + "        t=t.parentElement;"
          + "      }"
          + "    }catch(err){}"
          + "  },true);"
          + "  document.addEventListener('click',function(e){"
          + "    try{"
          + "      var t=e.target;if(!t||!t.closest)return;"
          + "      var btn=t.closest('button,a,[role=\"button\"],input[type=\"button\"],input[type=\"submit\"]');"
          + "      if(!btn||!btn.closest)return;"
          + "      var dlg=btn.closest(DIALOG);"
          + "      if(!dlg||!visible(dlg))return;"
          + "      var sig=((btn.id||'')+' '+(typeof btn.className==='string'?btn.className:'')+' '+(btn.getAttribute('data-action')||'')+' '+(btn.getAttribute('aria-label')||'')+' '+(btn.textContent||'')).toLowerCase();"
          + "      if(/exit|quit|leave app|close app/.test(sig)){confirmExit();return;}"
          + "      if(/confirm|yes|ok/.test(sig)&&!(/cancel|stay|no|back/.test(sig))){confirmExit();}"
          + "    }catch(err){}"
          + "  },false);"
          + "})()";

    /**
     * Material 3 exit confirmation overlay for Website projects.
     * Pixel-identical to the dialog injected for File/ZIP (Capacitor) projects,
     * so both runtimes present the same exit confirmation.
     */
    private static final String M3_EXIT_DIALOG_JS =
            "(function(){"
          + "  if(window.__lbM3Ready)return 'OK';"
          + "  window.__lbM3Ready=true;"
          + "  var ID='__lb_m3_exit_dialog__';"
          + "  function existing(){try{return document.getElementById(ID);}catch(e){return null;}}"
          + "  function hide(){var o=existing();if(!o)return false;try{o.style.opacity='0';var c=o.firstChild;if(c)c.style.transform='scale(0.9)';}catch(e){}setTimeout(function(){try{if(o.parentNode)o.parentNode.removeChild(o);}catch(e){}},220);return true;}"
          + "  window.__lbM3Hide=hide;"
          + "  window.__lbM3Visible=function(){return !!existing();};"
          + "  window.__lbM3Show=function(){"
          + "    if(existing())return 'OK';"
          + "    var dark=false;try{dark=!!(window.matchMedia&&window.matchMedia('(prefers-color-scheme: dark)').matches);}catch(e){}"
          + "    var surface=dark?'#1e293b':'#ffffff';"
          + "    var text=dark?'#f8fafc':'#0f172a';"
          + "    var sub=dark?'#94a3b8':'#64748b';"
          + "    var border=dark?'rgba(255,255,255,0.1)':'rgba(0,0,0,0.08)';"
          + "    var iconBg=dark?'rgba(239,68,68,0.18)':'#fee2e2';"
          + "    var iconFg=dark?'#f87171':'#dc2626';"
          + "    var cancelBg=dark?'rgba(255,255,255,0.08)':'#f1f5f9';"
          + "    var cancelFg=dark?'#e2e8f0':'#334155';"
          + "    var exitBg=dark?'#ef4444':'#dc2626';"
          + "    var exitFg='#ffffff';"
          + "    var overlay=document.createElement('div');"
          + "    overlay.id=ID;"
          + "    overlay.style.cssText='position:fixed;inset:0;z-index:2147483647;background:rgba(0,0,0,0.62);-webkit-backdrop-filter:blur(8px);backdrop-filter:blur(8px);display:flex;align-items:center;justify-content:center;padding:24px;opacity:0;transition:opacity 0.2s cubic-bezier(0,0,0.2,1);font-family:system-ui,-apple-system,Roboto,Arial,sans-serif;box-sizing:border-box;';"
          + "    var card=document.createElement('div');"
          + "    card.style.cssText='background:'+surface+';color:'+text+';width:100%;max-width:330px;border-radius:28px;padding:24px;box-shadow:0 25px 50px -12px rgba(0,0,0,0.5),0 0 0 1px '+border+';text-align:center;transform:scale(0.9);transition:transform 0.24s cubic-bezier(0.1,0.9,0.2,1);box-sizing:border-box;';"
          + "    card.innerHTML='<div style=\"width:56px;height:56px;border-radius:28px;background:'+iconBg+';color:'+iconFg+';display:inline-flex;align-items:center;justify-content:center;margin-bottom:16px;\"><svg width=\"26\" height=\"26\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2.2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><path d=\"M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4\"></path><polyline points=\"16 17 21 12 16 7\"></polyline><line x1=\"21\" y1=\"12\" x2=\"9\" y2=\"12\"></line></svg></div><h3 style=\"margin:0 0 8px 0;font-size:20px;font-weight:700;letter-spacing:-0.3px;color:'+text+';line-height:1.3;\">Exit Application?</h3><p style=\"margin:0 0 24px 0;font-size:14px;color:'+sub+';line-height:1.45;\">Are you sure you want to exit?</p><div style=\"display:flex;gap:12px;\"><button id=\"__lb_m3_cancel__\" style=\"flex:1;padding:12px 16px;border-radius:24px;background:'+cancelBg+';color:'+cancelFg+';border:none;font-size:14.5px;font-weight:600;cursor:pointer;outline:none;-webkit-tap-highlight-color:transparent;\">Cancel</button><button id=\"__lb_m3_confirm__\" style=\"flex:1;padding:12px 16px;border-radius:24px;background:'+exitBg+';color:'+exitFg+';border:none;font-size:14.5px;font-weight:600;cursor:pointer;box-shadow:0 4px 14px rgba(220,38,38,0.35);outline:none;-webkit-tap-highlight-color:transparent;\">Exit</button></div>';"
          + "    overlay.appendChild(card);"
          + "    try{if(document.body)document.body.appendChild(overlay);else(document.documentElement||document).appendChild(overlay);}catch(e){return 'ERROR';}"
          + "    try{if(typeof navigator.vibrate==='function')navigator.vibrate(25);}catch(e){}"
          + "    try{requestAnimationFrame(function(){overlay.style.opacity='1';card.style.transform='scale(1)';});}catch(e){overlay.style.opacity='1';card.style.transform='scale(1)';}"
          + "    var c=document.getElementById('__lb_m3_cancel__');"
          + "    var k=document.getElementById('__lb_m3_confirm__');"
          + "    if(c)c.onclick=function(e){if(e)e.stopPropagation();hide();};"
          + "    if(k)k.onclick=function(e){if(e)e.stopPropagation();hide();try{if(window.__LocalBuilderNative&&window.__LocalBuilderNative.exitApp)window.__LocalBuilderNative.exitApp();}catch(err){}};"
          + "    overlay.onclick=function(e){if(e&&e.target===overlay)hide();};"
          + "    return 'OK';"
          + "  };"
          + "  return 'OK';"
          + "})()";

    private static final String M3_VISIBLE_JS =
            "(function(){try{return window.__lbM3Visible&&window.__lbM3Visible()?'OPEN':'CLOSED';}catch(e){return 'CLOSED';}})()";

    private static final String M3_HIDE_JS =
            "(function(){try{if(window.__lbM3Hide)window.__lbM3Hide();}catch(e){}})()";

    private static final String M3_SHOW_JS =
            M3_EXIT_DIALOG_JS
          + ";(function(){try{return window.__lbM3Show?window.__lbM3Show():'MISSING';}catch(e){return 'ERROR';}})()";

    private static final int REQ_STARTUP_PERMS = 100;
    private static final int REQ_WEB_PERMS = 101;
    private static final int REQ_GEO_PERMS = 102;
    private static final int REQ_FILE_CHOOSER = 103;
    private static final int REQ_CAMERA_CAPTURE_PERM = 104;

    private JSONObject config = new JSONObject();
    private boolean pullToRefreshEnabled = true;
    private boolean loadingBarEnabled = true;
    private boolean offlineCacheEnabled = true;
    private boolean historyNavigation = true;
    private boolean nativeExitDialog = false;
    private boolean preserveHtmlExitDialog = true;
    // Security & privacy toggles — the builder defaults both to OFF.
    private boolean thirdPartyCookies = false;
    private boolean mixedContentAllowed = false;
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

    private long backPressedTime = 0L;

    private PermissionRequest pendingWebPermission;
    private String[] pendingWebResources;
    private GeolocationPermissions.Callback pendingGeoCallback;
    private String pendingGeoOrigin;
    private ValueCallback<Uri[]> fileCallback;
    private Uri cameraCaptureUri;
    private boolean pendingCameraCaptureVideo = false;
    private WebChromeClient.FileChooserParams pendingFileChooserParams;
    private volatile long explicitCaptureTimestamp = 0L;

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
        if (nativeExitDialog && webView != null) {
            final WebView view = webView;
            view.evaluateJavascript(M3_VISIBLE_JS, value -> {
                if (value != null && value.contains("OPEN")) {
                    view.evaluateJavascript(M3_HIDE_JS, null);
                } else {
                    handleBackNavigation();
                }
            });
            return;
        }
        handleBackNavigation();
    }

    private void handleBackNavigation() {
        final WebView view = webView;
        if (view == null) {
            super.onBackPressed();
            return;
        }
        if (preserveHtmlExitDialog) {
            // The page owns the back gesture: ask it before touching the native
            // history stack. Chromium silently skips same-document history entries
            // created without a user gesture (e.g. a pushState sentinel on load),
            // so goBack() can consume the press without any visible effect and the
            // page's own exit dialog would never appear.
            handleHtmlExitBack();
            return;
        }
        if (historyNavigation && view.canGoBack()) {
            view.goBack();
            return;
        }
        if (nativeExitDialog) {
            showExitConfirmation();
            return;
        }
        super.onBackPressed();
    }

    /** Injects and opens the Material 3 exit overlay; falls back to the native dialog. */
    private void showExitConfirmation() {
        final WebView view = webView;
        if (view == null) {
            showNativeExitDialog();
            return;
        }
        view.evaluateJavascript(M3_SHOW_JS,
                value -> {
                    if (value == null || !value.contains("OK")) showNativeExitDialog();
                });
    }

    private void showNativeExitDialog() {
        new AlertDialog.Builder(this)
                .setTitle("Exit Application")
                .setMessage("Are you sure you want to exit?")
                .setPositiveButton("Exit", (d, w) -> finish())
                .setNegativeButton("Cancel", null)
                .setCancelable(true)
                .show();
    }

    /** Called from the injected exit bridge (background JavaBridge thread). */
    public class ExitBridge {
        @JavascriptInterface
        public void exitApp() {
            runOnUiThread(() -> finish());
        }

        @JavascriptInterface
        public void setCaptureMode() {
            explicitCaptureTimestamp = System.currentTimeMillis();
        }
    }

    /**
     * Gives the web application a chance to show its own exit dialog. If nothing
     * happens, real WebView history navigation runs (when enabled); otherwise the
     * first press arms a short window and the second one exits so the user is never
     * trapped on a page without an exit handler. An open web dialog is always
     * respected: the press closes it instead of quitting.
     */
    private void handleHtmlExitBack() {
        final WebView view = webView;
        if (view == null) return;

        view.evaluateJavascript(DIALOG_VISIBLE_JS, visible -> {
            if (webView != view) return;
            if (visible != null && visible.contains("VISIBLE")) {
                // A dialog is already open: this press dismisses it, never quits.
                Log.d(TAG, "Back: page dialog already open, dispatching back events to close it.");
                backPressedTime = 0L;
                view.evaluateJavascript(BACK_EVENT_JS, null);
                return;
            }
            final boolean secondPress = backPressedTime != 0L
                    && System.currentTimeMillis() - backPressedTime <= BACK_EXIT_WINDOW_MS;
            // Let the page's own back handler / exit dialog answer this press first.
            view.evaluateJavascript(BACK_EVENT_JS, value -> {
                if (webView != view) return;
                Log.d(TAG, "Back: page back event result " + value);
                if (value != null && (value.contains("DIALOG_OPEN") || value.contains("DIALOG_CLOSED"))) {
                    backPressedTime = 0L;
                    return;
                }
                // The page ignored the press: real history navigation still wins.
                if (historyNavigation && view.canGoBack()) {
                    Log.d(TAG, "Back: page ignored the press, navigating WebView history.");
                    backPressedTime = 0L;
                    view.goBack();
                    return;
                }
                if (secondPress) {
                    backPressedTime = 0L;
                    if (nativeExitDialog) {
                        showExitConfirmation();
                    } else {
                        Log.d(TAG, "Back: second press with no page dialog, closing app.");
                        finish();
                    }
                    return;
                }
                // Some frameworks render dialogs asynchronously; re-check shortly after.
                final long stamp = System.currentTimeMillis();
                backPressedTime = stamp;
                view.postDelayed(() -> {
                    if (webView != view || backPressedTime != stamp) return;
                    view.evaluateJavascript(DIALOG_VISIBLE_JS, later -> {
                        if (webView != view || backPressedTime != stamp) return;
                        if (later != null && later.contains("VISIBLE")) {
                            backPressedTime = 0L;
                        } else if (nativeExitDialog) {
                            backPressedTime = 0L;
                            showExitConfirmation();
                        } else {
                            Log.d(TAG, "Back: no page dialog, arming exit confirmation.");
                            Toast.makeText(MainActivity.this,
                                    "Press back again to exit", Toast.LENGTH_SHORT).show();
                        }
                    });
                }, 450L);
            });
        });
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
        preserveHtmlExitDialog = config.optBoolean("preserveHtmlExitDialog", true);
        // Security & privacy: the builder injects both keys; missing keys stay
        // OFF (safe default).
        thirdPartyCookies = config.optBoolean("thirdPartyCookies", false);
        mixedContentAllowed = config.optBoolean("allowMixedContent", false);
        // Invariant: preserve and material may never both be on. Both off is valid.
        nativeExitDialog = config.optBoolean("useNativeExitDialog", false) && !preserveHtmlExitDialog;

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
        webView.addJavascriptInterface(new ExitBridge(), "__LocalBuilderNative");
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
        // Mixed content: OFF unless the user enabled HTTP video links. Even
        // then Chromium still blocks mixed ACTIVE content (scripts) — only
        // optionally-blockable media/audio/video pass.
        s.setMixedContentMode(mixedContentAllowed
                ? WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
                : WebSettings.MIXED_CONTENT_NEVER_ALLOW);

        CookieManager cookies = CookieManager.getInstance();
        cookies.setAcceptCookie(true);
        // Third-party cookies stay OFF unless the user enables them (iframe
        // embeds like YouTube then keep their own cookies).
        cookies.setAcceptThirdPartyCookies(webView, thirdPartyCookies);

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
        // Path-traversal guard: only plain relative asset names pass. Reject
        // '..', any backslash, NUL bytes and absolute prefixes outright.
        if (assetPath.isEmpty()
                || assetPath.contains("..")
                || assetPath.indexOf('\\') >= 0
                || assetPath.indexOf(0) >= 0
                || assetPath.startsWith("/")) {
            return notFoundResponse();
        }
        try {
            InputStream in = getAssets().open(assetPath);
            String mime = guessMime(assetPath);
            // No Access-Control-Allow-Origin header: assets are same-origin
            // with the virtual host, and a wildcard ACAO would let any website
            // read them through a CORS request.
            return new WebResourceResponse(mime, "UTF-8", in);
        } catch (Exception e) {
            return notFoundResponse();
        }
    }

    private static WebResourceResponse notFoundResponse() {
        return new WebResourceResponse("text/plain", "UTF-8", 404, "Not Found",
                new HashMap<>(), new java.io.ByteArrayInputStream(new byte[0]));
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
            backPressedTime = 0L;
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
            // Wire the page's own exit dialog buttons to the native exit action.
            view.evaluateJavascript(EXIT_BRIDGE_JS, null);
            view.evaluateJavascript(M3_EXIT_DIALOG_JS, null);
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
            cancelPendingFileChooser();
            fileCallback = callback;

            boolean explicitCapture = (System.currentTimeMillis() - explicitCaptureTimestamp) <= 2500L;
            explicitCaptureTimestamp = 0L;
            boolean captureRequested = (params != null && params.isCaptureEnabled()) || explicitCapture;

            boolean wantsVideo = false;
            boolean wantsImage = false;
            boolean isWildcard = params == null || params.getAcceptTypes() == null || params.getAcceptTypes().length == 0;
            if (params != null && params.getAcceptTypes() != null) {
                for (String type : params.getAcceptTypes()) {
                    if (type == null) continue;
                    String lower = type.trim().toLowerCase();
                    if (lower.isEmpty() || "*/*".equals(lower)) {
                        isWildcard = true;
                    } else if (lower.contains("video/") || ".mp4".equals(lower) || ".mov".equals(lower) || ".webm".equals(lower)) {
                        wantsVideo = true;
                    } else if (lower.contains("image/") || ".jpg".equals(lower) || ".jpeg".equals(lower) || ".png".equals(lower) || ".webp".equals(lower)) {
                        wantsImage = true;
                    }
                }
            }
            boolean isVideoCapture = wantsVideo && !wantsImage;

            if (captureRequested) {
                if (declaredPermissions().contains(Manifest.permission.CAMERA)
                        && !hasPermission(Manifest.permission.CAMERA)) {
                    pendingCameraCaptureVideo = isVideoCapture;
                    pendingFileChooserParams = params;
                    requestPermissions(new String[]{Manifest.permission.CAMERA}, REQ_CAMERA_CAPTURE_PERM);
                    return true;
                }
                if (launchCameraCapture(isVideoCapture)) {
                    return true;
                }
            }

            return launchFilePicker(params, wantsImage || isWildcard);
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
        } else if (requestCode == REQ_CAMERA_CAPTURE_PERM && fileCallback != null) {
            WebChromeClient.FileChooserParams params = pendingFileChooserParams;
            boolean isVideo = pendingCameraCaptureVideo;
            pendingFileChooserParams = null;
            pendingCameraCaptureVideo = false;
            boolean launched = hasPermission(Manifest.permission.CAMERA) && launchCameraCapture(isVideo);
            if (!launched && !launchFilePicker(params, false)) {
                cancelPendingFileChooser();
            }
        }
    }

    private void cancelPendingFileChooser() {
        deleteUnusedCameraUri(null);
        if (fileCallback != null) {
            fileCallback.onReceiveValue(null);
            fileCallback = null;
        }
        pendingFileChooserParams = null;
        pendingCameraCaptureVideo = false;
    }

    private void deleteUnusedCameraUri(Uri usedUri) {
        if (cameraCaptureUri != null && !cameraCaptureUri.equals(usedUri)) {
            try {
                getContentResolver().delete(cameraCaptureUri, null, null);
            } catch (Exception ignored) {
            }
        }
        cameraCaptureUri = null;
    }

    private Intent buildCameraCaptureIntent(boolean isVideo) {
        Intent captureIntent = new Intent(isVideo ? MediaStore.ACTION_VIDEO_CAPTURE : MediaStore.ACTION_IMAGE_CAPTURE);
        deleteUnusedCameraUri(null);
        try {
            ContentValues values = new ContentValues();
            long now = System.currentTimeMillis();
            if (isVideo) {
                values.put(MediaStore.Video.Media.DISPLAY_NAME, "VID_" + now + ".mp4");
                values.put(MediaStore.Video.Media.MIME_TYPE, "video/mp4");
                cameraCaptureUri = getContentResolver().insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values);
            } else {
                values.put(MediaStore.Images.Media.DISPLAY_NAME, "IMG_" + now + ".jpg");
                values.put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg");
                cameraCaptureUri = getContentResolver().insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values);
            }
            if (cameraCaptureUri != null) {
                captureIntent.putExtra(MediaStore.EXTRA_OUTPUT, cameraCaptureUri);
                captureIntent.addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION | Intent.FLAG_GRANT_READ_URI_PERMISSION);
                if (Build.VERSION.SDK_INT >= 16) {
                    captureIntent.setClipData(ClipData.newRawUri("", cameraCaptureUri));
                }
            }
        } catch (Exception ignored) {
            cameraCaptureUri = null;
        }
        return captureIntent;
    }

    private boolean launchCameraCapture(boolean isVideo) {
        try {
            Intent captureIntent = buildCameraCaptureIntent(isVideo);
            if (captureIntent.resolveActivity(getPackageManager()) != null) {
                startActivityForResult(captureIntent, REQ_FILE_CHOOSER);
                return true;
            }
            deleteUnusedCameraUri(null);
            return false;
        } catch (Exception e) {
            deleteUnusedCameraUri(null);
            return false;
        }
    }

    private boolean launchFilePicker(WebChromeClient.FileChooserParams params, boolean includeCameraOption) {
        try {
            Intent contentIntent = params != null
                    ? params.createIntent()
                    : new Intent(Intent.ACTION_GET_CONTENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*");
            if (params != null && params.getMode() == WebChromeClient.FileChooserParams.MODE_OPEN_MULTIPLE) {
                contentIntent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
            }

            Intent targetIntent = contentIntent;
            if (includeCameraOption
                    && (!declaredPermissions().contains(Manifest.permission.CAMERA)
                    || hasPermission(Manifest.permission.CAMERA))) {
                Intent captureIntent = buildCameraCaptureIntent(false);
                if (captureIntent.resolveActivity(getPackageManager()) != null) {
                    Intent chooser = Intent.createChooser(contentIntent, "Select or Capture");
                    chooser.putExtra(Intent.EXTRA_INITIAL_INTENTS, new Intent[]{captureIntent});
                    targetIntent = chooser;
                } else {
                    deleteUnusedCameraUri(null);
                }
            }
            startActivityForResult(targetIntent, REQ_FILE_CHOOSER);
            return true;
        } catch (Exception e) {
            deleteUnusedCameraUri(null);
            fileCallback = null;
            return false;
        }
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode != REQ_FILE_CHOOSER || fileCallback == null) return;
        Uri[] result = null;
        Uri usedCameraUri = null;
        if (resultCode == RESULT_OK) {
            if (data != null && data.getClipData() != null) {
                int count = data.getClipData().getItemCount();
                result = new Uri[count];
                for (int i = 0; i < count; i++) result[i] = data.getClipData().getItemAt(i).getUri();
            } else if (data != null && data.getData() != null) {
                usedCameraUri = data.getData();
                result = new Uri[]{usedCameraUri};
            } else if (cameraCaptureUri != null) {
                usedCameraUri = cameraCaptureUri;
                result = new Uri[]{usedCameraUri};
            } else if (data != null && data.getExtras() != null && data.getExtras().get("data") instanceof Bitmap) {
                try {
                    Bitmap bmp = (Bitmap) data.getExtras().get("data");
                    ContentValues values = new ContentValues();
                    values.put(MediaStore.Images.Media.DISPLAY_NAME, "IMG_" + System.currentTimeMillis() + ".jpg");
                    values.put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg");
                    Uri inserted = getContentResolver().insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values);
                    if (inserted != null) {
                        try (java.io.OutputStream os = getContentResolver().openOutputStream(inserted)) {
                            if (os != null) bmp.compress(Bitmap.CompressFormat.JPEG, 95, os);
                        }
                        result = new Uri[]{inserted};
                    }
                } catch (Exception ignored) {
                }
            }
        }
        deleteUnusedCameraUri(usedCameraUri);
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
