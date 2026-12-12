package com.localbuilder.webapp;

import android.Manifest;
import android.app.Activity;
import android.app.AlertDialog;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.ClipboardManager;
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
import android.media.AudioManager;
import android.net.ConnectivityManager;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.provider.MediaStore;
import android.provider.Settings;
import android.util.Base64;
import android.util.Log;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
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
import androidx.webkit.WebViewCompat;
import androidx.webkit.WebViewFeature;

import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.URLConnection;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;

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

    private static final String NOTIFICATION_CHANNEL_ID = "local_app_notifications";
    private static final String NOTIFICATION_CHANNEL_NAME = "App Notifications";

    /**
     * Document-start Web Notification & ServiceWorker.showNotification polyfill.
     * Ensures 'Notification' in window, Notification.permission, Notification.requestPermission(),
     * new Notification(), and registration.showNotification() work in WebView on both
     * remote Website URLs and local HTML/ZIP pages, backed by Android NotificationManager.
     */
    private static final String NOTIFICATION_BRIDGE_JS =
            "(function(){"
          + "  if(window.__lbNotificationBridgeInstalled)return;"
          + "  window.__lbNotificationBridgeInstalled=true;"
          + "  window.NativeApp=window.NativeApp||{};"
          + "  window.NativeApp.permissionCallbacks=window.NativeApp.permissionCallbacks||[];"
          + "  var _prevOnPerm=window.NativeApp.onPermissionChanged;"
          + "  window.NativeApp.onPermissionChanged=function(){"
          + "    if(typeof _prevOnPerm==='function'){try{_prevOnPerm();}catch(_){}}"
          + "    var cbs=window.NativeApp.permissionCallbacks.slice();"
          + "    window.NativeApp.permissionCallbacks=[];"
          + "    for(var i=0;i<cbs.length;i++){try{cbs[i]();}catch(_){}}"
          + "    try{document.dispatchEvent(new CustomEvent('permissionsupdated',{bubbles:true}));}catch(_){}"
          + "  };"
          + "  var explicitlyDenied=false;"
          + "  function isGranted(){"
          + "    try{if(window.AndroidBridge&&typeof window.AndroidBridge.isPermissionGranted==='function')return !!window.AndroidBridge.isPermissionGranted('notifications');}catch(_){}"
          + "    return true;"
          + "  }"
          + "  function permState(){"
          + "    if(isGranted()){explicitlyDenied=false;return 'granted';}"
          + "    return explicitlyDenied?'denied':'default';"
          + "  }"
          + "  function requestPerm(){"
          + "    if(isGranted()){explicitlyDenied=false;return Promise.resolve('granted');}"
          + "    return new Promise(function(resolve){"
          + "      var settled=false,tid;"
          + "      function done(){"
          + "        if(settled)return;settled=true;clearTimeout(tid);"
          + "        document.removeEventListener('permissionsupdated',done);"
          + "        var ok=isGranted();explicitlyDenied=!ok;resolve(ok?'granted':'denied');"
          + "      }"
          + "      tid=setTimeout(done,8000);"
          + "      window.NativeApp.permissionCallbacks.push(done);"
          + "      document.addEventListener('permissionsupdated',done,{once:true});"
          + "      try{"
          + "        if(window.AndroidBridge&&typeof window.AndroidBridge.requestFeaturePermission==='function'){window.AndroidBridge.requestFeaturePermission('notifications');}"
          + "        else{done();}"
          + "      }catch(_){done();}"
          + "    });"
          + "  }"
          + "  var active=new Map();"
          + "  function NativeNotification(title,options){"
          + "    var o=(options&&typeof options==='object')?options:{};"
          + "    this.title=(title===undefined||title===null)?'':String(title);"
          + "    this.body=o.body!=null?String(o.body):'';"
          + "    this.icon=o.icon!=null?String(o.icon):'';"
          + "    this.tag=o.tag!=null?String(o.tag):'';"
          + "    this.data=o.data!==undefined?o.data:null;"
          + "    this.silent=Boolean(o.silent);"
          + "    this.requireInteraction=Boolean(o.requireInteraction);"
          + "    this.onclick=null;this.onshow=null;this.onclose=null;this.onerror=null;"
          + "    this._listeners={};"
          + "    if(this.tag)active.set(this.tag,this);"
          + "    try{if(typeof window.__lbMarkNotifEngaged==='function')window.__lbMarkNotifEngaged();}catch(_){}"
          + "    try{if(window.AndroidBridge&&typeof window.AndroidBridge.showNotification==='function'){window.AndroidBridge.showNotification(this.title,this.body,this.tag,this.icon);}}catch(_){}"
          + "    var self=this;"
          + "    setTimeout(function(){self.dispatchEvent(new Event('show'));if(typeof self.onshow==='function')try{self.onshow(new Event('show'));}catch(_){}},30);"
          + "  }"
          + "  NativeNotification.prototype.addEventListener=function(t,fn){if(!this._listeners[t])this._listeners[t]=[];this._listeners[t].push(fn);};"
          + "  NativeNotification.prototype.removeEventListener=function(t,fn){var l=this._listeners[t];if(!l)return;var i=l.indexOf(fn);if(i>=0)l.splice(i,1);};"
          + "  NativeNotification.prototype.dispatchEvent=function(ev){var l=this._listeners[ev.type];if(l)for(var i=0;i<l.length;i++){try{l[i].call(this,ev);}catch(_){}}return true;};"
          + "  NativeNotification.prototype.close=function(){"
          + "    if(this.tag){active.delete(this.tag);try{if(window.AndroidBridge&&typeof window.AndroidBridge.cancelNotification==='function')window.AndroidBridge.cancelNotification(this.tag);}catch(_){}}"
          + "    var ev=new Event('close');this.dispatchEvent(ev);if(typeof this.onclose==='function')try{this.onclose(ev);}catch(_){}"
          + "  };"
          + "  Object.defineProperty(NativeNotification,'permission',{get:permState});"
          + "  Object.defineProperty(NativeNotification,'maxActions',{get:function(){return 2;}});"
          + "  NativeNotification.requestPermission=function(cb){"
          + "    var p=requestPerm();"
          + "    if(typeof cb==='function')p.then(function(s){try{cb(s);}catch(_){}});"
          + "    return p;"
          + "  };"
          + "  try{Object.defineProperty(window,'Notification',{configurable:true,writable:true,value:NativeNotification});}catch(_){window.Notification=NativeNotification;}"
          + "  window.__lbDispatchNotificationClick=function(tag){try{var n=tag?active.get(String(tag)):null;if(n){var ev=new Event('click');n.dispatchEvent(ev);if(typeof n.onclick==='function')n.onclick(ev);}}catch(_){}};"
          + "  window.NativeApp.showNotification=function(title,opts){var o=(typeof opts==='string')?{body:opts}:(opts||{});return new window.Notification(title,o);};"
          + "  window.__lbAppInBackground=false;"
          + "  try{"
          + "    var _hd=Object.getOwnPropertyDescriptor(Document.prototype,'hidden')||Object.getOwnPropertyDescriptor(document,'hidden');"
          + "    var _vd=Object.getOwnPropertyDescriptor(Document.prototype,'visibilityState')||Object.getOwnPropertyDescriptor(document,'visibilityState');"
          + "    Object.defineProperty(document,'hidden',{configurable:true,get:function(){return !!window.__lbAppInBackground||Boolean(_hd&&_hd.get?_hd.get.call(document):false);}});"
          + "    Object.defineProperty(document,'visibilityState',{configurable:true,get:function(){return (window.__lbAppInBackground||(_vd&&_vd.get&&_vd.get.call(document)==='hidden'))?'hidden':'visible';}});"
          + "  }catch(_){}"
          + "  window.__lbSetAppBackground=function(bg){"
          + "    var b=!!bg,changed=(window.__lbAppInBackground!==b);"
          + "    window.__lbAppInBackground=b;"
          + "    try{document.dispatchEvent(new CustomEvent('lbvisibilitychange',{detail:{hidden:b}}));}catch(_){}"
          + "    if(changed){try{document.dispatchEvent(new Event('visibilitychange'));}catch(_){}}"
          + "  };"
          + "  window.NativeApp.isAppInBackground=function(){try{if(window.AndroidBridge&&typeof window.AndroidBridge.isAppInBackground==='function')return !!window.AndroidBridge.isAppInBackground();}catch(_){}return !!window.__lbAppInBackground;};"
          + "  window.NativeApp.setBackgroundKeepAlive=function(on){try{if(window.AndroidBridge&&typeof window.AndroidBridge.setBackgroundKeepAlive==='function')window.AndroidBridge.setBackgroundKeepAlive(!!on);}catch(_){}};"
          + "  try{if(!window.__lbRealtimeWrapped){"
          + "    window.__lbRealtimeWrapped=true;"
          + "    var openRt=0,dropTimer=null,notifEngaged=false;"
          + "    function syncAutoKA(){try{if(window.AndroidBridge&&typeof window.AndroidBridge.setAutoKeepAlive==='function')window.AndroidBridge.setAutoKeepAlive(openRt>0||notifEngaged);}catch(_){}}"
          + "    function bumpRt(){openRt++;if(dropTimer){clearTimeout(dropTimer);dropTimer=null;}syncAutoKA();}"
          + "    function dropRt(){openRt=Math.max(0,openRt-1);if(openRt===0){if(dropTimer)clearTimeout(dropTimer);dropTimer=setTimeout(syncAutoKA,4000);}}"
          + "    window.__lbMarkNotifEngaged=function(){notifEngaged=true;syncAutoKA();};"
          + "    if(typeof window.WebSocket==='function'){"
          + "      var OrigWS=window.WebSocket;"
          + "      function WrappedWS(u,p){"
          + "        var ws=p!==undefined?new OrigWS(u,p):new OrigWS(u),counted=false;"
          + "        ws.addEventListener('open',function(){if(!counted){counted=true;bumpRt();}});"
          + "        function dec(){if(counted){counted=false;dropRt();}}"
          + "        ws.addEventListener('close',dec);ws.addEventListener('error',dec);"
          + "        return ws;"
          + "      }"
          + "      WrappedWS.prototype=OrigWS.prototype;"
          + "      WrappedWS.CONNECTING=OrigWS.CONNECTING;WrappedWS.OPEN=OrigWS.OPEN;WrappedWS.CLOSING=OrigWS.CLOSING;WrappedWS.CLOSED=OrigWS.CLOSED;"
          + "      window.WebSocket=WrappedWS;"
          + "    }"
          + "    if(typeof window.EventSource==='function'){"
          + "      var OrigES=window.EventSource;"
          + "      function WrappedES(u,o){"
          + "        var es=o!==undefined?new OrigES(u,o):new OrigES(u),counted=false;"
          + "        es.addEventListener('open',function(){if(!counted){counted=true;bumpRt();}});"
          + "        es.addEventListener('error',function(){if(counted&&es.readyState===OrigES.CLOSED){counted=false;dropRt();}});"
          + "        var _origClose=es.close.bind(es);"
          + "        es.close=function(){if(counted){counted=false;dropRt();}return _origClose();};"
          + "        return es;"
          + "      }"
          + "      WrappedES.prototype=OrigES.prototype;"
          + "      WrappedES.CONNECTING=OrigES.CONNECTING;WrappedES.OPEN=OrigES.OPEN;WrappedES.CLOSED=OrigES.CLOSED;"
          + "      window.EventSource=WrappedES;"
          + "    }"
          + "  }}catch(_){}"
          + "  try{if(!window.AndroidBridge)window.AndroidBridge={};window.AndroidBridge.showNotification=window.AndroidBridge.showNotification||function(){};}catch(_){}"
          + "  function makeReg(scope){"
          + "    var r={scope:scope||(window.location.origin+'/'),active:{state:'activated'},installing:null,waiting:null,"
          + "      update:function(){return Promise.resolve(r);},unregister:function(){return Promise.resolve(true);},"
          + "      addEventListener:function(){},removeEventListener:function(){},"
          + "      getNotifications:function(){return Promise.resolve(Array.from(active.values()));},"
          + "      showNotification:function(t,o){try{new window.Notification(t,o||{});return Promise.resolve();}catch(e){return Promise.reject(e);}},"
          + "      pushManager:{permissionState:function(){return Promise.resolve(permState());},getSubscription:function(){return Promise.resolve(null);},subscribe:function(){return requestPerm().then(function(){return null;});}}"
          + "    };return r;"
          + "  }"
          + "  try{if(typeof window.ServiceWorkerRegistration!=='undefined'&&window.ServiceWorkerRegistration.prototype){window.ServiceWorkerRegistration.prototype.showNotification=function(t,o){try{new window.Notification(t,o||{});return Promise.resolve();}catch(e){return Promise.reject(e);}};}}catch(_){}"
          + "  try{"
          + "    if(!('serviceWorker' in navigator)){"
          + "      var fb=makeReg();"
          + "      Object.defineProperty(navigator,'serviceWorker',{configurable:true,get:function(){return {controller:null,ready:Promise.resolve(fb),register:function(){return Promise.resolve(fb);},getRegistration:function(){return Promise.resolve(fb);},getRegistrations:function(){return Promise.resolve([fb]);},addEventListener:function(){},removeEventListener:function(){}};}});"
          + "    }else if(window.location.hostname==='appassets.androidplatform.net'){"
          + "      var sw=navigator.serviceWorker,fb2=null;"
          + "      if(typeof sw.register==='function'){var oReg=sw.register.bind(sw);sw.register=function(u,o){return oReg(u,o).catch(function(){if(!fb2)fb2=makeReg();return fb2;});};}"
          + "      if(typeof sw.getRegistration==='function'){var oGet=sw.getRegistration.bind(sw);sw.getRegistration=function(s){return oGet(s).then(function(r){return r||fb2||makeReg(s);}).catch(function(){if(!fb2)fb2=makeReg(s);return fb2;});};}"
          + "    }"
          + "  }catch(_){}"
          + "})();";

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
          + "    if(typeof window.AndroidBridge.onHtmlExitHandshakeStarted!=='function')window.AndroidBridge.onHtmlExitHandshakeStarted=function(){};"
          + "  }catch(e){}"
          + "  function __nativeCall(fn,arg,fb){try{var n=window.__LocalBuilderNative;if(n&&typeof n[fn]==='function')return arg===undefined?n[fn]():n[fn](arg);}catch(e){}return fb;}"
          + "  function setVolume(v){window.__lbCustomMediaHud=true;var c=Math.max(0,Math.min(1,Number(v)||0));__nativeCall('setVolume',c);return c;}"
          + "  function getVolume(){var r=__nativeCall('getVolume',undefined,null);return typeof r==='number'&&isFinite(r)?r:1;}"
          + "  function setBrightness(v){window.__lbCustomMediaHud=true;var c=Math.max(0.01,Math.min(1,Number(v)||0.5));__nativeCall('setBrightness',c);return c;}"
          + "  function getBrightness(){var r=__nativeCall('getBrightness',undefined,null);return typeof r==='number'&&isFinite(r)?r:0.5;}"
          + "  function resetBrightness(){__nativeCall('resetBrightness');}"
          + "  try{if(typeof window.AndroidBridge.setVolume!=='function')window.AndroidBridge.setVolume=setVolume;if(typeof window.AndroidBridge.getVolume!=='function')window.AndroidBridge.getVolume=getVolume;if(typeof window.AndroidBridge.setBrightness!=='function')window.AndroidBridge.setBrightness=setBrightness;if(typeof window.AndroidBridge.getBrightness!=='function')window.AndroidBridge.getBrightness=getBrightness;if(typeof window.AndroidBridge.resetBrightness!=='function')window.AndroidBridge.resetBrightness=resetBrightness;}catch(e){}"
          + "  try{"
          + "    if(typeof navigator.share!=='function'){"
          + "      navigator.share=function(data){"
          + "        try{"
          + "          var d=data||{};"
          + "          var isInt=function(u){return /^https?:\\/\\/(appassets\\.androidplatform\\.net|localhost)(:\\d+)?(\\/|$)/i.test(String(u||''));};"
          + "          var title=(d.title!==undefined&&d.title!==null)?String(d.title):(document.title||'Share');"
          + "          var text=(d.text!==undefined&&d.text!==null)?String(d.text):'';"
          + "          var url=(d.url!==undefined&&d.url!==null)?String(d.url):((!text&&!isInt(window.location.href))?window.location.href:'');"
          + "          if(isInt(url))url='';"
          + "          if(window.AndroidBridge&&typeof window.AndroidBridge.share==='function'){window.AndroidBridge.share(title,text,url);return Promise.resolve();}"
          + "        }catch(err){return Promise.reject(err);}"
          + "        return Promise.reject(new Error('Share unavailable'));"
          + "      };"
          + "    }"
          + "  }catch(e){}"
          + "  try{"
          + "    if(!navigator.clipboard)navigator.clipboard={};"
          + "    var _origWrite=navigator.clipboard.writeText?navigator.clipboard.writeText.bind(navigator.clipboard):null;"
          + "    var _origRead=navigator.clipboard.readText?navigator.clipboard.readText.bind(navigator.clipboard):null;"
          + "    navigator.clipboard.writeText=function(t){"
          + "      if(window.AndroidBridge&&typeof window.AndroidBridge.copyToClipboard==='function'){try{window.AndroidBridge.copyToClipboard(String(t));return Promise.resolve();}catch(_){}}"
          + "      if(_origWrite)return _origWrite(t);"
          + "      return Promise.reject(new Error('Clipboard unavailable'));"
          + "    };"
          + "    navigator.clipboard.readText=function(){"
          + "      if(window.AndroidBridge&&typeof window.AndroidBridge.readFromClipboard==='function'){try{return Promise.resolve(window.AndroidBridge.readFromClipboard()||'');}catch(_){}}"
          + "      if(_origRead)return _origRead();"
          + "      return Promise.resolve('');"
          + "    };"
          + "  }catch(e){}"
          + "  try{"
          + "    var _origVib=navigator.vibrate?navigator.vibrate.bind(navigator):null;"
          + "    navigator.vibrate=function(pat){"
          + "      var ms=typeof pat==='number'?pat:(Array.isArray(pat)&&pat.length?pat[0]:20);"
          + "      if(window.AndroidBridge&&typeof window.AndroidBridge.vibrate==='function'){try{window.AndroidBridge.vibrate(ms);return true;}catch(_){}}"
          + "      if(_origVib)return _origVib(pat);"
          + "      return false;"
          + "    };"
          + "  }catch(e){}"
          + "  try{window.NativeApp=window.NativeApp||{};window.NativeApp.isNative=true;window.NativeApp.confirmExit=confirmExit;window.NativeApp.exitApp=confirmExit;window.NativeApp.share=navigator.share;window.NativeApp.copy=navigator.clipboard.writeText;window.NativeApp.vibrate=navigator.vibrate;window.NativeApp.setVolume=setVolume;window.NativeApp.getVolume=getVolume;window.NativeApp.setBrightness=setBrightness;window.NativeApp.getBrightness=getBrightness;window.NativeApp.resetBrightness=resetBrightness;window.NativeApp.showToast=function(m){try{if(window.AndroidBridge&&window.AndroidBridge.showToast)window.AndroidBridge.showToast(String(m));}catch(_){}};window.NativeApp.checkPermission=function(f){try{if(window.AndroidBridge&&window.AndroidBridge.checkPermissionStatus)return window.AndroidBridge.checkPermissionStatus(String(f));}catch(_){}return 'granted';};window.NativeApp.requestPermission=function(f){try{if(window.AndroidBridge&&window.AndroidBridge.requestFeaturePermission)window.AndroidBridge.requestFeaturePermission(String(f));}catch(_){}};}catch(e){}"
          + "  document.addEventListener('click',function(e){"
          + "    try{"
          + "      var a=e.target&&e.target.closest?e.target.closest('a[download]'):null;"
          + "      if(!a)return;"
          + "      var href=a.getAttribute('href')||'';"
          + "      if(!(href.indexOf('data:')===0||href.indexOf('blob:')===0))return;"
          + "      if(!(window.AndroidBridge&&typeof window.AndroidBridge.downloadBlob==='function'))return;"
          + "      e.preventDefault();"
          + "      var fn=a.getAttribute('download')||('download_'+Date.now());"
          + "      if(href.indexOf('data:')===0){"
          + "        var ci=href.indexOf(',');if(ci!==-1){var hdr=href.substring(5,ci);window.AndroidBridge.downloadBlob(href.substring(ci+1),fn,hdr.split(';')[0]||'application/octet-stream');}"
          + "      }else{"
          + "        fetch(href).then(function(r){return r.blob();}).then(function(b){var fr=new FileReader();fr.onloadend=function(){var res=fr.result||'';var ci=res.indexOf(',');if(ci!==-1)window.AndroidBridge.downloadBlob(res.substring(ci+1),fn,b.type||'application/octet-stream');};fr.readAsDataURL(b);}).catch(function(){});"
          + "      }"
          + "    }catch(_){}"
          + "  },true);"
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

    /**
     * Auto-detects <video> elements on website pages and attaches smooth
     * frosted-glass right-side volume & left-side brightness slide gestures.
     * Skips automatically if the page already defines its own #gesture-hud.
     */
    private static final String MEDIA_GESTURE_BRIDGE_JS =
            "(function(){"
          + "  if(window.__lbMediaGesturesReady)return;"
          + "  window.__lbMediaGesturesReady=true;"
          + "  function hasNativeHost(){return !!(window.__LocalBuilderNative&&typeof window.__LocalBuilderNative.setBrightness==='function');}"
          + "  function clamp01(v){return Math.max(0,Math.min(1,v));}"
          + "  var ICONS={"
          + "    vm:'<svg viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2.1\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><path d=\"M11 5L6 9H2v6h4l5 4V5z\"/><path d=\"M22 9l-6 6M16 9l6 6\"/></svg>',"
          + "    vl:'<svg viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2.1\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><path d=\"M11 5L6 9H2v6h4l5 4V5z\"/><path d=\"M15.5 8.5a5 5 0 0 1 0 7\"/></svg>',"
          + "    vh:'<svg viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2.1\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><path d=\"M11 5L6 9H2v6h4l5 4V5z\"/><path d=\"M15.5 8.5a5 5 0 0 1 0 7\"/><path d=\"M18.8 5.4a9.5 9.5 0 0 1 0 13.2\"/></svg>',"
          + "    bl:'<svg viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2.1\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><circle cx=\"12\" cy=\"12\" r=\"4\"/><path d=\"M12 3v1.5M12 19.5V21M3 12h1.5M19.5 12H21\"/></svg>',"
          + "    bm:'<svg viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2.1\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><circle cx=\"12\" cy=\"12\" r=\"4\"/><path d=\"M12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M18.7 5.3l-1.4 1.4M6.7 17.3l-1.4 1.4\"/></svg>',"
          + "    bh:'<svg viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2.2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><circle cx=\"12\" cy=\"12\" r=\"4.5\" fill=\"currentColor\" fill-opacity=\".22\"/><path d=\"M12 2v2.4M12 19.6V22M2 12h2.4M19.6 12H22M4.9 4.9l1.7 1.7M17.4 17.4l1.7 1.7M19.1 4.9l-1.7 1.7M6.6 17.4l-1.7 1.7\"/></svg>'"
          + "  };"
          + "  var hud=null,iconEl=null,fillEl=null,valEl=null,hideTimer=null,lastKey='';"
          + "  function ensureHud(){"
          + "    if(hud&&hud.parentNode)return hud;"
          + "    hud=document.createElement('div');"
          + "    hud.id='__lb_media_hud__';"
          + "    hud.style.cssText='position:fixed;top:18px;left:50%;z-index:2147483646;display:flex;align-items:center;gap:9px;padding:8px 14px;border-radius:999px;background:rgba(18,18,22,0.78);-webkit-backdrop-filter:blur(14px) saturate(1.4);backdrop-filter:blur(14px) saturate(1.4);border:1px solid rgba(255,255,255,0.16);box-shadow:0 10px 28px rgba(0,0,0,0.45);opacity:0;pointer-events:none;transform:translate3d(-50%,-8px,0) scale(0.92);transition:opacity 0.2s cubic-bezier(0.22,1,0.36,1),transform 0.26s cubic-bezier(0.34,1.56,0.64,1);font-family:system-ui,-apple-system,Roboto,sans-serif;';"
          + "    iconEl=document.createElement('span');"
          + "    iconEl.style.cssText='width:18px;height:18px;flex:0 0 auto;display:grid;place-items:center;color:#fff;';"
          + "    var track=document.createElement('div');"
          + "    track.style.cssText='position:relative;width:96px;height:5px;flex:0 0 auto;border-radius:999px;background:rgba(255,255,255,0.22);overflow:hidden;';"
          + "    fillEl=document.createElement('div');"
          + "    fillEl.style.cssText='width:100%;height:100%;border-radius:inherit;transform-origin:left center;transform:scaleX(0);will-change:transform;';"
          + "    track.appendChild(fillEl);"
          + "    valEl=document.createElement('span');"
          + "    valEl.style.cssText='font-size:11.5px;font-weight:700;color:rgba(255,255,255,0.95);font-variant-numeric:tabular-nums;min-width:34px;text-align:right;line-height:1;';"
          + "    hud.appendChild(iconEl);hud.appendChild(track);hud.appendChild(valEl);"
          + "    var fs=document.fullscreenElement||document.webkitFullscreenElement;"
          + "    var host=(fs&&fs.tagName!=='VIDEO')?fs:(document.body||document.documentElement);"
          + "    if(host)host.appendChild(hud);"
          + "    return hud;"
          + "  }"
          + "  function paintHud(kind,val){"
          + "    var el=ensureHud();if(!el)return;"
          + "    var fs=document.fullscreenElement||document.webkitFullscreenElement;"
          + "    var host=(fs&&fs.tagName!=='VIDEO')?fs:(document.body||document.documentElement);"
          + "    if(host&&el.parentNode!==host)host.appendChild(el);"
          + "    var c=clamp01(val),pct=Math.round(c*100);"
          + "    fillEl.style.transform='scaleX('+c.toFixed(4)+')';"
          + "    valEl.textContent=pct+'%';"
          + "    if(kind==='volume'){"
          + "      iconEl.style.color=pct===0?'rgba(255,255,255,0.55)':'#ffffff';"
          + "      fillEl.style.background=pct===0?'rgba(255,255,255,0.45)':'linear-gradient(90deg,#f97316,#fb7185)';"
          + "      var k=pct===0?'vm':(pct<=50?'vl':'vh');"
          + "      if(k!==lastKey){lastKey=k;iconEl.innerHTML=ICONS[k];}"
          + "    }else{"
          + "      iconEl.style.color='#fde047';"
          + "      fillEl.style.background='linear-gradient(90deg,#f59e0b,#fde047)';"
          + "      var k=pct<34?'bl':(pct<=67?'bm':'bh');"
          + "      if(k!==lastKey){lastKey=k;iconEl.innerHTML=ICONS[k];}"
          + "    }"
          + "    clearTimeout(hideTimer);"
          + "    el.style.opacity='1';el.style.transform='translate3d(-50%,0,0) scale(1)';"
          + "  }"
          + "  function hideHud(){clearTimeout(hideTimer);hideTimer=setTimeout(function(){if(hud){hud.style.opacity='0';hud.style.transform='translate3d(-50%,-8px,0) scale(0.92)';}},850);}"
          + "  var SKIP_SEL='button,input,select,a,[role=\"button\"],[role=\"slider\"],.controls,.control-bar,.controls-bar,.player-controls,.video-controls,.vjs-control-bar,.plyr__controls,.mejs__controls,[data-no-gesture]';"
          + "  function hasCustomHud(){return !!(window.__lbCustomMediaHud===true||document.getElementById('gesture-hud')||document.getElementById('slideHud')||document.getElementById('gestureOverlay')||document.querySelector('[data-gesture-hud],[data-custom-gesture-hud]'));}"
          + "  (function installStdHooks(){"
          + "    if(!hasNativeHost()||window.__lbStdMediaHooks)return;"
          + "    window.__lbStdMediaHooks=true;"
          + "    var userActive=false;"
          + "    function mark(){userActive=true;}"
          + "    ['pointerdown','touchstart','mousedown','keydown','input','change'].forEach(function(ev){document.addEventListener(ev,mark,{capture:true,passive:true});});"
          + "    try{"
          + "      var desc=Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype,'volume');"
          + "      if(desc&&desc.set&&desc.get){"
          + "        Object.defineProperty(HTMLMediaElement.prototype,'volume',{"
          + "          configurable:true,enumerable:true,"
          + "          get:function(){return typeof this.__lbLogicalVol==='number'?this.__lbLogicalVol:desc.get.call(this);},"
          + "          set:function(v){"
          + "            var c=clamp01(v);this.__lbLogicalVol=c;"
          + "            if(userActive&&hasNativeHost()){try{window.__LocalBuilderNative.setVolume(c);}catch(_){}try{desc.set.call(this,1);}catch(_){}return;}"
          + "            desc.set.call(this,c);"
          + "          }"
          + "        });"
          + "      }"
          + "    }catch(_){}"
          + "    function onStyle(v){"
          + "      if(!v||v.tagName!=='VIDEO'||!userActive||!hasNativeHost())return;"
          + "      var flt=v.style&&v.style.filter?String(v.style.filter):'';"
          + "      if(!flt||flt===v.__lbLastFilter)return;"
          + "      var m=flt.match(/brightness\\(\\s*([0-9.]+)\\s*(%?)\\s*\\)/i);"
          + "      if(!m)return;"
          + "      var num=parseFloat(m[1]);if(!isFinite(num))return;"
          + "      if(m[2]==='%')num=num/100;"
          + "      var hw=Math.max(0.01,Math.min(1,num));"
          + "      try{window.__LocalBuilderNative.setBrightness(hw);}catch(_){}"
          + "      if(num<=1.005){var s=flt.replace(/brightness\\([^)]*\\)/gi,'').trim();v.__lbLastFilter=s;v.style.filter=s;}else{v.__lbLastFilter=flt;}"
          + "    }"
          + "    try{new MutationObserver(function(ms){for(var i=0;i<ms.length;i++){if(ms[i].target&&ms[i].target.tagName==='VIDEO')onStyle(ms[i].target);}}).observe(document.documentElement,{attributes:true,attributeFilter:['style'],subtree:true});}catch(_){}"
          + "  })();"
          + "  function bindVideo(v){"
          + "    if(!v||v.__lbGestureBound)return;"
          + "    if(hasCustomHud())return;"
          + "    v.__lbGestureBound=true;"
          + "    try{v.style.touchAction='none';}catch(e){}"
          + "    var vr=v.getBoundingClientRect();"
          + "    var p=v.parentElement;"
          + "    var pr=(p&&p!==document.body&&p!==document.documentElement)?p.getBoundingClientRect():null;"
          + "    var target=(pr&&pr.width>=vr.width&&pr.height<=Math.max(vr.height*1.35,vr.height+60))?p:v;"
          + "    if(target.__lbTargetBound)return;target.__lbTargetBound=true;"
          + "    target.addEventListener('touchmove',function(e){if(sg&&sg.active&&e.cancelable)e.preventDefault();},{passive:false});"
          + "    var sg=null,raf=0;"
          + "    function readStart(kind){"
          + "      if(kind==='volume'){return hasNativeHost()?window.__LocalBuilderNative.getVolume():(v.muted?0:v.volume);}"
          + "      return hasNativeHost()?window.__LocalBuilderNative.getBrightness():0.5;"
          + "    }"
          + "    function applyVal(kind,val){"
          + "      if(kind==='volume'){"
          + "        if(hasNativeHost())window.__LocalBuilderNative.setVolume(val);"
          + "        else{try{v.volume=val;if(val>0&&v.muted)v.muted=false;}catch(e){}}"
          + "      }else{"
          + "        if(hasNativeHost())window.__LocalBuilderNative.setBrightness(val);"
          + "      }"
          + "    }"
          + "    function tick(){raf=0;if(!sg||!sg.active)return;var d=sg.t-sg.r;sg.r=Math.abs(d)<0.002?sg.t:sg.r+d*0.55;applyVal(sg.kind,sg.r);paintHud(sg.kind,sg.r);if(Math.abs(sg.t-sg.r)>=0.002)raf=requestAnimationFrame(tick);}"
          + "    target.addEventListener('pointerdown',function(e){"
          + "      if(hasCustomHud())return;"
          + "      if(e.pointerType==='mouse')return;"
          + "      if(e.target&&e.target.closest&&e.target.closest(SKIP_SEL))return;"
          + "      var r=target.getBoundingClientRect();if(!r.width||!r.height)return;"
          + "      if(target.tagName==='VIDEO'&&e.clientY>r.bottom-52)return;"
          + "      try{if(window.__LocalBuilderNative&&window.__LocalBuilderNative.setGestureActive)window.__LocalBuilderNative.setGestureActive(true);}catch(_){}"
          + "      var kind=((e.clientX-r.left)/r.width)<0.5?'brightness':'volume';"
          + "      var cur=readStart(kind);"
          + "      sg={id:e.pointerId,kind:kind,sx:e.clientX,sy:e.clientY,h:r.height,active:false,s:cur,t:cur,r:cur};"
          + "    },{passive:true});"
          + "    target.addEventListener('pointermove',function(e){"
          + "      if(!sg||e.pointerId!==sg.id)return;"
          + "      var dx=e.clientX-sg.sx,dy=sg.sy-e.clientY;"
          + "      if(!sg.active){"
          + "        if(Math.abs(dy)>=12&&Math.abs(dy)>Math.abs(dx)*1.3){"
          + "          sg.active=true;sg.sx=e.clientX;sg.sy=e.clientY;sg.s=readStart(sg.kind);sg.t=sg.s;sg.r=sg.s;"
          + "          paintHud(sg.kind,sg.s);"
          + "        }else if(Math.abs(dx)>=14&&Math.abs(dx)>Math.abs(dy)*1.2){sg=null;return;}"
          + "      }"
          + "      if(sg&&sg.active){"
          + "        var up=sg.sy-e.clientY,travel=Math.max(120,Math.min(240,sg.h*0.72));"
          + "        sg.t=clamp01(sg.s+up/travel);"
          + "        if(!raf)raf=requestAnimationFrame(tick);"
          + "        if(e.cancelable)e.preventDefault();"
          + "      }"
          + "    },{passive:false});"
          + "    function end(e,commit){try{if(window.__LocalBuilderNative&&window.__LocalBuilderNative.setGestureActive)window.__LocalBuilderNative.setGestureActive(false);}catch(_){}if(!sg||e.pointerId!==sg.id)return;if(raf){cancelAnimationFrame(raf);raf=0;}if(sg.active){if(commit){applyVal(sg.kind,sg.t);paintHud(sg.kind,sg.t);}hideHud();}sg=null;}"
          + "    target.addEventListener('pointerup',function(e){end(e,true);});"
          + "    target.addEventListener('pointercancel',function(e){end(e,false);});"
          + "  }"
          + "  function scan(){if(hasCustomHud())return;var list=document.querySelectorAll('video');for(var i=0;i<list.length;i++)bindVideo(list[i]);}"
          + "  scan();"
          + "  try{new MutationObserver(scan).observe(document.documentElement,{childList:true,subtree:true});}catch(e){}"
          + "})()";

    private static final int REQ_STARTUP_PERMS = 100;
    private static final int REQ_WEB_PERMS = 101;
    private static final int REQ_GEO_PERMS = 102;
    private static final int REQ_FILE_CHOOSER = 103;
    private static final int REQ_CAMERA_CAPTURE_PERM = 104;
    private static final int REQ_FEATURE_PERM = 105;

    private JSONObject config = new JSONObject();
    private JSONObject permissionsConfig = new JSONObject();
    private boolean showPermissionRationale = true;
    private boolean allowManualPermissionRetry = true;
    private int initialOrientation = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED;
    private volatile String pendingFullscreenOrientation = null;
    private boolean pullToRefreshEnabled = true;
    private boolean loadingBarEnabled = true;
    private boolean offlineCacheEnabled = true;
    private boolean videoGesturesEnabled = true;
    private boolean historyNavigation = true;
    private boolean nativeExitDialog = false;
    private boolean preserveHtmlExitDialog = true;
    // Security & privacy toggles — the builder defaults all to OFF.
    private boolean thirdPartyCookies = false;
    private boolean mixedContentAllowed = false;
    private boolean webContentsDebuggingEnabled = false;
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
    private volatile boolean suppressPullForGesture = false;
    private volatile boolean backgroundKeepAlive = false;
    private volatile boolean hasExplicitKeepAlive = false;
    private volatile boolean autoWsKeepAlive = false;
    private volatile boolean appInBackground = false;
    private volatile boolean keepAliveServiceRunning = false;

    private ConnectivityManager.NetworkCallback networkCallback;
    private final AtomicInteger notificationIdCounter = new AtomicInteger(1000);
    private final List<String[]> pendingNotifications = new ArrayList<>();

    // ------------------------------------------------------------------ lifecycle

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        loadConfig();
        WebView.setWebContentsDebuggingEnabled(webContentsDebuggingEnabled);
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
        appInBackground = false;
        stopKeepAliveService();
        if (webView != null) {
            webView.onResume();
            webView.resumeTimers();
            webView.evaluateJavascript(
                    "if(typeof window.__lbSetAppBackground==='function')window.__lbSetAppBackground(false);else{window.__lbAppInBackground=false;try{document.dispatchEvent(new CustomEvent('lbvisibilitychange',{detail:{hidden:false}}));}catch(_){}}",
                    null);
        }
        updateKeepAliveService();
    }

    @Override
    protected void onUserLeaveHint() {
        super.onUserLeaveHint();
        // Pre-arm KeepAliveService while Activity still holds TOP foreground state on Home/Recents tap
        updateKeepAliveServiceStateOnly();
        if (backgroundKeepAlive && declaredPermissions().contains("android.permission.FOREGROUND_SERVICE")
                && !isFinishing() && !isDestroyed()) {
            startKeepAliveService();
        }
    }

    @Override
    protected void onPause() {
        appInBackground = true;
        updateKeepAliveService();
        if (webView != null) {
            webView.evaluateJavascript(
                    "if(typeof window.__lbSetAppBackground==='function')window.__lbSetAppBackground(true);else{window.__lbAppInBackground=true;try{document.dispatchEvent(new CustomEvent('lbvisibilitychange',{detail:{hidden:true}}));}catch(_){}}",
                    null);
            if (!backgroundKeepAlive) {
                webView.onPause();
            } else {
                webView.resumeTimers();
            }
        }
        CookieManager.getInstance().flush();
        super.onPause();
    }

    @Override
    protected void onDestroy() {
        stopKeepAliveService();
        unregisterNetworkCallback();
        if (webView != null) {
            webView.stopLoading();
            webView.destroy();
            webView = null;
        }
        super.onDestroy();
    }

    @Override
    public boolean dispatchTouchEvent(MotionEvent ev) {
        boolean res = super.dispatchTouchEvent(ev);
        int action = ev.getActionMasked();
        if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
            suppressPullForGesture = false;
        }
        return res;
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

        @JavascriptInterface
        public void setGestureActive(boolean active) {
            suppressPullForGesture = active;
        }

        @JavascriptInterface
        public float getVolume() {
            return readSystemVolumeLevel();
        }

        @JavascriptInterface
        public void setVolume(float level) {
            applySystemVolumeLevel(level);
        }

        @JavascriptInterface
        public float getBrightness() {
            return readScreenBrightnessLevel();
        }

        @JavascriptInterface
        public void setBrightness(float level) {
            applyScreenBrightnessLevel(level);
        }

        @JavascriptInterface
        public void resetBrightness() {
            resetScreenBrightnessLevel();
        }
    }

    private float readSystemVolumeLevel() {
        try {
            AudioManager am = (AudioManager) getSystemService(Context.AUDIO_SERVICE);
            if (am == null) return 1.0f;
            int max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC);
            if (max <= 0) return 1.0f;
            int cur = am.getStreamVolume(AudioManager.STREAM_MUSIC);
            return Math.max(0f, Math.min(1f, (float) cur / (float) max));
        } catch (Exception e) {
            return 1.0f;
        }
    }

    private void applySystemVolumeLevel(float level) {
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
        } catch (Exception ignored) {
        }
    }

    private float readScreenBrightnessLevel() {
        try {
            Window w = getWindow();
            if (w != null) {
                WindowManager.LayoutParams lp = w.getAttributes();
                if (lp != null && lp.screenBrightness >= 0f) {
                    return Math.max(0.01f, Math.min(1f, lp.screenBrightness));
                }
            }
            int sys = Settings.System.getInt(getContentResolver(), Settings.System.SCREEN_BRIGHTNESS, 128);
            float scale = sys > 1023 ? 4095f : (sys > 255 ? 1023f : 255f);
            return Math.max(0.01f, Math.min(1f, sys / scale));
        } catch (Exception e) {
            return 0.5f;
        }
    }

    private void applyScreenBrightnessLevel(float level) {
        final float clamped = Math.max(0.01f, Math.min(1f, level));
        runOnUiThread(() -> {
            try {
                Window w = getWindow();
                if (w == null) return;
                WindowManager.LayoutParams lp = w.getAttributes();
                lp.screenBrightness = clamped;
                w.setAttributes(lp);
            } catch (Exception ignored) {
            }
        });
    }

    private void resetScreenBrightnessLevel() {
        runOnUiThread(() -> {
            try {
                Window w = getWindow();
                if (w == null) return;
                WindowManager.LayoutParams lp = w.getAttributes();
                lp.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE;
                w.setAttributes(lp);
            } catch (Exception ignored) {
            }
        });
    }

    /**
     * Full AndroidBridge exposed as window.AndroidBridge (matching Capacitor runtime's native bridge),
     * so ZIP/HTML apps and native_feature_bridge.js retain clipboard, share, vibrate, toast,
     * intents, blob downloads, audio routing, runtime permissions, and volume/brightness.
     */
    public class AndroidBridgeInterface {
        @JavascriptInterface
        public void exitApp() {
            runOnUiThread(() -> finishAffinity());
        }

        @JavascriptInterface
        public void confirmExit() {
            runOnUiThread(() -> finishAffinity());
        }

        @JavascriptInterface
        public void cancelExit() {
            // No-op hook for HTML exit dialog handshake
        }

        @JavascriptInterface
        public void onHtmlExitHandshakeStarted() {
            // No-op hook for HTML exit dialog handshake
        }

        @JavascriptInterface
        public void setCaptureMode() {
            explicitCaptureTimestamp = System.currentTimeMillis();
        }

        @JavascriptInterface
        public void copyToClipboard(String text) {
            runOnUiThread(() -> {
                try {
                    ClipboardManager cm = (ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE);
                    if (cm != null) {
                        cm.setPrimaryClip(ClipData.newPlainText("text", text == null ? "" : text));
                    }
                } catch (Exception ignored) {
                }
            });
        }

        @JavascriptInterface
        public String readFromClipboard() {
            try {
                ClipboardManager cm = (ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE);
                if (cm != null && cm.hasPrimaryClip() && cm.getPrimaryClip() != null
                        && cm.getPrimaryClip().getItemCount() > 0) {
                    CharSequence cs = cm.getPrimaryClip().getItemAt(0).coerceToText(MainActivity.this);
                    return cs == null ? "" : cs.toString();
                }
            } catch (Exception ignored) {
            }
            return "";
        }

        @JavascriptInterface
        public void share(String title, String text, String url) {
            runOnUiThread(() -> {
                try {
                    StringBuilder body = new StringBuilder();
                    if (text != null && !text.trim().isEmpty()) body.append(text.trim());
                    if (url != null && !url.trim().isEmpty()) {
                        String u = url.trim();
                        String low = u.toLowerCase();
                        boolean internal = low.startsWith("https://" + ASSET_HOST)
                                || low.startsWith("http://" + ASSET_HOST)
                                || low.startsWith("https://localhost")
                                || low.startsWith("http://localhost");
                        if (!internal) {
                            if (body.length() > 0) body.append("\n");
                            body.append(u);
                        }
                    }
                    if (body.length() == 0 && title != null && !title.trim().isEmpty()) {
                        body.append(title.trim());
                    }
                    Intent intent = new Intent(Intent.ACTION_SEND);
                    intent.setType("text/plain");
                    if (title != null && !title.trim().isEmpty()) {
                        intent.putExtra(Intent.EXTRA_SUBJECT, title.trim());
                    }
                    intent.putExtra(Intent.EXTRA_TEXT, body.toString());
                    startActivity(Intent.createChooser(intent,
                            (title != null && !title.trim().isEmpty()) ? title.trim() : "Share"));
                } catch (Exception ignored) {
                }
            });
        }

        @JavascriptInterface
        public void vibrate(long durationMs) {
            try {
                long ms = Math.max(1L, Math.min(5000L, durationMs));
                Vibrator v = (Vibrator) getSystemService(Context.VIBRATOR_SERVICE);
                if (v == null || !v.hasVibrator()) return;
                if (Build.VERSION.SDK_INT >= 26) {
                    v.vibrate(VibrationEffect.createOneShot(ms, VibrationEffect.DEFAULT_AMPLITUDE));
                } else {
                    v.vibrate(ms);
                }
            } catch (Exception ignored) {
            }
        }

        @JavascriptInterface
        public void showToast(String message) {
            if (message == null) return;
            runOnUiThread(() -> Toast.makeText(MainActivity.this, message, Toast.LENGTH_SHORT).show());
        }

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
                    if (nm != null) {
                        nm.cancel(tag.trim().hashCode() & 0x7fffffff);
                    }
                } catch (Exception ignored) {
                }
            });
        }

        @JavascriptInterface
        public void openEmail(String to, String subject, String body) {
            runOnUiThread(() -> {
                try {
                    Intent i = new Intent(Intent.ACTION_SENDTO,
                            Uri.parse("mailto:" + (to == null ? "" : Uri.encode(to))));
                    if (subject != null) i.putExtra(Intent.EXTRA_SUBJECT, subject);
                    if (body != null) i.putExtra(Intent.EXTRA_TEXT, body);
                    startActivity(i);
                } catch (Exception ignored) {
                }
            });
        }

        @JavascriptInterface
        public void openDialer(String number) {
            runOnUiThread(() -> openExternal(Uri.parse("tel:" + (number == null ? "" : Uri.encode(number)))));
        }

        @JavascriptInterface
        public void openSms(String number, String body) {
            runOnUiThread(() -> {
                try {
                    Intent i = new Intent(Intent.ACTION_SENDTO,
                            Uri.parse("smsto:" + (number == null ? "" : Uri.encode(number))));
                    if (body != null) i.putExtra("sms_body", body);
                    startActivity(i);
                } catch (Exception ignored) {
                }
            });
        }

        @JavascriptInterface
        public void openGeoIntent(String geoUri) {
            if (geoUri != null && !geoUri.trim().isEmpty()) {
                runOnUiThread(() -> openExternal(Uri.parse(geoUri.trim())));
            }
        }

        @JavascriptInterface
        public void openExternalBrowser(String url) {
            if (url != null && (url.startsWith("http://") || url.startsWith("https://"))) {
                runOnUiThread(() -> openExternal(Uri.parse(url)));
            }
        }

        @JavascriptInterface
        public void downloadBlob(String base64Data, String filename, String mimeType) {
            if (base64Data == null || base64Data.isEmpty()) return;
            final String safeName = sanitizeDownloadName(filename);
            final String safeMime = (mimeType == null || mimeType.trim().isEmpty())
                    ? "application/octet-stream" : mimeType.trim();
            new Thread(() -> {
                try {
                    byte[] bytes = Base64.decode(base64Data, Base64.DEFAULT);
                    if (Build.VERSION.SDK_INT >= 29) {
                        ContentValues cv = new ContentValues();
                        cv.put(MediaStore.Downloads.DISPLAY_NAME, safeName);
                        cv.put(MediaStore.Downloads.MIME_TYPE, safeMime);
                        cv.put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS);
                        Uri uri = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
                        if (uri != null) {
                            try (OutputStream os = getContentResolver().openOutputStream(uri)) {
                                if (os != null) os.write(bytes);
                            }
                        }
                    } else {
                        File dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS);
                        if (dir != null) {
                            if (!dir.exists()) dir.mkdirs();
                            File out = new File(dir, safeName);
                            try (FileOutputStream fos = new FileOutputStream(out)) {
                                fos.write(bytes);
                            }
                        }
                    }
                    runOnUiThread(() -> Toast.makeText(
                            MainActivity.this, "Saved to Downloads: " + safeName, Toast.LENGTH_SHORT).show());
                } catch (Exception e) {
                    runOnUiThread(() -> Toast.makeText(
                            MainActivity.this, "Download failed", Toast.LENGTH_SHORT).show());
                }
            }).start();
        }

        @JavascriptInterface
        public void prepareAudioMode() {
            try {
                AudioManager am = (AudioManager) getSystemService(Context.AUDIO_SERVICE);
                if (am != null) {
                    am.setMode(AudioManager.MODE_IN_COMMUNICATION);
                    am.setSpeakerphoneOn(true);
                }
            } catch (Exception ignored) {
            }
        }

        @JavascriptInterface
        public boolean isPermissionGranted(String feature) {
            return isFeatureGranted(feature);
        }

        @JavascriptInterface
        public String checkPermissionStatus(String feature) {
            return isFeatureGranted(feature) ? "granted" : "denied";
        }

        @JavascriptInterface
        public void requestFeaturePermission(String feature) {
            runOnUiThread(() -> requestOsFeaturePermission(feature));
        }

        @JavascriptInterface
        public void handlePermissionDenied(String feature) {
            if (!allowManualPermissionRetry) return;
            runOnUiThread(() -> showFeaturePermissionRetryDialog(feature));
        }

        @JavascriptInterface
        public float getVolume() {
            return readSystemVolumeLevel();
        }

        @JavascriptInterface
        public void setVolume(float level) {
            applySystemVolumeLevel(level);
        }

        @JavascriptInterface
        public float getBrightness() {
            return readScreenBrightnessLevel();
        }

        @JavascriptInterface
        public void setBrightness(float level) {
            applyScreenBrightnessLevel(level);
        }

        @JavascriptInterface
        public void resetBrightness() {
            resetScreenBrightnessLevel();
        }

        @JavascriptInterface
        public void setGestureActive(boolean active) {
            suppressPullForGesture = active;
        }

        @JavascriptInterface
        public void setBackgroundKeepAlive(boolean enabled) {
            hasExplicitKeepAlive = enabled;
            runOnUiThread(() -> updateKeepAliveService());
        }

        @JavascriptInterface
        public void setAutoKeepAlive(boolean enabled) {
            autoWsKeepAlive = enabled;
            runOnUiThread(() -> updateKeepAliveService());
        }

        @JavascriptInterface
        public boolean isAppInBackground() {
            return appInBackground;
        }
    }

    /** Exposes screen orientation lock/unlock and fullscreen orientation hint as window.__LocalBuilderOrientation. */
    public class OrientationBridgeInterface {
        @JavascriptInterface
        public void lock(String orientation) {
            final String mode = orientation == null ? "" : orientation.trim().toLowerCase();
            runOnUiThread(() -> {
                if (mode.contains("portrait")) {
                    setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT);
                } else if (mode.contains("landscape")) {
                    setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE);
                } else {
                    setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_FULL_USER);
                }
            });
        }

        @JavascriptInterface
        public void unlock() {
            runOnUiThread(() -> setRequestedOrientation(initialOrientation));
        }

        @JavascriptInterface
        public void setFullscreenHint(String orientation) {
            pendingFullscreenOrientation = orientation;
        }
    }

    private static String sanitizeDownloadName(String raw) {
        if (raw == null || raw.trim().isEmpty()) {
            return "download_" + System.currentTimeMillis();
        }
        String name = new File(raw.trim()).getName().replaceAll("[\\\\/:*?\"<>|]", "_");
        return name.isEmpty() ? "download_" + System.currentTimeMillis() : name;
    }

    private String[] mapFeatureToOsPermissions(String feature) {
        String f = feature == null ? "" : feature.trim().toLowerCase();
        if (f.contains("mic") || f.contains("audio") || f.contains("record")) {
            return new String[]{Manifest.permission.RECORD_AUDIO};
        }
        if (f.contains("cam") || f.contains("video")) {
            return new String[]{Manifest.permission.CAMERA};
        }
        if (f.contains("loc") || f.contains("geo")) {
            return new String[]{Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION};
        }
        if (f.contains("notif")) {
            if (Build.VERSION.SDK_INT >= 33) {
                return new String[]{"android.permission.POST_NOTIFICATIONS"};
            }
            return new String[0];
        }
        if (f.contains("storage") || f.contains("photo") || f.contains("file") || f.contains("gallery")) {
            if (Build.VERSION.SDK_INT >= 33) {
                return new String[]{"android.permission.READ_MEDIA_IMAGES", "android.permission.READ_MEDIA_VIDEO"};
            }
            return new String[]{Manifest.permission.READ_EXTERNAL_STORAGE};
        }
        return new String[0];
    }

    private boolean isFeatureGranted(String feature) {
        String[] perms = mapFeatureToOsPermissions(feature);
        if (perms.length == 0) return true;
        for (String p : perms) {
            if (hasPermission(p)) return true;
        }
        return false;
    }

    private void requestOsFeaturePermission(String feature) {
        String[] mapped = mapFeatureToOsPermissions(feature);
        if (mapped.length == 0 || isFeatureGranted(feature)) {
            notifyWebPermissionsUpdated();
            return;
        }
        List<String> declared = declaredPermissions();
        List<String> needed = new ArrayList<>();
        for (String p : mapped) {
            if (declared.contains(p) && !hasPermission(p)) needed.add(p);
        }
        if (needed.isEmpty()) {
            notifyWebPermissionsUpdated();
            return;
        }
        requestPermissions(needed.toArray(new String[0]), REQ_FEATURE_PERM);
    }

    private void showFeaturePermissionRetryDialog(String feature) {
        String label = (feature == null || feature.trim().isEmpty()) ? "Feature" : feature.trim();
        String msg = "Permission is required to use " + label + ".";
        try {
            JSONObject exp = permissionsConfig.optJSONObject("explanations");
            if (exp != null) {
                for (String p : mapFeatureToOsPermissions(feature)) {
                    String found = exp.optString(p, "");
                    if (!found.isEmpty()) {
                        msg = found;
                        break;
                    }
                }
            }
        } catch (Exception ignored) {
        }
        new AlertDialog.Builder(this)
                .setTitle("Permission Needed")
                .setMessage(msg)
                .setPositiveButton("Open Settings", (d, w) -> {
                    try {
                        Intent i = new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", getPackageName(), null));
                        startActivity(i);
                    } catch (Exception ignored) {
                    }
                })
                .setNegativeButton("Cancel", null)
                .show();
    }

    private void updateKeepAliveServiceStateOnly() {
        boolean notifOk = Build.VERSION.SDK_INT < 33 || hasPermission("android.permission.POST_NOTIFICATIONS");
        backgroundKeepAlive = (hasExplicitKeepAlive || autoWsKeepAlive) && notifOk;
    }

    private void updateKeepAliveService() {
        updateKeepAliveServiceStateOnly();
        boolean canStartService = declaredPermissions().contains("android.permission.FOREGROUND_SERVICE");
        // Show the KeepAlive foreground notification ONLY while minimized (never while app is open on screen)
        if (appInBackground && backgroundKeepAlive && canStartService && !isFinishing() && !isDestroyed()) {
            startKeepAliveService();
        } else {
            stopKeepAliveService();
        }
    }

    private void startKeepAliveService() {
        if (keepAliveServiceRunning) return;
        try {
            Intent svc = new Intent(this, KeepAliveService.class);
            svc.setAction(KeepAliveService.ACTION_START);
            if (Build.VERSION.SDK_INT >= 26) {
                startForegroundService(svc);
            } else {
                startService(svc);
            }
            keepAliveServiceRunning = true;
        } catch (Exception e) {
            keepAliveServiceRunning = false;
        }
    }

    private void stopKeepAliveService() {
        boolean wasRunning = keepAliveServiceRunning;
        keepAliveServiceRunning = false;
        try {
            if (wasRunning) stopService(new Intent(this, KeepAliveService.class));
            NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
            if (nm != null) nm.cancel(KeepAliveService.NOTIF_ID);
        } catch (Exception ignored) {
        }
    }

    private void notifyWebPermissionsUpdated() {
        if (webView == null) return;
        webView.post(() -> {
            if (webView != null) {
                webView.evaluateJavascript(
                        "if(window.NativeApp&&typeof window.NativeApp.onPermissionChanged==='function')window.NativeApp.onPermissionChanged();",
                        null);
            }
        });
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        if (intent != null && webView != null) {
            String tag = intent.getStringExtra("lb_notif_tag");
            if (tag != null && !tag.isEmpty()) {
                String safeTag = JSONObject.quote(tag);
                webView.post(() -> {
                    if (webView != null) {
                        webView.evaluateJavascript(
                                "if(typeof window.__lbDispatchNotificationClick==='function')window.__lbDispatchNotificationClick(" + safeTag + ");",
                                null);
                    }
                });
            }
        }
    }

    private void handleShowNotification(String title, String body, String tag, String iconUrl) {
        if (Build.VERSION.SDK_INT >= 33
                && !hasPermission("android.permission.POST_NOTIFICATIONS")
                && declaredPermissions().contains("android.permission.POST_NOTIFICATIONS")) {
            pendingNotifications.add(new String[]{title, body, tag, iconUrl});
            requestOsFeaturePermission("notifications");
            return;
        }
        postNativeNotification(title, body, tag, iconUrl);
    }

    private void flushPendingNotifications() {
        if (pendingNotifications.isEmpty()) return;
        if (Build.VERSION.SDK_INT >= 33 && !hasPermission("android.permission.POST_NOTIFICATIONS")) {
            pendingNotifications.clear();
            return;
        }
        List<String[]> queued = new ArrayList<>(pendingNotifications);
        pendingNotifications.clear();
        for (String[] item : queued) {
            postNativeNotification(item[0], item[1], item[2], item[3]);
        }
    }

    private void ensureNotificationChannel(NotificationManager nm) {
        if (Build.VERSION.SDK_INT >= 26 && nm != null) {
            NotificationChannel existing = nm.getNotificationChannel(NOTIFICATION_CHANNEL_ID);
            if (existing == null) {
                NotificationChannel channel = new NotificationChannel(
                        NOTIFICATION_CHANNEL_ID,
                        NOTIFICATION_CHANNEL_NAME,
                        NotificationManager.IMPORTANCE_HIGH);
                channel.setDescription("Notifications from the web application");
                channel.enableVibration(true);
                nm.createNotificationChannel(channel);
            }
        }
    }

    @SuppressWarnings("deprecation")
    private void postNativeNotification(String title, String body, String tag, String iconUrl) {
        try {
            NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
            if (nm == null) return;
            ensureNotificationChannel(nm);

            String appLabel = getPackageManager().getApplicationLabel(getApplicationInfo()).toString();
            String safeTitle = (title == null || title.trim().isEmpty())
                    ? (appLabel.isEmpty() ? "Notification" : appLabel)
                    : title.trim();
            String safeBody = body == null ? "" : body.trim();
            String safeTag = tag == null ? "" : tag.trim();
            int notifId = !safeTag.isEmpty()
                    ? (safeTag.hashCode() & 0x7fffffff)
                    : notificationIdCounter.getAndIncrement();

            Intent launchIntent = getPackageManager().getLaunchIntentForPackage(getPackageName());
            if (launchIntent == null) {
                launchIntent = new Intent(this, getClass());
            }
            launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
            if (!safeTag.isEmpty()) {
                launchIntent.putExtra("lb_notif_tag", safeTag);
            }
            int piFlags = PendingIntent.FLAG_UPDATE_CURRENT;
            if (Build.VERSION.SDK_INT >= 23) {
                piFlags |= PendingIntent.FLAG_IMMUTABLE;
            }
            PendingIntent contentIntent = PendingIntent.getActivity(this, notifId, launchIntent, piFlags);

            int iconRes = getApplicationInfo().icon != 0
                    ? getApplicationInfo().icon
                    : android.R.drawable.ic_dialog_info;

            Notification.Builder builder = Build.VERSION.SDK_INT >= 26
                    ? new Notification.Builder(this, NOTIFICATION_CHANNEL_ID)
                    : new Notification.Builder(this);
            builder.setSmallIcon(iconRes)
                    .setContentTitle(safeTitle)
                    .setAutoCancel(true)
                    .setContentIntent(contentIntent);
            if (!safeBody.isEmpty()) {
                builder.setContentText(safeBody);
                builder.setStyle(new Notification.BigTextStyle().bigText(safeBody));
            }
            if (Build.VERSION.SDK_INT < 26) {
                builder.setPriority(Notification.PRIORITY_HIGH);
                builder.setDefaults(Notification.DEFAULT_ALL);
            }
            nm.notify(notifId, builder.build());
        } catch (Exception e) {
            Log.w(TAG, "Failed to post native notification", e);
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
        String webUrlVal = config.optString("webUrl", "").trim();
        boolean hasWebUrl = !webUrlVal.isEmpty() && !"null".equals(webUrlVal);
        pullToRefreshEnabled = hasWebUrl && config.optBoolean("pullToRefresh", true);
        loadingBarEnabled = hasWebUrl && config.optBoolean("showLoadingBar", true);
        offlineCacheEnabled = config.optBoolean("offlineCache", true);
        videoGesturesEnabled = config.optBoolean("enableVideoGestures", true);
        historyNavigation = config.optBoolean("enableHistoryNavigation", true);
        preserveHtmlExitDialog = config.optBoolean("preserveHtmlExitDialog", true);
        // Security & privacy: the builder injects these keys; missing keys stay
        // OFF (safe default).
        thirdPartyCookies = config.optBoolean("thirdPartyCookies", false);
        mixedContentAllowed = config.optBoolean("allowMixedContent", false);
        webContentsDebuggingEnabled = config.optBoolean("webContentsDebuggingEnabled", false);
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
            initialOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT;
            setRequestedOrientation(initialOrientation);
        } else if ("landscape".equals(orientation)) {
            initialOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE;
            setRequestedOrientation(initialOrientation);
        } else if ("auto".equals(orientation) || "sensor".equals(orientation)) {
            initialOrientation = ActivityInfo.SCREEN_ORIENTATION_FULL_USER;
            setRequestedOrientation(initialOrientation);
        }

        try (InputStream in = getAssets().open("public/app_permissions_config.json")) {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buf = new byte[4096];
            int n;
            while ((n = in.read(buf)) != -1) out.write(buf, 0, n);
            permissionsConfig = new JSONObject(out.toString("UTF-8"));
        } catch (Exception ignored) {
            permissionsConfig = new JSONObject();
        }
        showPermissionRationale = permissionsConfig.optBoolean("showPermissionRationale",
                config.optBoolean("showPermissionRationale", true));
        allowManualPermissionRetry = permissionsConfig.optBoolean("allowManualPermissionRetry",
                config.optBoolean("allowManualPermissionRetry", true));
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
        refreshLayout.setShouldBlockPull(() -> suppressPullForGesture);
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
        webView.addJavascriptInterface(new AndroidBridgeInterface(), "AndroidBridge");
        webView.addJavascriptInterface(new OrientationBridgeInterface(), "__LocalBuilderOrientation");
        try {
            if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
                WebViewCompat.addDocumentStartJavaScript(
                        webView, NOTIFICATION_BRIDGE_JS, Collections.singleton("*"));
            }
        } catch (Exception ignored) {
        }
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
            view.evaluateJavascript(NOTIFICATION_BRIDGE_JS, null);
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
            // Wire Web Notification API & the page's own exit dialog buttons to native actions.
            view.evaluateJavascript(NOTIFICATION_BRIDGE_JS, null);
            view.evaluateJavascript(EXIT_BRIDGE_JS, null);
            view.evaluateJavascript(M3_EXIT_DIALOG_JS, null);
            if (videoGesturesEnabled) {
                view.evaluateJavascript(MEDIA_GESTURE_BRIDGE_JS, null);
            }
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
        FullscreenGestureHost host = new FullscreenGestureHost(this);
        host.setBackgroundColor(Color.BLACK);
        view.setBackgroundColor(Color.BLACK);
        host.addView(view, 0, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        customView = host;
        customViewCallback = callback;
        orientationBeforeFullscreen = getRequestedOrientation();
        refreshLayout.setEnabledPull(false);

        FrameLayout decor = (FrameLayout) getWindow().getDecorView();
        decor.addView(host, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        applySystemBars(true);
        String hint = pendingFullscreenOrientation;
        pendingFullscreenOrientation = null;
        if ("portrait".equalsIgnoreCase(hint)) {
            setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT);
        } else {
            setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE);
        }

        if (!videoGesturesEnabled) {
            host.setGesturesEnabled(false);
        } else if (webView != null) {
            webView.evaluateJavascript(
                    "(function(){var fs=document.fullscreenElement||document.webkitFullscreenElement;"
                  + "if(window.__lbCustomMediaHud===true||document.getElementById('gesture-hud')||document.getElementById('slideHud')||document.getElementById('gestureOverlay')||document.querySelector('[data-gesture-hud],[data-custom-gesture-hud]'))return 'WEB';"
                  + "if(fs&&fs.tagName!=='VIDEO'&&fs.querySelector&&fs.querySelector('video'))return 'WEB';"
                  + "return 'NATIVE';})()",
                    value -> {
                        if (customView == host) {
                            host.setGesturesEnabled(value == null || !value.contains("WEB"));
                        }
                    });
        }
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

    /**
     * Native fullscreen wrapper for default HTML5 <video> fullscreen (WebChromeClient.onShowCustomView).
     * Adds smooth left-side screen brightness & right-side volume slide gestures with a frosted pill HUD
     * whenever the page itself isn't already rendering a custom HTML player overlay.
     */
    private class FullscreenGestureHost extends FrameLayout {
        private final int touchSlop;
        private final LinearLayout hud;
        private final TextView hudIcon;
        private final View hudFill;
        private final TextView hudPct;
        private final Runnable hideRunnable;

        private boolean gesturesEnabled = true;
        private boolean dragging = false;
        private boolean ignoreTouch = false;
        private boolean isBrightness = false;
        private float startX;
        private float startY;
        private float dragAnchorY;
        private float startLevel;

        FullscreenGestureHost(Context context) {
            super(context);
            touchSlop = ViewConfiguration.get(context).getScaledTouchSlop();

            hud = new LinearLayout(context);
            hud.setOrientation(LinearLayout.HORIZONTAL);
            hud.setGravity(Gravity.CENTER_VERTICAL);
            GradientDrawable pillBg = new GradientDrawable();
            pillBg.setColor(Color.parseColor("#CC141216"));
            pillBg.setCornerRadius(dp(999));
            pillBg.setStroke(Math.max(1, dp(1)), Color.parseColor("#29FFFFFF"));
            hud.setBackground(pillBg);
            hud.setElevation(dp(8));
            hud.setPadding(dp(14), dp(8), dp(14), dp(8));
            hud.setAlpha(0f);
            hud.setTranslationY(-dp(8));
            hud.setScaleX(0.92f);
            hud.setScaleY(0.92f);
            hud.setVisibility(GONE);

            hudIcon = new TextView(context);
            hudIcon.setTextSize(14f);
            hudIcon.setTypeface(Typeface.DEFAULT_BOLD);
            hudIcon.setPadding(0, 0, dp(8), 0);
            hud.addView(hudIcon);

            FrameLayout track = new FrameLayout(context);
            GradientDrawable trackBg = new GradientDrawable();
            trackBg.setColor(Color.parseColor("#38FFFFFF"));
            trackBg.setCornerRadius(dp(999));
            track.setBackground(trackBg);
            track.setClipToOutline(true);

            hudFill = new View(context);
            GradientDrawable fillBg = new GradientDrawable();
            fillBg.setColor(Color.WHITE);
            fillBg.setCornerRadius(dp(999));
            hudFill.setBackground(fillBg);
            hudFill.setPivotX(0f);
            track.addView(hudFill, new LayoutParams(dp(96), dp(5)));
            hud.addView(track, new LinearLayout.LayoutParams(dp(96), dp(5)));

            hudPct = new TextView(context);
            hudPct.setTextSize(12f);
            hudPct.setTypeface(Typeface.DEFAULT_BOLD);
            hudPct.setTextColor(Color.parseColor("#F4FFFFFF"));
            hudPct.setGravity(Gravity.END | Gravity.CENTER_VERTICAL);
            hudPct.setMinWidth(dp(40));
            hud.addView(hudPct);

            LayoutParams hudLp = new LayoutParams(
                    ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
            hudLp.gravity = Gravity.TOP | Gravity.CENTER_HORIZONTAL;
            hudLp.topMargin = dp(18);
            addView(hud, hudLp);

            hideRunnable = () -> hud.animate()
                    .alpha(0f)
                    .translationY(-dp(8))
                    .scaleX(0.92f)
                    .scaleY(0.92f)
                    .setDuration(180)
                    .withEndAction(() -> hud.setVisibility(GONE))
                    .start();
        }

        void setGesturesEnabled(boolean enabled) {
            gesturesEnabled = enabled;
            if (!enabled) {
                dragging = false;
                removeCallbacks(hideRunnable);
                hud.setVisibility(GONE);
            }
        }

        private void updateHud(boolean brightness, float level) {
            removeCallbacks(hideRunnable);
            float c = Math.max(0f, Math.min(1f, level));
            int pct = Math.round(c * 100f);
            hudIcon.setText(brightness ? "\u2600" : (pct == 0 ? "\uD83D\uDD07" : "\uD83D\uDD0A"));
            hudIcon.setTextColor(brightness
                    ? Color.parseColor("#FDE047")
                    : Color.parseColor(pct == 0 ? "#8CFFFFFF" : "#FFFFFF"));

            GradientDrawable fillBg = (GradientDrawable) hudFill.getBackground();
            fillBg.setColor(brightness
                    ? Color.parseColor("#FBBF24")
                    : Color.parseColor(pct == 0 ? "#73FFFFFF" : "#F0514B"));
            hudFill.setScaleX(c);
            hudPct.setText(pct + "%");

            if (hud.getVisibility() != VISIBLE) {
                hud.setVisibility(VISIBLE);
                hud.animate().cancel();
                hud.animate()
                        .alpha(1f)
                        .translationY(0f)
                        .scaleX(1f)
                        .scaleY(1f)
                        .setDuration(180)
                        .start();
            }
        }

        private void hideHudSoon() {
            removeCallbacks(hideRunnable);
            postDelayed(hideRunnable, 850L);
        }

        @Override
        public boolean onInterceptTouchEvent(MotionEvent ev) {
            if (!gesturesEnabled) return false;
            switch (ev.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    startX = ev.getX();
                    startY = ev.getY();
                    dragging = false;
                    ignoreTouch = getHeight() > 0 && startY > getHeight() - dp(64);
                    break;
                case MotionEvent.ACTION_MOVE:
                    if (ignoreTouch) break;
                    float dx = Math.abs(ev.getX() - startX);
                    float dy = Math.abs(ev.getY() - startY);
                    if (dy >= touchSlop && dy > dx * 1.3f) {
                        dragging = true;
                        isBrightness = startX < getWidth() * 0.5f;
                        startLevel = isBrightness ? readScreenBrightnessLevel() : readSystemVolumeLevel();
                        dragAnchorY = ev.getY();
                        updateHud(isBrightness, startLevel);
                        return true;
                    }
                    if (dx >= touchSlop * 1.5f && dx > dy * 1.2f) {
                        ignoreTouch = true;
                    }
                    break;
                case MotionEvent.ACTION_UP:
                case MotionEvent.ACTION_CANCEL:
                    dragging = false;
                    ignoreTouch = false;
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
                    float travel = Math.max(dp(120), Math.min(dp(240), getHeight() * 0.72f));
                    float minVal = isBrightness ? 0.01f : 0f;
                    float next = Math.max(minVal, Math.min(1f, startLevel + (dragAnchorY - ev.getY()) / travel));
                    if (isBrightness) applyScreenBrightnessLevel(next);
                    else applySystemVolumeLevel(next);
                    updateHud(isBrightness, next);
                    return true;
                case MotionEvent.ACTION_UP:
                case MotionEvent.ACTION_CANCEL:
                    dragging = false;
                    ignoreTouch = false;
                    hideHudSoon();
                    return true;
                default:
                    return true;
            }
        }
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
        } else if (requestCode == REQ_FEATURE_PERM) {
            notifyWebPermissionsUpdated();
            flushPendingNotifications();
            updateKeepAliveService();
        } else if (requestCode == REQ_STARTUP_PERMS) {
            notifyWebPermissionsUpdated();
            flushPendingNotifications();
            updateKeepAliveService();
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

    interface PullBlocker {
        boolean isBlocked();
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
        private PullBlocker pullBlocker;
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

        void setShouldBlockPull(PullBlocker b) {
            pullBlocker = b;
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
            if (pullBlocker != null && pullBlocker.isBlocked()) return false;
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
