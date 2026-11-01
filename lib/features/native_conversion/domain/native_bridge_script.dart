/// Generates the framework-agnostic client-side JavaScript Native Feature Bridge.
///
/// This script runs inside the WebView and provides seamless native Android
/// integration for dialogs, clipboard, share, email, phone/sms, app exit handshake,
/// live camera & microphone WebRTC streams, downloads, vibration, and real-time diagnostics.
class NativeBridgeScript {
  /// File name of the bundled bridge script.
  static const String bridgeFileName = 'native_feature_bridge.js';

  /// Returns the complete client-side JavaScript content.
  static String generate() {
    return r'''
/**
 * HTML App Builder - Native Feature Bridge
 * Seamlessly connects standard web APIs to native Android capabilities.
 * Framework-agnostic: Works with React, Vue, Svelte, Angular, and Vanilla JS.
 */
(function() {
  'use strict';

  // Detect Android Native Bridge or Capacitor availability
  const hasAndroidBridge = typeof window.AndroidBridge !== 'undefined';
  const hasCapacitor = typeof window.Capacitor !== 'undefined';
  const isNative = hasAndroidBridge || hasCapacitor;

  console.log('[NativeBridge] Initializing Native Feature Bridge. Native runtime active:', isNative);

  // Diagnostic State Store (In-memory, UI only enabled if window.__SHOW_DIAGNOSTICS__ === true)
  const diagState = {
    mic: {
      androidPerm: 'checking...',
      secureContext: window.isSecureContext === true,
      apiAvailable: !!(navigator.mediaDevices && navigator.mediaDevices.getUserMedia),
      streamResult: 'none',
      trackState: 'none',
      audioLevel: 0,
      lastError: null
    },
    cam: {
      androidPerm: 'checking...',
      apiAvailable: !!(navigator.mediaDevices && navigator.mediaDevices.getUserMedia),
      streamResult: 'none',
      trackState: 'none',
      previewResult: 'none',
      lastError: null
    },
    back: {
      url: window.location.href,
      historyLength: window.history.length,
      lastEvent: 'none',
      htmlResponse: 'none',
      nativeDecision: 'none',
      dialogState: 'closed'
    }
  };

  // 1. CLIPBOARD API POLYFILL / ENHANCEMENT
  if (!navigator.clipboard) {
    navigator.clipboard = {};
  }

  const _origWriteText = navigator.clipboard.writeText ? navigator.clipboard.writeText.bind(navigator.clipboard) : null;
  const _origReadText = navigator.clipboard.readText ? navigator.clipboard.readText.bind(navigator.clipboard) : null;

  navigator.clipboard.writeText = function(text) {
    if (hasAndroidBridge && typeof window.AndroidBridge.copyToClipboard === 'function') {
      try {
        window.AndroidBridge.copyToClipboard(String(text));
        return Promise.resolve();
      } catch (e) {
        console.warn('[NativeBridge] AndroidBridge.copyToClipboard failed, trying fallback:', e);
      }
    }
    if (_origWriteText) {
      return _origWriteText(text);
    }
    try {
      const el = document.createElement('textarea');
      el.value = String(text);
      el.style.position = 'fixed';
      el.style.left = '-9999px';
      document.body.appendChild(el);
      el.select();
      document.execCommand('copy');
      document.body.removeChild(el);
      return Promise.resolve();
    } catch (err) {
      return Promise.reject(err);
    }
  };

  navigator.clipboard.readText = function() {
    if (hasAndroidBridge && typeof window.AndroidBridge.readFromClipboard === 'function') {
      try {
        const text = window.AndroidBridge.readFromClipboard();
        return Promise.resolve(text || '');
      } catch (e) {
        console.warn('[NativeBridge] AndroidBridge.readFromClipboard failed:', e);
      }
    }
    if (_origReadText) {
      return _origReadText();
    }
    return Promise.resolve('');
  };

  // 2. WEB SHARE API POLYFILL
  if (!navigator.share) {
    navigator.share = function(shareData) {
      const title = (shareData && shareData.title) || document.title || 'Share';
      const text = (shareData && shareData.text) || '';
      const url = (shareData && shareData.url) || window.location.href;

      if (hasAndroidBridge && typeof window.AndroidBridge.share === 'function') {
        try {
          window.AndroidBridge.share(title, text, url);
          return Promise.resolve();
        } catch (e) {
          console.warn('[NativeBridge] AndroidBridge.share failed:', e);
          return Promise.reject(e);
        }
      }
      if (hasCapacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.Share) {
        return window.Capacitor.Plugins.Share.share({ title, text, url, dialogTitle: title });
      }
      return Promise.reject(new Error('Share API not supported on this device.'));
    };
  }

  // 3. VIBRATION API POLYFILL
  const _origVibrate = navigator.vibrate ? navigator.vibrate.bind(navigator) : null;
  navigator.vibrate = function(pattern) {
    let duration = 200;
    if (typeof pattern === 'number') {
      duration = pattern;
    } else if (Array.isArray(pattern) && pattern.length > 0) {
      duration = pattern[0];
    }
    if (hasAndroidBridge && typeof window.AndroidBridge.vibrate === 'function') {
      try {
        window.AndroidBridge.vibrate(duration);
        return true;
      } catch (_) {}
    }
    if (_origVibrate) {
      return _origVibrate(pattern);
    }
    return false;
  };

  // 4. CONTROLLED ASYNCHRONOUS APPLICATION EXIT HANDSHAKE
  const _origClose = window.close ? window.close.bind(window) : null;

  function cancelExit() {
    console.log('[NativeBridge] cancelExit() invoked.');
    diagState.back.htmlResponse = 'CANCEL';
    diagState.back.dialogState = 'closed';
    diagState.back.nativeDecision = 'stay_open';

    // Hide any displayed exit dialog cleanly without leaving permanent inline styles
    const customExitDialog = document.querySelector(
      '#app-exit-modal, #exit-dialog, #exit-modal, #leave-confirm-modal, #confirm-exit, #quit-dialog, [data-exit-dialog], .exit-dialog, .exit-modal, .confirm-exit'
    );
    if (customExitDialog) {
      if (typeof customExitDialog.close === 'function') {
        try { customExitDialog.close(); } catch (_) {}
      }
      customExitDialog.classList.add('hidden');
      customExitDialog.classList.remove('show', 'open', 'is-open');
    }

    if (hasAndroidBridge && typeof window.AndroidBridge.cancelExit === 'function') {
      window.AndroidBridge.cancelExit();
    }
    document.dispatchEvent(new CustomEvent('appexitcancelled', { bubbles: true }));
  }

  function confirmExit() {
    console.log('[NativeBridge] confirmExit() invoked.');
    diagState.back.htmlResponse = 'CONFIRM_EXIT';
    diagState.back.dialogState = 'closed';
    diagState.back.nativeDecision = 'finishAffinity';

    if (hasAndroidBridge && typeof window.AndroidBridge.confirmExit === 'function') {
      window.AndroidBridge.confirmExit();
      return;
    }
    if (hasAndroidBridge && typeof window.AndroidBridge.exitApp === 'function') {
      window.AndroidBridge.exitApp();
      return;
    }
    if (hasCapacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.App) {
      window.Capacitor.Plugins.App.exitApp();
      return;
    }
    if (_origClose) {
      _origClose();
    }
  }

  window.close = function() {
    confirmExit();
  };

  /**
   * Back Button Dispatcher:
   * 1. Invokes app-specific custom back handlers if defined (e.g. window.handleHardwareBackButton).
   * 2. Preserves HTML custom exit dialogs via Asynchronous Handshake (#app-exit-modal, #exit-dialog, #leave-confirm-modal).
   * 3. Native layer NEVER exits immediately!
   */
  function handleBackPress() {
    console.log('[NativeBridge] handleBackPress() invoked.');
    diagState.back.url = window.location.href;
    diagState.back.historyLength = window.history.length;

    // 1. If web application implements its own hardware back button handler (e.g. Truth or Dare)
    if (typeof window.handleHardwareBackButton === 'function') {
      try {
        window.handleHardwareBackButton();
      } catch (e) {
        console.warn('[NativeBridge] Exception in app handleHardwareBackButton:', e);
      }
    }

    // 2. Dispatch cancelable 'appexitrequest' & 'backbutton' events
    diagState.back.lastEvent = 'appexitrequest';
    const exitEvt = new CustomEvent('appexitrequest', { cancelable: true, bubbles: true });
    document.dispatchEvent(exitEvt);

    const backEvt = new CustomEvent('backbutton', { cancelable: true, bubbles: true });
    document.dispatchEvent(backEvt);

    // 3. Check if custom HTML exit confirmation dialog is now visible in DOM
    const customExitDialog = document.querySelector(
      '#app-exit-modal:not(.hidden), #exit-dialog:not(.hidden), #leave-confirm-modal:not(.hidden), ' +
      '#exit-modal:not(.hidden), #confirm-exit:not(.hidden), #quit-dialog:not(.hidden), [data-exit-dialog]:not(.hidden), ' +
      '.exit-dialog:not(.hidden), .exit-modal:not(.hidden), .confirm-exit:not(.hidden)'
    );

    if (customExitDialog) {
      console.log('[NativeBridge] Custom HTML exit dialog is visible:', customExitDialog.id || customExitDialog.className);

      // Wire up dialog buttons if not already connected
      const cancelBtns = customExitDialog.querySelectorAll(
        '#cancel-exit-app-btn, #cancel-leave-btn, button.cancel, .cancel-btn, [data-action="cancel"], #cancelExitBtn, #btnCancelExit, #exit-cancel'
      );
      cancelBtns.forEach(btn => {
        if (!btn.__hasExitHook) {
          btn.__hasExitHook = true;
          btn.addEventListener('click', function() {
            cancelExit();
          });
        }
      });

      const confirmBtns = customExitDialog.querySelectorAll(
        '#confirm-exit-app-btn, #confirm-leave-btn, button.exit, .exit-btn, button.confirm, [data-action="exit"], #confirmExitBtn, #btnConfirmExit, #exit-confirm'
      );
      confirmBtns.forEach(btn => {
        if (!btn.__hasExitHook) {
          btn.__hasExitHook = true;
          btn.addEventListener('click', function() {
            confirmExit();
          });
        }
      });

      diagState.back.htmlResponse = 'HANDSHAKE_STARTED';
      diagState.back.dialogState = 'waiting';
      diagState.back.nativeDecision = 'waiting_for_user';

      if (hasAndroidBridge && typeof window.AndroidBridge.onHtmlExitHandshakeStarted === 'function') {
        window.AndroidBridge.onHtmlExitHandshakeStarted();
      }
      return 'HANDSHAKE_STARTED';
    }

    // 4. Check for open modal/dialog that is NOT an exit dialog and close it
    const openModal = document.querySelector(
      'dialog[open]:not(#app-exit-modal):not(#exit-dialog):not(#leave-confirm-modal):not(.exit-modal), ' +
      '.modal.show:not(#app-exit-modal):not(#exit-dialog):not(#leave-confirm-modal):not(.exit-modal), ' +
      '[role="dialog"]:not([aria-hidden="true"]):not(#app-exit-modal):not(#exit-dialog):not(#leave-confirm-modal):not(.exit-modal), ' +
      '.is-open:not(#app-exit-modal):not(#exit-dialog):not(#leave-confirm-modal):not(.exit-modal), ' +
      '.active-modal:not(#app-exit-modal):not(#exit-dialog):not(#leave-confirm-modal):not(.exit-modal)'
    );
    if (openModal) {
      console.log('[NativeBridge] Open non-exit modal detected. Dismissing modal.');
      const closeBtn = openModal.querySelector('.close, [data-dismiss="modal"], [data-close], button.cancel, .cancel-btn');
      if (closeBtn) {
        closeBtn.click();
      } else if (typeof openModal.close === 'function') {
        openModal.close();
      } else {
        openModal.classList.add('hidden');
        openModal.classList.remove('show', 'is-open', 'active-modal');
      }
      diagState.back.htmlResponse = 'MODAL_CLOSED';
      diagState.back.nativeDecision = 'stay_open';
      return 'MODAL_CLOSED';
    }

    diagState.back.htmlResponse = 'NOT_HANDLED';
    return 'NOT_HANDLED';
  }

  // 5. CAMERA INTENT & FILE CAPTURE DETECTOR
  document.addEventListener('click', function(e) {
    let target = e.target;
    while (target && target !== document.body) {
      const isCameraBtn = target.id === 'source-camera-btn' || target.id === 'camera-capture-input' ||
          (target.getAttribute && target.getAttribute('capture'));
      if (isCameraBtn) {
        if (hasAndroidBridge && typeof window.AndroidBridge.setCaptureMode === 'function') {
          window.AndroidBridge.setCaptureMode();
        }
        break;
      }
      target = target.parentElement;
    }
  }, true);

  // 6. WEBRTC MEDIA PERMISSIONS & AUDIO/VIDEO STREAM WRAPPER
  window.NativeApp = window.NativeApp || {};
  window.NativeApp.permissionCallbacks = window.NativeApp.permissionCallbacks || [];
  window.NativeApp.onPermissionChanged = function() {
    console.log('[NativeBridge] onPermissionChanged received from Android.');
    const cbs = window.NativeApp.permissionCallbacks.slice();
    window.NativeApp.permissionCallbacks = [];
    cbs.forEach(cb => { try { cb(); } catch (_) {} });
    document.dispatchEvent(new CustomEvent('nativepermissionchange', { bubbles: true }));
    document.dispatchEvent(new CustomEvent('permissionsupdated', { bubbles: true }));
  };

  window.NativeApp.ensurePermission = function(feature) {
    if (!hasAndroidBridge || typeof window.AndroidBridge.isPermissionGranted !== 'function') {
      return Promise.resolve(true);
    }
    if (window.AndroidBridge.isPermissionGranted(feature)) {
      return Promise.resolve(true);
    }
    return new Promise((resolve) => {
      let timeoutId;
      const handler = () => {
        clearTimeout(timeoutId);
        // Short 150ms buffer to allow Android OS audio daemon to register new permission state
        setTimeout(() => {
          resolve(window.AndroidBridge.isPermissionGranted(feature));
        }, 150);
      };
      timeoutId = setTimeout(() => {
        resolve(window.AndroidBridge.isPermissionGranted(feature));
      }, 8000);
      window.NativeApp.permissionCallbacks.push(handler);
      if (typeof window.AndroidBridge.requestFeaturePermission === 'function') {
        window.AndroidBridge.requestFeaturePermission(feature);
      }
    });
  };

  if (navigator.mediaDevices && typeof navigator.mediaDevices.getUserMedia === 'function') {
    const _origGetUserMedia = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);

    function sanitizeConstraints(constraints) {
      if (!constraints) return { audio: true };
      const copy = {};
      if (constraints.audio) {
        if (typeof constraints.audio === 'object') {
          copy.audio = {};
          for (const k of Object.keys(constraints.audio)) {
            const val = constraints.audio[k];
            if (val === true) {
              copy.audio[k] = { ideal: true };
            } else if (val === false) {
              copy.audio[k] = { ideal: false };
            } else {
              copy.audio[k] = val;
            }
          }
        } else {
          copy.audio = true;
        }
      }
      if (constraints.video && constraints.video !== false) {
        copy.video = constraints.video;
      }
      return copy;
    }

    navigator.mediaDevices.getUserMedia = async function(constraints) {
      console.log('[NativeBridge] getUserMedia requested with constraints:', constraints);
      const isAudio = constraints && (constraints.audio === true || typeof constraints.audio === 'object');
      const isVideo = constraints && (constraints.video === true || typeof constraints.video === 'object');

      // Proactively ensure OS permission BEFORE initializing hardware capture
      // Prevents Android WebView from aborting the WebRTC stream while the system prompt is shown
      if (isAudio && hasAndroidBridge) {
        if (typeof window.AndroidBridge.prepareAudioMode === 'function') {
          window.AndroidBridge.prepareAudioMode();
        }
        await window.NativeApp.ensurePermission('microphone');
      }
      if (isVideo && hasAndroidBridge) {
        await window.NativeApp.ensurePermission('camera');
      }

      // Step A: Attempt capture with sanitized ideal constraints (softens strict AEC/NS/AGC)
      let primaryError = null;
      try {
        const sanitized = sanitizeConstraints(constraints);
        const stream = await _origGetUserMedia(sanitized);
        diagState.mic.streamResult = 'active';
        diagState.mic.lastError = null;
        return stream;
      } catch (err) {
        primaryError = err;
        console.warn('[NativeBridge] Initial getUserMedia attempt failed:', err);
      }

      // Step B: Fix for "NotReadableError: Could not start audio source"
      // If device audio HAL fails on complex constraints, wait 250ms for hardware lock release and retry with minimal { audio: true }
      const isNotReadable = primaryError && (
        primaryError.name === 'NotReadableError' ||
        primaryError.name === 'OverconstrainedError' ||
        (primaryError.message && primaryError.message.toLowerCase().includes('could not start audio source')) ||
        (primaryError.message && primaryError.message.toLowerCase().includes('audio source'))
      );

      if (isNotReadable && isAudio) {
        console.log('[NativeBridge] Retrying getUserMedia with standard audio: true fallback after 250ms cooldown...');
        await new Promise(r => setTimeout(r, 250));
        try {
          const fallbackConstraints = { audio: true };
          if (isVideo && constraints.video !== false) fallbackConstraints.video = constraints.video;
          const stream = await _origGetUserMedia(fallbackConstraints);
          diagState.mic.streamResult = 'active';
          diagState.mic.lastError = null;
          return stream;
        } catch (retryErr) {
          console.warn('[NativeBridge] Fallback getUserMedia also failed:', retryErr);
        }
      }

      // Step C: If permission error, notify Android bridge
      const isPermError = primaryError && (
        primaryError.name === 'NotAllowedError' ||
        primaryError.name === 'PermissionDeniedError' ||
        (primaryError.message && primaryError.message.toLowerCase().includes('permission'))
      );
      if (isPermError && hasAndroidBridge && typeof window.AndroidBridge.handlePermissionDenied === 'function') {
        const feature = (isAudio && !isVideo) ? 'microphone' : 'camera';
        window.AndroidBridge.handlePermissionDenied(feature);
      }

      diagState.mic.lastError = primaryError ? (primaryError.name + ': ' + primaryError.message) : 'Capture failed';
      throw primaryError;
    };
  }

  // 7. EXTERNAL LINKS (tel:, sms:, mailto:, geo:) & INTENTS
  document.addEventListener('click', function(e) {
    let target = e.target;
    while (target && target.tagName !== 'A') {
      target = target.parentElement;
    }
    if (!target || !target.href) return;

    const href = target.getAttribute('href') || '';

    // mailto:
    if (href.startsWith('mailto:')) {
      if (hasAndroidBridge && typeof window.AndroidBridge.openEmail === 'function') {
        e.preventDefault();
        const parts = href.substring(7).split('?');
        const to = parts[0] || '';
        let subject = '';
        let body = '';
        if (parts.length > 1) {
          const params = new URLSearchParams(parts[1]);
          subject = params.get('subject') || '';
          body = params.get('body') || '';
        }
        window.AndroidBridge.openEmail(to, subject, body);
        return;
      }
    }

    // tel:
    if (href.startsWith('tel:')) {
      if (hasAndroidBridge && typeof window.AndroidBridge.openDialer === 'function') {
        e.preventDefault();
        const num = href.substring(4);
        window.AndroidBridge.openDialer(num);
        return;
      }
    }

    // sms:
    if (href.startsWith('sms:')) {
      if (hasAndroidBridge && typeof window.AndroidBridge.openSms === 'function') {
        e.preventDefault();
        const parts = href.substring(4).split('?');
        const num = parts[0] || '';
        let body = '';
        if (parts.length > 1) {
          const params = new URLSearchParams(parts[1]);
          body = params.get('body') || '';
        }
        window.AndroidBridge.openSms(num, body);
        return;
      }
    }

    // geo:
    if (href.startsWith('geo:')) {
      if (hasAndroidBridge && typeof window.AndroidBridge.openGeoIntent === 'function') {
        e.preventDefault();
        window.AndroidBridge.openGeoIntent(href);
        return;
      }
    }

    // target="_blank"
    if (target.target === '_blank' && (href.startsWith('http://') || href.startsWith('https://'))) {
      if (hasAndroidBridge && typeof window.AndroidBridge.openExternalBrowser === 'function') {
        e.preventDefault();
        window.AndroidBridge.openExternalBrowser(href);
      }
    }
  }, true);

  // 8. FILE DOWNLOAD INTERCEPTION
  document.addEventListener('click', function(e) {
    let target = e.target;
    while (target && target.tagName !== 'A') {
      target = target.parentElement;
    }
    if (!target) return;

    const hasDownload = target.hasAttribute('download');
    const href = target.getAttribute('href') || '';

    if (hasDownload && (href.startsWith('data:') || href.startsWith('blob:'))) {
      if (hasAndroidBridge && typeof window.AndroidBridge.downloadBlob === 'function') {
        e.preventDefault();
        const filename = target.getAttribute('download') || 'download_' + Date.now();
        if (href.startsWith('data:')) {
          const commaIdx = href.indexOf(',');
          if (commaIdx !== -1) {
            const header = href.substring(5, commaIdx);
            const base64Data = href.substring(commaIdx + 1);
            const mimeType = header.split(';')[0] || 'application/octet-stream';
            window.AndroidBridge.downloadBlob(base64Data, filename, mimeType);
            return;
          }
        } else if (href.startsWith('blob:')) {
          fetch(href)
            .then(res => res.blob())
            .then(blob => {
              const reader = new FileReader();
              reader.onloadend = function() {
                const res = reader.result;
                const commaIdx = res.indexOf(',');
                if (commaIdx !== -1) {
                  const base64 = res.substring(commaIdx + 1);
                  window.AndroidBridge.downloadBlob(base64, filename, blob.type || 'application/octet-stream');
                }
              };
              reader.readAsDataURL(blob);
            })
            .catch(err => console.warn('[NativeBridge] Blob download error:', err));
          return;
        }
      }
    }
  }, true);

  // 9. DIAGNOSTICS OVERLAY PANEL (ONLY VISIBLE WHEN EXPLICITLY ENABLED)
  function createDiagnosticsUI() {
    // Hidden by default! Only rendered if window.__SHOW_DIAGNOSTICS__ is true.
    if (!window.__SHOW_DIAGNOSTICS__) return;
    if (document.getElementById('__native_diag_root__')) return;

    const root = document.createElement('div');
    root.id = '__native_diag_root__';
    root.style.cssText = 'position:fixed;bottom:12px;right:12px;z-index:999999;font-family:monospace;font-size:11px;';

    const btn = document.createElement('button');
    btn.id = '__native_diag_btn__';
    btn.innerHTML = '🛠️ Diag';
    btn.style.cssText = 'background:#1e293b;color:#38bdf8;border:1px solid #38bdf8;border-radius:16px;padding:6px 12px;cursor:pointer;box-shadow:0 2px 8px rgba(0,0,0,0.4);font-weight:bold;';

    const panel = document.createElement('div');
    panel.id = '__native_diag_panel__';
    panel.style.cssText = 'display:none;position:fixed;bottom:50px;right:12px;width:310px;max-height:80vh;overflow-y:auto;background:rgba(15,23,42,0.95);color:#f1f5f9;border:1px solid #0284c7;border-radius:8px;padding:12px;box-shadow:0 8px 24px rgba(0,0,0,0.6);backdrop-filter:blur(6px);';

    btn.onclick = function() {
      panel.style.display = panel.style.display === 'none' ? 'block' : 'none';
    };

    root.appendChild(btn);
    root.appendChild(panel);
    if (document.body) {
      document.body.appendChild(root);
    } else {
      document.addEventListener('DOMContentLoaded', () => document.body.appendChild(root));
    }
  }

  // 10. PUBLIC NATIVE API
  Object.assign(window.NativeApp, {
    isNative: isNative,
    exit: confirmExit,
    confirmExit: confirmExit,
    cancelExit: cancelExit,
    requestAppExit: handleBackPress,
    share: navigator.share,
    copy: navigator.clipboard.writeText,
    vibrate: navigator.vibrate,
    handleBackPress: handleBackPress,
    showToast: function(message) {
      if (hasAndroidBridge && typeof window.AndroidBridge.showToast === 'function') {
        window.AndroidBridge.showToast(String(message));
      } else {
        console.log('[NativeToast]', message);
      }
    },
    checkPermission: function(feature) {
      if (hasAndroidBridge && typeof window.AndroidBridge.checkPermissionStatus === 'function') {
        return window.AndroidBridge.checkPermissionStatus(String(feature));
      }
      return 'granted';
    },
    requestPermission: function(feature) {
      if (hasAndroidBridge && typeof window.AndroidBridge.requestFeaturePermission === 'function') {
        window.AndroidBridge.requestFeaturePermission(String(feature));
      }
    },
    onPermissionChanged: function() {
      if (typeof window.NativeApp.onPermissionChanged === 'function') {
        window.NativeApp.onPermissionChanged();
      }
    },
    getDiagnostics: function() {
      return JSON.parse(JSON.stringify(diagState));
    }
  });

  console.log('[NativeBridge] Native Feature Bridge ready.');
})();
''';
  }
}
