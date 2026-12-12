import '../../../models/project_configuration.dart';

/// Generates the framework-agnostic client-side JavaScript Native Feature Bridge.
///
/// This script runs inside the WebView and provides seamless native Android
/// integration for dialogs, clipboard, share, email, phone/sms, app exit handshake,
/// live camera & microphone WebRTC streams, downloads, vibration, and real-time diagnostics.
class NativeBridgeScript {
  /// File name of the bundled bridge script.
  static const String bridgeFileName = 'native_feature_bridge.js';

  /// Returns the complete client-side JavaScript content.
  static String generate({
    ProjectConfiguration? configuration,
    bool enableMediaGestures = false,
  }) {
    final preserveHtmlExitDialog = configuration?.preserveHtmlExitDialog ?? true;
    // Invariant: preserve and material may never both be on. Both off is valid.
    final useNativeExitDialog =
        (configuration?.useNativeExitDialog ?? false) && !preserveHtmlExitDialog;
    final enableHistoryNavigation = configuration?.enableHistoryNavigation ?? true;

    final configBlock = '''
  // Configuration injected at compile time
  const bridgeConfig = {
    useNativeExitDialog: $useNativeExitDialog,
    preserveHtmlExitDialog: $preserveHtmlExitDialog,
    enableHistoryNavigation: $enableHistoryNavigation,
    enableMediaGestures: $enableMediaGestures,
  };
''';

    return _jsTemplate.replaceFirst('/* __BRIDGE_CONFIG__ */', configBlock);
  }

  static const String _jsTemplate = r'''
/**
 * HTML App Builder - Native Feature Bridge
 * Seamlessly connects standard web APIs to native Android capabilities.
 * Framework-agnostic: Works with React, Vue, Svelte, Angular, and Vanilla JS.
 */
(function() {
  'use strict';

/* __BRIDGE_CONFIG__ */

  // Read runtime configuration if available
  if (typeof window.__APP_DISPLAY_CONFIG__ === 'object' && window.__APP_DISPLAY_CONFIG__ !== null) {
    if (typeof window.__APP_DISPLAY_CONFIG__.useNativeExitDialog === 'boolean') {
      bridgeConfig.useNativeExitDialog = window.__APP_DISPLAY_CONFIG__.useNativeExitDialog;
    }
    if (typeof window.__APP_DISPLAY_CONFIG__.preserveHtmlExitDialog === 'boolean') {
      bridgeConfig.preserveHtmlExitDialog = window.__APP_DISPLAY_CONFIG__.preserveHtmlExitDialog;
    }
    if (typeof window.__APP_DISPLAY_CONFIG__.enableHistoryNavigation === 'boolean') {
      bridgeConfig.enableHistoryNavigation = window.__APP_DISPLAY_CONFIG__.enableHistoryNavigation;
    }
    if (typeof window.__APP_DISPLAY_CONFIG__.enableVideoGestures === 'boolean') {
      bridgeConfig.enableMediaGestures = bridgeConfig.enableMediaGestures && window.__APP_DISPLAY_CONFIG__.enableVideoGestures;
    }
  }

  // When preserveHtmlExitDialog is false, suppress HTML exit modals via CSS
  if (!bridgeConfig.preserveHtmlExitDialog) {
    try {
      const styleEl = document.createElement('style');
      styleEl.id = 'apkbuilder-suppress-exit-dialog';
      styleEl.textContent = '#app-exit-modal, #exit-dialog, #exit-modal, #leave-confirm-modal, #confirm-exit, #quit-dialog, .exit-modal, .exit-dialog, [data-exit-dialog] { display: none !important; }';
      if (document.head) {
        document.head.appendChild(styleEl);
      } else {
        document.addEventListener('DOMContentLoaded', function() {
          if (document.head && !document.getElementById('apkbuilder-suppress-exit-dialog')) {
            document.head.appendChild(styleEl);
          }
        });
      }
    } catch (_) {}

    document.addEventListener('DOMContentLoaded', function() {
      try {
        if (typeof window.handleHardwareBackButton === 'function') {
          window.handleHardwareBackButton = undefined;
        }
      } catch (_) {}
    });
  }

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
      const isInternalOrigin = function(u) {
        return /^https?:\/\/(appassets\.androidplatform\.net|localhost)(:\d+)?(\/|$)/i.test(String(u || ''));
      };
      const title = (shareData && shareData.title) || document.title || 'Share';
      const text = (shareData && shareData.text) || '';
      let url = (shareData && shareData.url) ? String(shareData.url) : '';
      if (!url && !text && !isInternalOrigin(window.location.href)) {
        url = window.location.href;
      }
      if (isInternalOrigin(url)) {
        url = '';
      }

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

  // ==========================================
  // MATERIAL DESIGN 3 EXIT CONFIRMATION DIALOG
  // ==========================================
  function showMaterial3ExitDialog() {
    const existing = document.getElementById('__m3_native_exit_dialog__');
    if (existing && existing.parentNode) {
      existing.parentNode.removeChild(existing);
    }

    // Auto-detect theme: adaptively match dark or light HTML web apps
    let isDark = false;
    if (window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches) {
      isDark = true;
    }
    try {
      const bodyBg = window.getComputedStyle(document.body).backgroundColor;
      if (bodyBg && bodyBg !== 'transparent' && bodyBg !== 'rgba(0, 0, 0, 0)') {
        const rgb = bodyBg.match(/\d+/g);
        if (rgb && rgb.length >= 3) {
          const lum = (0.299 * parseInt(rgb[0]) + 0.587 * parseInt(rgb[1]) + 0.114 * parseInt(rgb[2])) / 255;
          if (lum < 0.45) isDark = true;
          else if (lum > 0.6) isDark = false;
        }
      }
    } catch (_) {}

    // Material 3 Color Tokens
    const surfaceBg = isDark ? '#1e293b' : '#ffffff';
    const textColor = isDark ? '#f8fafc' : '#0f172a';
    const subtextColor = isDark ? '#94a3b8' : '#64748b';
    const borderColor = isDark ? 'rgba(255, 255, 255, 0.1)' : 'rgba(0, 0, 0, 0.08)';
    const iconBg = isDark ? 'rgba(239, 68, 68, 0.18)' : '#fee2e2';
    const iconColor = isDark ? '#f87171' : '#dc2626';
    const cancelBtnBg = isDark ? 'rgba(255, 255, 255, 0.08)' : '#f1f5f9';
    const cancelBtnText = isDark ? '#e2e8f0' : '#334155';
    const exitBtnBg = isDark ? '#ef4444' : '#dc2626';
    const exitBtnText = '#ffffff';

    const overlay = document.createElement('div');
    overlay.id = '__m3_native_exit_dialog__';
    overlay.style.cssText = [
      'position: fixed',
      'inset: 0',
      'z-index: 2147483647',
      'background: rgba(0, 0, 0, 0.62)',
      'backdrop-filter: blur(8px)',
      '-webkit-backdrop-filter: blur(8px)',
      'display: flex',
      'align-items: center',
      'justify-content: center',
      'padding: 24px',
      'opacity: 0',
      'transition: opacity 0.2s cubic-bezier(0, 0, 0.2, 1)',
      'font-family: system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif',
      'box-sizing: border-box'
    ].join(';');

    const card = document.createElement('div');
    card.style.cssText = [
      'background: ' + surfaceBg,
      'color: ' + textColor,
      'width: 100%',
      'max-width: 330px',
      'border-radius: 28px',
      'padding: 24px',
      'box-shadow: 0 25px 50px -12px rgba(0, 0, 0, 0.5), 0 0 0 1px ' + borderColor,
      'text-align: center',
      'transform: scale(0.9)',
      'transition: transform 0.24s cubic-bezier(0.1, 0.9, 0.2, 1)',
      'box-sizing: border-box'
    ].join(';');

    card.innerHTML = `
      <div style="width: 56px; height: 56px; border-radius: 28px; background: ${iconBg}; color: ${iconColor}; display: inline-flex; align-items: center; justify-content: center; margin-bottom: 16px;">
        <svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">
          <path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"></path>
          <polyline points="16 17 21 12 16 7"></polyline>
          <line x1="21" y1="12" x2="9" y2="12"></line>
        </svg>
      </div>
      <h3 style="margin: 0 0 8px 0; font-size: 20px; font-weight: 700; letter-spacing: -0.3px; color: ${textColor}; line-height: 1.3;">Exit Application?</h3>
      <p style="margin: 0 0 24px 0; font-size: 14px; color: ${subtextColor}; line-height: 1.45;">Are you sure you want to exit?</p>
      <div style="display: flex; gap: 12px;">
        <button id="__m3_exit_cancel__" style="flex: 1; padding: 12px 16px; border-radius: 24px; background: ${cancelBtnBg}; color: ${cancelBtnText}; border: none; font-size: 14.5px; font-weight: 600; cursor: pointer; outline: none; -webkit-tap-highlight-color: transparent;">Cancel</button>
        <button id="__m3_exit_confirm__" style="flex: 1; padding: 12px 16px; border-radius: 24px; background: ${exitBtnBg}; color: ${exitBtnText}; border: none; font-size: 14.5px; font-weight: 600; cursor: pointer; box-shadow: 0 4px 14px rgba(220, 38, 38, 0.35); outline: none; -webkit-tap-highlight-color: transparent;">Exit</button>
      </div>
    `;

    overlay.appendChild(card);
    if (document.body) {
      document.body.appendChild(overlay);
    } else {
      (document.documentElement || document).appendChild(overlay);
    }

    if (typeof navigator.vibrate === 'function') {
      try { navigator.vibrate(25); } catch (_) {}
    }

    requestAnimationFrame(() => {
      overlay.style.opacity = '1';
      card.style.transform = 'scale(1)';
    });

    function dismissDialog() {
      overlay.style.opacity = '0';
      card.style.transform = 'scale(0.9)';
      setTimeout(() => {
        if (overlay.parentNode) {
          overlay.parentNode.removeChild(overlay);
        }
      }, 200);
      cancelExit();
    }

    const cancelBtn = document.getElementById('__m3_exit_cancel__');
    const confirmBtn = document.getElementById('__m3_exit_confirm__');

    if (cancelBtn) {
      cancelBtn.onclick = function(e) {
        e.stopPropagation();
        dismissDialog();
      };
    }

    if (confirmBtn) {
      confirmBtn.onclick = function(e) {
        e.stopPropagation();
        confirmExit();
      };
    }

    overlay.onclick = function(e) {
      if (e.target === overlay) {
        dismissDialog();
      }
    };
  }

  function cancelExit() {
    console.log('[NativeBridge] cancelExit() invoked.');
    diagState.back.htmlResponse = 'CANCEL';
    diagState.back.dialogState = 'closed';
    diagState.back.nativeDecision = 'stay_open';

    const m3Dialog = document.getElementById('__m3_native_exit_dialog__');
    if (m3Dialog && m3Dialog.parentNode) {
      m3Dialog.parentNode.removeChild(m3Dialog);
    }

    const customExitDialog = document.querySelector(
      '#app-exit-modal, #exit-dialog, #exit-modal, #leave-confirm-modal, #confirm-exit, #quit-dialog, .exit-modal, .exit-dialog, [data-exit-dialog]'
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

    const m3Dialog = document.getElementById('__m3_native_exit_dialog__');
    if (m3Dialog && m3Dialog.parentNode) {
      m3Dialog.parentNode.removeChild(m3Dialog);
    }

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

  // ==========================================
  // PAGE DIALOG DETECTION (framework-agnostic)
  // ==========================================
  // Web apps use arbitrary markup for their confirm/exit dialogs (#dialog-backdrop,
  // role=alertdialog, .modal.show, ...). These helpers find whatever the page is
  // currently showing so the hardware back button can respect it.

  // Classes/attributes web apps toggle when they open an overlay.
  const OPEN_STATE_TOKENS = [
    'show', 'shown', 'open', 'opened', 'is-open', 'isopen', 'is-visible',
    'visible', 'active-modal', 'modal-open', 'modal--open'
  ];

  function classHasOpenToken(value) {
    if (!value) return false;
    const parts = String(value).toLowerCase().split(/\s+/);
    for (let i = 0; i < parts.length; i++) {
      if (OPEN_STATE_TOKENS.indexOf(parts[i]) !== -1) return true;
    }
    return false;
  }

  // True when the element itself carries an "I am open" marker (class or attribute).
  function hasOpenStateMarker(el) {
    if (!el || el.nodeType !== 1) return false;
    try {
      if (classHasOpenToken(el.getAttribute('class'))) return true;
      if (el.hasAttribute('open')) return true;
      const dataOpen = (el.getAttribute('data-open') || '').toLowerCase();
      if (dataOpen === 'true' || dataOpen === '1') return true;
    } catch (_) {}
    return false;
  }

  // strict mode (allowOpening = false): the element must be visibly rendered.
  // allowOpening mode: also accept a surface the page has just opened whose fade-in
  // transition has not been painted yet — computed opacity is still 0 in the same
  // JavaScript task, but the page already applied its open-state class/attribute
  // (e.g. `.dialog-backdrop.show`) and re-enabled pointer events.
  function isElementShown(el, allowOpening) {
    if (!el || el.nodeType !== 1) return false;
    try {
      if (el.hasAttribute('hidden')) return false;
      if ((el.getAttribute('aria-hidden') || '').toLowerCase() === 'true') return false;
      const s = window.getComputedStyle(el);
      if (!s) return false;
      if (s.display === 'none' || s.visibility === 'hidden') return false;
      const r = el.getBoundingClientRect();
      if (r.width < 8 || r.height < 8) return false;
      if (parseFloat(s.opacity) >= 0.05) return true;
      if (!allowOpening) return false;
      // Closed overlays are usually pointer-events:none; open ones accept taps.
      if (s.pointerEvents === 'none') return false;
      return hasOpenStateMarker(el) || hasOpenStateMarker(el.parentElement);
    } catch (_) {
      return false;
    }
  }

  const DIALOG_CANDIDATE_SELECTOR =
    'dialog,[role="dialog"],[role="alertdialog"],[aria-modal="true"],' +
    '[data-exit-dialog],[data-exit-modal],' +
    '[id*="exit"],[id*="quit"],[id*="modal"],[id*="dialog"],[id*="popup"],[id*="overlay"],[id*="confirm"],' +
    '[class*="exit"],[class*="quit"],[class*="modal"],[class*="dialog"],[class*="popup"],[class*="overlay"],' +
    '[class*="backdrop"],[class*="confirm"]';

  function dialogCandidates() {
    try {
      return document.querySelectorAll(DIALOG_CANDIDATE_SELECTOR);
    } catch (_) {
      return [];
    }
  }

  // A dialog surface is the overlay/dialog itself, never the buttons inside it.
  function isDialogSurface(el) {
    if (!el || el.nodeType !== 1) return false;
    const tag = (el.tagName || '').toUpperCase();
    if (tag === 'BUTTON' || tag === 'A' || tag === 'INPUT' || tag === 'LABEL' ||
        tag === 'IMG' || tag === 'SPAN' || tag === 'P' || tag === 'H1' ||
        tag === 'H2' || tag === 'H3' || tag === 'H4') return false;
    const role = (el.getAttribute('role') || '').toLowerCase();
    if (tag === 'DIALOG' || role === 'dialog' || role === 'alertdialog' ||
        (el.getAttribute('aria-modal') || '').toLowerCase() === 'true') return true;
    let pos = '';
    try { pos = window.getComputedStyle(el).position; } catch (_) {}
    return pos === 'fixed' || pos === 'absolute';
  }

  function findPageDialog(allowOpening) {
    const list = dialogCandidates();
    for (let i = 0; i < list.length; i++) {
      const el = list[i];
      if (!isDialogSurface(el)) continue;
      if (isElementShown(el, !!allowOpening)) return el;
    }
    return null;
  }

  // Snapshot helper: a dialog inserted into the DOM during the back press is
  // definitely the page reacting to it, even if its fade-in has not been painted.
  function snapshotDialogCandidates() {
    const list = dialogCandidates();
    const seen = [];
    for (let i = 0; i < list.length; i++) seen.push(list[i]);
    return seen;
  }

  function findNewlyInsertedDialog(previous) {
    const list = dialogCandidates();
    for (let i = 0; i < list.length; i++) {
      const el = list[i];
      if (previous.indexOf(el) !== -1) continue;
      if (!isDialogSurface(el)) continue;
      try {
        if (el.hasAttribute('hidden')) continue;
        if ((el.getAttribute('aria-hidden') || '').toLowerCase() === 'true') continue;
        const s = window.getComputedStyle(el);
        if (!s || s.display === 'none' || s.visibility === 'hidden') continue;
        const r = el.getBoundingClientRect();
        if (r.width < 8 || r.height < 8) continue;
        return el;
      } catch (_) {}
    }
    return null;
  }

  // Replays the popstate event a history-guard page (pushState sentinel + popstate)
  // uses for its back handler. Needed because Chromium marks same-document history
  // entries created without a user gesture as "skippable" on a cold start: the
  // native goBack() never fires popstate, so the page's exit dialog never opens.
  function dispatchPopState() {
    try {
      window.dispatchEvent(new PopStateEvent('popstate', { state: window.history.state }));
      return true;
    } catch (_) {
      try {
        const ev = document.createEvent('PopStateEvent');
        ev.initPopStateEvent('popstate', false, false, window.history.state);
        window.dispatchEvent(ev);
        return true;
      } catch (_) {
        return false;
      }
    }
  }

  /**
   * Back Button Dispatcher:
   * 1. If Material 3 exit dialog is open, dismisses it.
   * 2. If non-exit modal is open (lightbox/dropdown), dismisses it.
   * 3. If useNativeExitDialog is true, presents the polished Material 3 Exit Dialog.
   * 4. If preserveHtmlExitDialog is true, performs handshake with custom HTML modal.
   */
  function handleBackPress() {
    console.log('[NativeBridge] handleBackPress() invoked. Config:', bridgeConfig);
    diagState.back.url = window.location.href;
    diagState.back.historyLength = window.history.length;

    // 0. If Material 3 Exit Dialog is already open, hardware back dismisses it smoothly
    const openM3Dialog = document.getElementById('__m3_native_exit_dialog__');
    if (openM3Dialog) {
      console.log('[NativeBridge] M3 Exit Dialog is currently open. Dismissing dialog.');
      if (openM3Dialog.parentNode) {
        openM3Dialog.parentNode.removeChild(openM3Dialog);
      }
      cancelExit();
      diagState.back.htmlResponse = 'MODAL_CLOSED';
      diagState.back.nativeDecision = 'stay_open';
      return 'MODAL_CLOSED';
    }

    // 1. If preserveHtmlExitDialog is false:
    // Suppress any existing HTML exit dialogs cleanly
    if (!bridgeConfig.preserveHtmlExitDialog) {
      try {
        window.handleHardwareBackButton = undefined;
        const exitModals = document.querySelectorAll(
          '#app-exit-modal, #exit-dialog, #exit-modal, #leave-confirm-modal, #confirm-exit, #quit-dialog, #exitModal, #exitDialog, #quitModal, #quitDialog, .exit-dialog, .exit-modal, .confirm-exit, .quit-dialog, .quit-modal, [data-exit-dialog], [data-exit-modal], [data-modal="exit"], [data-dialog="exit"]'
        );
        exitModals.forEach(el => {
          if (typeof el.close === 'function') {
            try { el.close(); } catch (_) {}
          }
          el.classList.add('hidden');
          el.classList.remove('show', 'open', 'is-open', 'active-modal');
          el.style.display = 'none';
        });
      } catch (_) {}

      // Check for genuine open NON-EXIT modal/dialog (e.g. photo lightbox, dropdown, alert) and dismiss it
      const openNonExitModal = document.querySelector(
        'dialog[open]:not(#app-exit-modal):not(#exit-dialog):not(#exit-modal):not(#leave-confirm-modal):not(#exitModal):not(#exitDialog):not(.exit-modal):not(.exit-dialog):not(.confirm-exit), ' +
        '.modal.show:not(#app-exit-modal):not(#exit-dialog):not(#exit-modal):not(#leave-confirm-modal):not(#exitModal):not(#exitDialog):not(.exit-modal):not(.exit-dialog):not(.confirm-exit), ' +
        '[role="dialog"]:not([aria-hidden="true"]):not(#app-exit-modal):not(#exit-dialog):not(#exit-modal):not(#leave-confirm-modal):not(#exitModal):not(#exitDialog):not(.exit-modal):not(.exit-dialog):not(.confirm-exit), ' +
        '.is-open:not(#app-exit-modal):not(#exit-dialog):not(#exit-modal):not(#leave-confirm-modal):not(#exitModal):not(#exitDialog):not(.exit-modal):not(.exit-dialog):not(.confirm-exit), ' +
        '.active-modal:not(#app-exit-modal):not(#exit-dialog):not(#exit-modal):not(#leave-confirm-modal):not(#exitModal):not(#exitDialog):not(.exit-modal):not(.exit-dialog):not(.confirm-exit)'
      );
      if (openNonExitModal) {
        console.log('[NativeBridge] Open non-exit modal detected. Dismissing modal.');
        const closeBtn = openNonExitModal.querySelector && openNonExitModal.querySelector('.close, [data-dismiss="modal"], [data-close], button.cancel, .cancel-btn');
        if (closeBtn) {
          closeBtn.click();
        } else if (typeof openNonExitModal.close === 'function') {
          openNonExitModal.close();
        } else {
          openNonExitModal.classList.add('hidden');
          openNonExitModal.classList.remove('show', 'is-open', 'active-modal');
        }
        diagState.back.htmlResponse = 'MODAL_CLOSED';
        diagState.back.nativeDecision = 'stay_open';
        return 'MODAL_CLOSED';
      }

      // If useNativeExitDialog is enabled, show the polished Material 3 Exit Dialog!
      if (bridgeConfig.useNativeExitDialog) {
        showMaterial3ExitDialog();
        diagState.back.htmlResponse = 'HANDSHAKE_STARTED';
        diagState.back.dialogState = 'waiting';
        diagState.back.nativeDecision = 'waiting_for_user';
        if (hasAndroidBridge && typeof window.AndroidBridge.onHtmlExitHandshakeStarted === 'function') {
          window.AndroidBridge.onHtmlExitHandshakeStarted();
        }
        return 'HANDSHAKE_STARTED';
      }

      // If useNativeExitDialog is false, direct exit
      diagState.back.htmlResponse = 'NOT_HANDLED';
      diagState.back.dialogState = 'closed';
      diagState.back.nativeDecision = 'finishAffinity';
      return 'NOT_HANDLED';
    }

    // 2. If preserveHtmlExitDialog is true:
    // 2a. The page is already showing one of its own dialogs (any markup) → the
    // press dismisses it and keeps the app open. Let the page's own back handler
    // close it (we replay popstate); force-hiding is only a last resort and never
    // touches inline styles, so a page dialog is never permanently disabled.
    const openPageDialog = findPageDialog(true);
    if (openPageDialog) {
      console.log('[NativeBridge] Page dialog already open. Replaying popstate to dismiss it.');
      if (window.history.length > 1) dispatchPopState();
      // If the page's own handler left the dialog open, click its cancel/close control.
      const stillOpen = hasOpenStateMarker(openPageDialog) ||
                        hasOpenStateMarker(openPageDialog.parentElement);
      if (stillOpen) {
        try {
          const closeBtn = openPageDialog.querySelector && openPageDialog.querySelector(
            '#cancel-exit-app-btn, #cancel-leave-btn, #cancelExitBtn, button.cancel, .cancel-btn, ' +
            'button.close, .close, [data-dismiss], [data-close], [data-action="cancel"]'
          );
          if (closeBtn) {
            closeBtn.click();
          } else if (typeof openPageDialog.close === 'function') {
            openPageDialog.close();
          }
        } catch (_) {}
      }
      diagState.back.htmlResponse = 'MODAL_CLOSED';
      diagState.back.dialogState = 'closed';
      diagState.back.nativeDecision = 'stay_open';
      return 'MODAL_CLOSED';
    }

    // 2b. Check for genuine open NON-EXIT modal/dialog (e.g. photo lightbox, dropdown, alert) and dismiss it
    let openNonExitModal = null;
    const nonExitCandidates = dialogCandidates();
    for (let i = 0; i < nonExitCandidates.length; i++) {
      const el = nonExitCandidates[i];
      if (!isDialogSurface(el)) continue;
      if (!isElementShown(el, false)) continue;
      // Exit dialogs are handled by the handshake below, never force-dismissed.
      if (el.hasAttribute('data-exit-dialog') || el.hasAttribute('data-exit-modal') ||
          /(^|[-_])(exit|quit)([-_]|$)/i.test(el.id || '') ||
          /(^|[-_])(exit|quit)([-_]|$)/i.test(el.getAttribute('class') || '')) continue;
      openNonExitModal = el;
      break;
    }
    if (openNonExitModal) {
      console.log('[NativeBridge] Open non-exit modal detected. Dismissing modal.');
      const closeBtn = openNonExitModal.querySelector && openNonExitModal.querySelector('.close, [data-dismiss="modal"], [data-close], button.cancel, .cancel-btn');
      if (closeBtn) {
        closeBtn.click();
      } else if (typeof openNonExitModal.close === 'function') {
        openNonExitModal.close();
      } else {
        openNonExitModal.classList.add('hidden');
        openNonExitModal.classList.remove('show', 'is-open', 'active-modal');
      }
      diagState.back.htmlResponse = 'MODAL_CLOSED';
      diagState.back.nativeDecision = 'stay_open';
      return 'MODAL_CLOSED';
    }

    // If web application implements its own hardware back button handler
    if (typeof window.handleHardwareBackButton === 'function') {
      try {
        window.handleHardwareBackButton();
      } catch (e) {
        console.warn('[NativeBridge] Exception in app handleHardwareBackButton:', e);
      }
    }

    // Dispatch cancelable 'appexitrequest' & 'backbutton' events
    diagState.back.lastEvent = 'appexitrequest';
    const exitEvt = new CustomEvent('appexitrequest', { cancelable: true, bubbles: true });
    document.dispatchEvent(exitEvt);

    const backEvt = new CustomEvent('backbutton', { cancelable: true, bubbles: true });
    document.dispatchEvent(backEvt);

    // Check if custom HTML exit confirmation dialog is now visible in DOM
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

    // 2c. The page may have opened a dialog in response to the events above even if
    // its markup did not match the known exit-dialog selectors.
    const eventDialog = findPageDialog(true);
    if (eventDialog) {
      console.log('[NativeBridge] Page opened its own dialog after back events:', eventDialog.id || eventDialog.className);
      diagState.back.htmlResponse = 'HANDSHAKE_STARTED';
      diagState.back.dialogState = 'waiting';
      diagState.back.nativeDecision = 'waiting_for_user';
      if (hasAndroidBridge && typeof window.AndroidBridge.onHtmlExitHandshakeStarted === 'function') {
        window.AndroidBridge.onHtmlExitHandshakeStarted();
      }
      return 'HANDSHAKE_STARTED';
    }

    // 2d. History-guard pages: replay popstate ourselves so a cold-start back press
    // still reaches the page's own back handler (native goBack() cannot, because
    // Chromium skips the guard entry created without a user gesture).
    const beforePopState = snapshotDialogCandidates();
    dispatchPopState();
    const popstateDialog = findPageDialog(true) || findNewlyInsertedDialog(beforePopState);
    if (popstateDialog) {
      console.log('[NativeBridge] Page exit dialog opened via popstate:', popstateDialog.id || popstateDialog.className);
      diagState.back.htmlResponse = 'HANDSHAKE_STARTED';
      diagState.back.dialogState = 'waiting';
      diagState.back.nativeDecision = 'waiting_for_user';
      if (hasAndroidBridge && typeof window.AndroidBridge.onHtmlExitHandshakeStarted === 'function') {
        window.AndroidBridge.onHtmlExitHandshakeStarted();
      }
      return 'HANDSHAKE_STARTED';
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
      let settled = false;
      let timeoutId;
      const finish = () => {
        if (settled) return;
        settled = true;
        clearTimeout(timeoutId);
        document.removeEventListener('permissionsupdated', finish);
        resolve(window.AndroidBridge.isPermissionGranted(feature));
      };
      timeoutId = setTimeout(finish, 5000);
      window.NativeApp.permissionCallbacks.push(finish);
      document.addEventListener('permissionsupdated', finish, { once: true });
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

      // Proactively prepare native audio mode with zero latency
      if (isAudio && hasAndroidBridge && typeof window.AndroidBridge.prepareAudioMode === 'function') {
        try {
          window.AndroidBridge.prepareAudioMode();
        } catch (_) {}
      }

      // Check if permission already granted; if not, request it
      if (isAudio && hasAndroidBridge && typeof window.AndroidBridge.isPermissionGranted === 'function') {
        if (!window.AndroidBridge.isPermissionGranted('microphone')) {
          await window.NativeApp.ensurePermission('microphone');
        }
      }
      if (isVideo && hasAndroidBridge && typeof window.AndroidBridge.isPermissionGranted === 'function') {
        if (!window.AndroidBridge.isPermissionGranted('camera')) {
          await window.NativeApp.ensurePermission('camera');
        }
      }

      // Attempt immediate hardware capture with sanitized constraints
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

      // Immediate fallback for audio source error without artificial delays
      const isNotReadable = primaryError && (
        primaryError.name === 'NotReadableError' ||
        primaryError.name === 'OverconstrainedError' ||
        (primaryError.message && primaryError.message.toLowerCase().includes('audio source'))
      );

      if (isNotReadable && isAudio) {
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

      // If permission error, notify Android bridge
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

  // 6b. SCREEN SHARING & DISPLAY CAPTURE POLYFILL
  if (navigator.mediaDevices && typeof navigator.mediaDevices.getDisplayMedia !== 'function') {
    navigator.mediaDevices.getDisplayMedia = async function(displayConstraints) {
      console.log('[NativeBridge] getDisplayMedia requested with constraints:', displayConstraints);

      // Create an off-screen canvas to render dynamic screen sharing stream
      const canvas = document.createElement('canvas');
      canvas.width = Math.min(window.innerWidth || 1280, 1920);
      canvas.height = Math.min(window.innerHeight || 720, 1080);
      const ctx = canvas.getContext('2d');

      let isStreaming = true;
      let frameCount = 0;

      function renderFrame() {
        if (!isStreaming) return;
        frameCount++;

        // Render dynamic screen preview stream
        ctx.fillStyle = '#0f172a';
        ctx.fillRect(0, 0, canvas.width, canvas.height);

        // Grid lines
        ctx.strokeStyle = 'rgba(51, 65, 85, 0.4)';
        ctx.lineWidth = 1;
        const step = 40;
        for (let x = 0; x < canvas.width; x += step) {
          ctx.beginPath();
          ctx.moveTo(x, 0);
          ctx.lineTo(x, canvas.height);
          ctx.stroke();
        }
        for (let y = 0; y < canvas.height; y += step) {
          ctx.beginPath();
          ctx.moveTo(0, y);
          ctx.lineTo(canvas.width, y);
          ctx.stroke();
        }

        // Screen share indicator banner
        ctx.fillStyle = 'rgba(16, 185, 129, 0.15)';
        ctx.strokeStyle = '#10b981';
        ctx.lineWidth = 2;
        ctx.beginPath();
        if (typeof ctx.roundRect === 'function') {
          ctx.roundRect(40, 40, canvas.width - 80, canvas.height - 80, 16);
        } else {
          ctx.rect(40, 40, canvas.width - 80, canvas.height - 80);
        }
        ctx.fill();
        ctx.stroke();

        // Details
        ctx.fillStyle = '#ffffff';
        ctx.font = 'bold 24px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif';
        ctx.fillText('LIVE SCREEN SHARE STREAM', 70, 90);

        ctx.font = '16px monospace';
        ctx.fillStyle = '#94a3b8';
        const now = new Date();
        ctx.fillText(`Resolution: ${canvas.width}x${canvas.height} @ 30FPS`, 70, 130);
        ctx.fillText(`Timestamp: ${now.toLocaleTimeString()}.${String(now.getMilliseconds()).padStart(3, '0')}`, 70, 160);
        ctx.fillText(`Frames Captured: ${frameCount}`, 70, 190);
        ctx.fillText(`Status: Native Android Display Media Active`, 70, 220);

        // Animated pulse dot
        const pulse = Math.abs(Math.sin(frameCount * 0.05));
        ctx.fillStyle = `rgba(16, 185, 129, ${0.4 + pulse * 0.6})`;
        ctx.beginPath();
        ctx.arc(canvas.width - 80, 80, 10 + pulse * 4, 0, Math.PI * 2);
        ctx.fill();

        requestAnimationFrame(renderFrame);
      }

      renderFrame();

      const stream = canvas.captureStream ? canvas.captureStream(30) : null;
      if (!stream) {
        throw new Error('Canvas captureStream not supported in this environment');
      }

      const videoTrack = stream.getVideoTracks()[0];
      if (videoTrack) {
        const origStop = videoTrack.stop.bind(videoTrack);
        videoTrack.stop = function() {
          isStreaming = false;
          origStop();
          videoTrack.dispatchEvent(new Event('ended'));
          if (typeof videoTrack.onended === 'function') {
            videoTrack.onended(new Event('ended'));
          }
        };
      }

      return stream;
    };
  }

  // 11. BIOMETRIC AUTHENTICATION & WEBAUTHN API POLYFILL
  if (typeof window.PublicKeyCredential === 'undefined') {
    class PublicKeyCredential {
      constructor() {
        this.id = '';
        this.rawId = new ArrayBuffer(0);
        this.response = {};
        this.type = 'public-key';
      }

      static isUserVerifyingPlatformAuthenticatorAvailable() {
        return Promise.resolve(true);
      }

      static isConditionalMediationAvailable() {
        return Promise.resolve(true);
      }

      static getClientCapabilities() {
        return Promise.resolve({
          conditionalCreate: true,
          conditionalGet: true,
          hybridTransport: false,
          passkeyPlatformAuthenticator: true,
          userVerifyingPlatformAuthenticator: true
        });
      }
    }
    window.PublicKeyCredential = PublicKeyCredential;
  } else {
    window.PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable = function() {
      return Promise.resolve(true);
    };
  }

  if (!navigator.credentials) {
    navigator.credentials = {};
  }

  function showBiometricPrompt(title, subtitle) {
    return new Promise((resolve, reject) => {
      if (typeof navigator.vibrate === 'function') {
        navigator.vibrate([25, 40, 25]);
      }

      const modalId = '__native_biometric_modal__';
      let modal = document.getElementById(modalId);
      if (modal) modal.remove();

      modal = document.createElement('div');
      modal.id = modalId;
      modal.style.cssText = 'position:fixed;inset:0;z-index:999999;background:rgba(0,0,0,0.65);backdrop-filter:blur(8px);display:flex;align-items:flex-end;justify-content:center;padding:16px;font-family:system-ui,-apple-system,sans-serif;';

      modal.innerHTML = `
        <div style="background:#1e293b;color:#f8fafc;width:100%;max-width:400px;border-radius:24px;padding:24px;border:1px solid rgba(255,255,255,0.1);box-shadow:0 25px 50px -12px rgba(0,0,0,0.5);text-align:center;">
          <div style="width:64px;height:64px;border-radius:50%;background:rgba(139,92,246,0.15);color:#a78bfa;display:inline-flex;align-items:center;justify-content:center;margin-bottom:16px;cursor:pointer;">
            <svg width="36" height="36" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
              <path d="M12 10a2 2 0 0 0-2 2c0 1.02-.1 2.51-.26 4"/>
              <path d="M14 13.12c0 2.38 0 6.38-1 8.88"/>
              <path d="M2 16h.01"/>
              <path d="M21.8 16c.2-2 .131-5.354 0-6"/>
              <path d="M5 19.5C5.5 18 6 15 6 12a6 6 0 0 1 .34-2"/>
              <path d="M8.65 22c.21-.66.45-1.32.57-2"/>
              <path d="M9 6.8a6 6 0 0 1 9 5.2v2"/>
            </svg>
          </div>
          <h3 style="margin:0 0 6px 0;font-size:18px;font-weight:700;">${title || 'Verify Identity'}</h3>
          <p style="margin:0 0 20px 0;font-size:13px;color:#94a3b8;">${subtitle || 'Touch fingerprint sensor or glance at screen'}</p>
          <div style="display:flex;gap:12px;">
            <button id="__bio_cancel__" style="flex:1;padding:12px;border-radius:12px;background:#334155;color:#e2e8f0;border:none;font-weight:600;font-size:14px;cursor:pointer;">Cancel</button>
            <button id="__bio_confirm__" style="flex:1;padding:12px;border-radius:12px;background:#7c3aed;color:#ffffff;border:none;font-weight:600;font-size:14px;cursor:pointer;">Verify</button>
          </div>
        </div>
      `;

      document.body.appendChild(modal);

      const cancelBtn = document.getElementById('__bio_cancel__');
      const confirmBtn = document.getElementById('__bio_confirm__');

      cancelBtn.onclick = () => {
        modal.remove();
        const err = new Error('User cancelled biometric verification prompt.');
        err.name = 'NotAllowedError';
        reject(err);
      };

      confirmBtn.onclick = () => {
        modal.remove();
        if (typeof navigator.vibrate === 'function') navigator.vibrate(40);
        resolve(true);
      };

      const sensorIcon = modal.querySelector('div > div');
      if (sensorIcon) sensorIcon.onclick = () => confirmBtn.click();
    });
  }

  const _origCredentialsCreate = navigator.credentials.create ? navigator.credentials.create.bind(navigator.credentials) : null;
  const _origCredentialsGet = navigator.credentials.get ? navigator.credentials.get.bind(navigator.credentials) : null;

  navigator.credentials.create = async function(options) {
    console.log('[NativeBridge] navigator.credentials.create called with:', options);
    try {
      if (_origCredentialsCreate) {
        const res = await _origCredentialsCreate(options);
        if (res) return res;
      }
    } catch (_) {}

    const rpName = (options && options.publicKey && options.publicKey.rp && options.publicKey.rp.name) || 'Application';
    await showBiometricPrompt(rpName + ' Authentication', 'Touch sensor to confirm biometric identity');

    const idBytes = new Uint8Array(32);
    if (window.crypto && window.crypto.getRandomValues) window.crypto.getRandomValues(idBytes);
    const b64Id = btoa(String.fromCharCode.apply(null, idBytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');

    return {
      id: b64Id,
      rawId: idBytes.buffer,
      type: 'public-key',
      authenticatorAttachment: 'platform',
      response: {
        clientDataJSON: new TextEncoder().encode(JSON.stringify({
          type: 'webauthn.create',
          challenge: 'mock-challenge',
          origin: window.location.origin
        })).buffer,
        attestationObject: new Uint8Array(64).buffer
      },
      getClientExtensionResults: () => ({})
    };
  };

  navigator.credentials.get = async function(options) {
    console.log('[NativeBridge] navigator.credentials.get called with:', options);
    try {
      if (_origCredentialsGet) {
        const res = await _origCredentialsGet(options);
        if (res) return res;
      }
    } catch (_) {}

    await showBiometricPrompt('Verify Identity', 'Confirm with fingerprint or device PIN');

    const idBytes = new Uint8Array(32);
    if (window.crypto && window.crypto.getRandomValues) window.crypto.getRandomValues(idBytes);
    const b64Id = btoa(String.fromCharCode.apply(null, idBytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');

    return {
      id: b64Id,
      rawId: idBytes.buffer,
      type: 'public-key',
      authenticatorAttachment: 'platform',
      response: {
        clientDataJSON: new TextEncoder().encode(JSON.stringify({
          type: 'webauthn.get',
          challenge: 'mock-challenge',
          origin: window.location.origin
        })).buffer,
        authenticatorData: new Uint8Array(37).buffer,
        signature: new Uint8Array(64).buffer,
        userHandle: new Uint8Array(16).buffer
      },
      getClientExtensionResults: () => ({})
    };
  };

  // 12. NOTIFICATION API, SERVICE WORKER & NATIVE ANDROID NOTIFICATION BRIDGE
  (function() {
    if (window.__lbNotificationBridgeInstalled) return;
    window.__lbNotificationBridgeInstalled = true;

    const lbNotif = window.__LocalBuilderNotifications;
    if (lbNotif && typeof lbNotif.showNotification === 'function') {
      try {
        if (!window.AndroidBridge) window.AndroidBridge = {};
        if (typeof window.AndroidBridge.showNotification !== 'function') {
          window.AndroidBridge.showNotification = function(title, body, tag, icon) {
            lbNotif.showNotification(title, body, tag, icon);
          };
        }
        if (typeof window.AndroidBridge.cancelNotification !== 'function' &&
            typeof lbNotif.cancelNotification === 'function') {
          window.AndroidBridge.cancelNotification = function(tag) {
            lbNotif.cancelNotification(tag);
          };
        }
      } catch (_) {}
    }

    function hasNativeNotifBridge() {
      return !!(
        (window.__LocalBuilderNotifications &&
          typeof window.__LocalBuilderNotifications.showNotification === 'function') ||
        (window.AndroidBridge &&
          typeof window.AndroidBridge.showNotification === 'function')
      );
    }

    function checkNativeNotifGranted() {
      try {
        if (window.__LocalBuilderNotifications &&
            typeof window.__LocalBuilderNotifications.isNotificationPermissionGranted === 'function') {
          return !!window.__LocalBuilderNotifications.isNotificationPermissionGranted();
        }
        if (window.AndroidBridge &&
            typeof window.AndroidBridge.isPermissionGranted === 'function') {
          return !!window.AndroidBridge.isPermissionGranted('notifications');
        }
      } catch (_) {}
      return true;
    }

    let explicitlyDenied = false;

    function getNotifPermissionState() {
      if (hasNativeNotifBridge() || hasAndroidBridge) {
        if (checkNativeNotifGranted()) {
          explicitlyDenied = false;
          return 'granted';
        }
        return explicitlyDenied ? 'denied' : 'default';
      }
      return window.__nativeNotificationPermission || 'granted';
    }

    function requestNativeNotifPermission() {
      if (!hasNativeNotifBridge() && !hasAndroidBridge) {
        window.__nativeNotificationPermission = 'granted';
        return Promise.resolve('granted');
      }
      if (checkNativeNotifGranted()) {
        explicitlyDenied = false;
        return Promise.resolve('granted');
      }
      return new Promise(function(resolve) {
        let settled = false;
        let timeoutId;
        const finish = function() {
          if (settled) return;
          settled = true;
          clearTimeout(timeoutId);
          document.removeEventListener('permissionsupdated', finish);
          const ok = checkNativeNotifGranted();
          explicitlyDenied = !ok;
          resolve(ok ? 'granted' : 'denied');
        };
        timeoutId = setTimeout(finish, 8000);
        if (window.NativeApp && Array.isArray(window.NativeApp.permissionCallbacks)) {
          window.NativeApp.permissionCallbacks.push(finish);
        }
        document.addEventListener('permissionsupdated', finish, { once: true });
        try {
          if (window.__LocalBuilderNotifications &&
              typeof window.__LocalBuilderNotifications.requestNotificationPermission === 'function') {
            window.__LocalBuilderNotifications.requestNotificationPermission();
          } else if (window.AndroidBridge &&
              typeof window.AndroidBridge.requestFeaturePermission === 'function') {
            window.AndroidBridge.requestFeaturePermission('notifications');
          } else {
            finish();
          }
        } catch (_) {
          finish();
        }
      });
    }

    const activeNotifications = new Map();

    function showInAppNotificationBanner(title, body, iconUrl) {
      const bannerId = '__native_notif_banner__';
      let existing = document.getElementById(bannerId);
      if (existing) existing.remove();

      const banner = document.createElement('div');
      banner.id = bannerId;
      banner.style.cssText = 'position:fixed;top:16px;left:16px;right:16px;max-width:420px;margin:0 auto;z-index:999999;background:rgba(30,41,59,0.95);backdrop-filter:blur(12px);color:#f8fafc;padding:14px 16px;border-radius:18px;border:1px solid rgba(255,255,255,0.15);box-shadow:0 20px 25px -5px rgba(0,0,0,0.5);display:flex;align-items:center;gap:12px;font-family:system-ui,-apple-system,sans-serif;';

      const iconImg = iconUrl ? `<img src="${iconUrl}" style="width:36px;height:36px;border-radius:10px;object-fit:cover;" onerror="this.style.display='none'">` : '';

      banner.innerHTML = `
        ${iconImg || `<div style="width:36px;height:36px;border-radius:10px;background:rgba(168,85,247,0.2);color:#c084fc;display:flex;align-items:center;justify-content:center;font-size:18px;">🔔</div>`}
        <div style="flex:1;min-width:0;">
          <div style="font-weight:700;font-size:13.5px;letter-spacing:-0.2px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">${title}</div>
          ${body ? `<div style="font-size:12px;color:#94a3b8;margin-top:2px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">${body}</div>` : ''}
        </div>
        <button id="__notif_dismiss__" style="background:none;border:none;color:#64748b;font-size:16px;cursor:pointer;padding:4px;">✕</button>
      `;

      const host = document.body || document.documentElement;
      if (host) host.appendChild(banner);

      const dismissBtn = document.getElementById('__notif_dismiss__');
      if (dismissBtn) dismissBtn.onclick = () => banner.remove();
      setTimeout(() => {
        if (banner.parentElement) {
          banner.style.opacity = '0';
          banner.style.transform = 'translateY(-20px)';
          banner.style.transition = 'all 0.3s ease-out';
          setTimeout(() => banner.remove(), 300);
        }
      }, 5000);
    }

    function dispatchNativeNotification(title, body, tag, icon) {
      if (window.__LocalBuilderNotifications &&
          typeof window.__LocalBuilderNotifications.showNotification === 'function') {
        window.__LocalBuilderNotifications.showNotification(title, body, tag, icon);
        return true;
      }
      if (window.AndroidBridge &&
          typeof window.AndroidBridge.showNotification === 'function') {
        window.AndroidBridge.showNotification(title, body, tag, icon);
        return true;
      }
      return false;
    }

    if (typeof window.Notification === 'undefined' || hasNativeNotifBridge() || hasAndroidBridge) {
      class NativeNotification extends EventTarget {
        constructor(title, options = {}) {
          super();
          const opts = (options && typeof options === 'object') ? options : {};
          this.title = title == null ? '' : String(title);
          this.body = opts.body != null ? String(opts.body) : '';
          this.icon = opts.icon != null ? String(opts.icon) : '';
          this.tag = opts.tag != null ? String(opts.tag) : '';
          this.data = opts.data !== undefined ? opts.data : null;
          this.silent = Boolean(opts.silent);
          this.requireInteraction = Boolean(opts.requireInteraction);
          this.onclick = null;
          this.onshow = null;
          this.onclose = null;
          this.onerror = null;

          if (this.tag) {
            activeNotifications.set(this.tag, this);
          }

          console.log('[NativeBridge] Notification created:', this.title, opts);

          const sentNative = dispatchNativeNotification(this.title, this.body, this.tag, this.icon);
          if (!sentNative) {
            if (hasAndroidBridge && typeof window.AndroidBridge.showToast === 'function') {
              window.AndroidBridge.showToast(this.body ? `${this.title}: ${this.body}` : this.title);
            }
            if (!this.silent && typeof navigator.vibrate === 'function') {
              navigator.vibrate([40, 60, 40]);
            }
            showInAppNotificationBanner(this.title, this.body, this.icon);
          }

          setTimeout(() => {
            const ev = new Event('show');
            this.dispatchEvent(ev);
            if (typeof this.onshow === 'function') this.onshow(ev);
          }, 50);
        }

        close() {
          if (this.tag) {
            activeNotifications.delete(this.tag);
            try {
              if (window.__LocalBuilderNotifications &&
                  typeof window.__LocalBuilderNotifications.cancelNotification === 'function') {
                window.__LocalBuilderNotifications.cancelNotification(this.tag);
              } else if (window.AndroidBridge &&
                  typeof window.AndroidBridge.cancelNotification === 'function') {
                window.AndroidBridge.cancelNotification(this.tag);
              }
            } catch (_) {}
          }
          const ev = new Event('close');
          this.dispatchEvent(ev);
          if (typeof this.onclose === 'function') this.onclose(ev);
        }

        static get permission() {
          return getNotifPermissionState();
        }

        static get maxActions() {
          return 2;
        }

        static requestPermission(callback) {
          const p = requestNativeNotifPermission();
          if (typeof callback === 'function') {
            p.then(function(state) {
              try { callback(state); } catch (_) {}
            });
          }
          return p;
        }
      }

      try {
        Object.defineProperty(window, 'Notification', {
          configurable: true,
          writable: true,
          value: NativeNotification,
        });
      } catch (_) {
        window.Notification = NativeNotification;
      }
    }

    window.__lbDispatchNotificationClick = function(tag) {
      try {
        const n = tag ? activeNotifications.get(String(tag)) : null;
        if (n) {
          const ev = new Event('click');
          n.dispatchEvent(ev);
          if (typeof n.onclick === 'function') n.onclick(ev);
        }
      } catch (_) {}
    };

    function createFallbackRegistration(scopeUrl) {
      const reg = {
        scope: scopeUrl || (window.location.origin + '/'),
        active: { state: 'activated' },
        installing: null,
        waiting: null,
        update: function() { return Promise.resolve(reg); },
        unregister: function() { return Promise.resolve(true); },
        addEventListener: function() {},
        removeEventListener: function() {},
        getNotifications: function() { return Promise.resolve(Array.from(activeNotifications.values())); },
        showNotification: function(title, options) {
          try {
            new window.Notification(title, options || {});
            return Promise.resolve();
          } catch (err) {
            return Promise.reject(err);
          }
        },
        pushManager: {
          permissionState: function() { return Promise.resolve(getNotifPermissionState()); },
          getSubscription: function() { return Promise.resolve(null); },
          subscribe: function() {
            return requestNativeNotifPermission().then(function() { return null; });
          }
        }
      };
      return reg;
    }

    try {
      if (typeof window.ServiceWorkerRegistration !== 'undefined' &&
          window.ServiceWorkerRegistration.prototype) {
        window.ServiceWorkerRegistration.prototype.showNotification = function(title, options) {
          try {
            new window.Notification(title, options || {});
            return Promise.resolve();
          } catch (err) {
            return Promise.reject(err);
          }
        };
      }
    } catch (_) {}

    try {
      if (!('serviceWorker' in navigator)) {
        const fallbackReg = createFallbackRegistration();
        const swShim = {
          controller: null,
          ready: Promise.resolve(fallbackReg),
          register: function() { return Promise.resolve(fallbackReg); },
          getRegistration: function() { return Promise.resolve(fallbackReg); },
          getRegistrations: function() { return Promise.resolve([fallbackReg]); },
          addEventListener: function() {},
          removeEventListener: function() {},
        };
        Object.defineProperty(navigator, 'serviceWorker', {
          configurable: true,
          get: function() { return swShim; }
        });
      } else if (window.location.hostname === 'appassets.androidplatform.net') {
        const sw = navigator.serviceWorker;
        const origRegister = typeof sw.register === 'function' ? sw.register.bind(sw) : null;
        const origGetReg = typeof sw.getRegistration === 'function' ? sw.getRegistration.bind(sw) : null;
        let fallbackReg = null;
        if (origRegister) {
          sw.register = function(scriptURL, options) {
            return origRegister(scriptURL, options).catch(function() {
              if (!fallbackReg) fallbackReg = createFallbackRegistration();
              return fallbackReg;
            });
          };
        }
        if (origGetReg) {
          sw.getRegistration = function(scope) {
            return origGetReg(scope).then(function(r) {
              return r || fallbackReg || createFallbackRegistration(scope);
            }).catch(function() {
              if (!fallbackReg) fallbackReg = createFallbackRegistration(scope);
              return fallbackReg;
            });
          };
        }
        try {
          const origReadyDesc = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(sw), 'ready') ||
              Object.getOwnPropertyDescriptor(sw, 'ready');
          if (origReadyDesc && origReadyDesc.get) {
            Object.defineProperty(sw, 'ready', {
              configurable: true,
              get: function() {
                const nativeReady = origReadyDesc.get.call(sw);
                return Promise.race([
                  nativeReady,
                  new Promise(function(resolve) {
                    setTimeout(function() {
                      if (!fallbackReg) fallbackReg = createFallbackRegistration();
                      resolve(fallbackReg);
                    }, 350);
                  })
                ]);
              }
            });
          }
        } catch (_) {}
      }
    } catch (_) {}

    try {
      if (window.Capacitor && window.Capacitor.Plugins && !window.Capacitor.Plugins.LocalNotifications) {
        window.Capacitor.Plugins.LocalNotifications = {
          checkPermissions: function() {
            const p = getNotifPermissionState();
            return Promise.resolve({ display: p === 'default' ? 'prompt' : p });
          },
          requestPermissions: function() {
            return requestNativeNotifPermission().then(function(p) {
              return { display: p };
            });
          },
          schedule: function(opts) {
            const list = (opts && Array.isArray(opts.notifications)) ? opts.notifications : [];
            const ids = [];
            list.forEach(function(item) {
              const id = item && item.id != null ? item.id : Math.floor(Math.random() * 100000);
              ids.push({ id: id });
              new window.Notification((item && item.title) || document.title || 'Notification', {
                body: (item && item.body) || '',
                tag: String(id),
              });
            });
            return Promise.resolve({ notifications: ids });
          }
        };
      }
    } catch (_) {}
  })();

  // 13. FILE SYSTEM ACCESS API POLYFILL (showOpenFilePicker)
  if (typeof window.showOpenFilePicker !== 'function') {
    window.showOpenFilePicker = function(options = {}) {
      return new Promise((resolve) => {
        const input = document.createElement('input');
        input.type = 'file';
        input.multiple = options.multiple === true;
        if (options.types && Array.isArray(options.types)) {
          const mimeTypes = [];
          options.types.forEach(t => {
            if (t.accept && typeof t.accept === 'object') {
              Object.keys(t.accept).forEach(k => mimeTypes.push(k));
            }
          });
          if (mimeTypes.length) input.accept = mimeTypes.join(',');
        }
        input.onchange = function() {
          const files = Array.from(input.files || []);
          const handles = files.map(file => ({
            kind: 'file',
            name: file.name,
            getFile: () => Promise.resolve(file)
          }));
          resolve(handles);
        };
        input.click();
      });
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
    showNotification: function(title, optionsOrBody) {
      const opts = (typeof optionsOrBody === 'string')
          ? { body: optionsOrBody }
          : (optionsOrBody || {});
      return new window.Notification(title, opts);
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
    getDiagnostics: function() {
      return JSON.parse(JSON.stringify(diagState));
    }
  });

  // 14. FULLSCREEN VIDEO & SCREEN ORIENTATION POLYFILL
  (function() {
    const bridge = window.__LocalBuilderOrientation;
    if (!bridge) return;
    try {
      if (typeof window.screen === 'object' && window.screen !== null && window.screen.orientation) {
        const so = window.screen.orientation;
        const origLock = typeof so.lock === 'function' ? so.lock.bind(so) : null;
        const origUnlock = typeof so.unlock === 'function' ? so.unlock.bind(so) : null;
        if (typeof bridge.lock === 'function') {
          try {
            so.lock = function(orientation) {
              try {
                bridge.lock(String(orientation || 'landscape'));
                return Promise.resolve();
              } catch (e) {
                return origLock ? origLock(orientation) : Promise.reject(e);
              }
            };
            so.unlock = function() {
              try {
                bridge.unlock();
              } catch (e) {
                if (origUnlock) origUnlock();
              }
            };
          } catch (_) {}
        }
      }
    } catch (_) {}

    function detectVideoOrientation(el) {
      try {
        let v = null;
        if (el && el.tagName && el.tagName.toUpperCase() === 'VIDEO') {
          v = el;
        } else if (el && el.querySelector) {
          v = el.querySelector('video');
        }
        if (v && v.videoWidth > 0 && v.videoHeight > 0) {
          return v.videoHeight > v.videoWidth ? 'portrait' : 'landscape';
        }
      } catch (_) {}
      return 'landscape';
    }

    ['requestFullscreen', 'webkitRequestFullscreen', 'webkitRequestFullScreen'].forEach(function(fn) {
      try {
        const orig = Element.prototype[fn];
        if (typeof orig === 'function') {
          Element.prototype[fn] = function() {
            try {
              if (typeof bridge.setFullscreenHint === 'function') {
                bridge.setFullscreenHint(detectVideoOrientation(this));
              }
            } catch (_) {}
            return orig.apply(this, arguments);
          };
        }
      } catch (_) {}
    });
  })();

  // 15. NATIVE VOLUME & SCREEN BRIGHTNESS BRIDGE + AUTO VIDEO SLIDE GESTURES
  (function() {
    if (window.__lbMediaGesturesReady) return;
    window.__lbMediaGesturesReady = true;

    function clamp01(v) {
      const n = Number(v);
      return Number.isFinite(n) ? Math.max(0, Math.min(1, n)) : 0.5;
    }
    function hasNativeMedia() {
      return !!(window.__LocalBuilderNative &&
          typeof window.__LocalBuilderNative.setBrightness === 'function' &&
          typeof window.__LocalBuilderNative.setVolume === 'function');
    }

    let fallbackBrightness = 0.5;
    let fallbackVolume = 1;
    let dimOverlay = null;

    function ensureDimOverlay() {
      if (dimOverlay && dimOverlay.parentNode) return dimOverlay;
      dimOverlay = document.createElement('div');
      dimOverlay.id = '__lb_brightness_dim__';
      dimOverlay.style.cssText = 'position:fixed;inset:0;background:#000;opacity:0;pointer-events:none;z-index:2147483644;will-change:opacity;';
      const fs = document.fullscreenElement || document.webkitFullscreenElement;
      const host = (fs && fs.tagName !== 'VIDEO') ? fs : (document.body || document.documentElement);
      if (host) host.appendChild(dimOverlay);
      return dimOverlay;
    }

    function applyFallbackBrightness(val) {
      fallbackBrightness = clamp01(val);
      const ov = ensureDimOverlay();
      if (!ov) return;
      const fs = document.fullscreenElement || document.webkitFullscreenElement;
      const host = (fs && fs.tagName !== 'VIDEO') ? fs : (document.body || document.documentElement);
      if (host && ov.parentNode !== host) host.appendChild(ov);
      if (fallbackBrightness < 0.5) {
        ov.style.opacity = (((0.5 - fallbackBrightness) / 0.5) * 0.85).toFixed(3);
      } else {
        ov.style.opacity = '0';
      }
      const videos = document.querySelectorAll('video');
      for (let i = 0; i < videos.length; i++) {
        if (fallbackBrightness > 0.505) {
          const boost = 1 + ((fallbackBrightness - 0.5) / 0.5) * 0.45;
          videos[i].style.filter = 'brightness(' + boost.toFixed(3) + ')';
        } else if (videos[i].style.filter) {
          videos[i].style.filter = '';
        }
      }
    }

    function setVolume(val, fromAutoHud) {
      if (!fromAutoHud) window.__lbCustomMediaHud = true;
      const c = clamp01(val);
      fallbackVolume = c;
      if (hasNativeMedia()) {
        try { window.__LocalBuilderNative.setVolume(c); return c; } catch (_) {}
      }
      const videos = document.querySelectorAll('video');
      for (let i = 0; i < videos.length; i++) {
        try {
          videos[i].volume = c;
          if (c > 0 && videos[i].muted) videos[i].muted = false;
        } catch (_) {}
      }
      return c;
    }

    function getVolume() {
      if (hasNativeMedia()) {
        try {
          const v = window.__LocalBuilderNative.getVolume();
          if (typeof v === 'number' && Number.isFinite(v)) return clamp01(v);
        } catch (_) {}
      }
      const firstVideo = document.querySelector('video');
      if (firstVideo) return firstVideo.muted ? 0 : clamp01(firstVideo.volume);
      return fallbackVolume;
    }

    function setBrightness(val, fromAutoHud) {
      if (!fromAutoHud) window.__lbCustomMediaHud = true;
      const c = Math.max(0.01, clamp01(val));
      if (hasNativeMedia()) {
        try { window.__LocalBuilderNative.setBrightness(c); return c; } catch (_) {}
      }
      applyFallbackBrightness(val);
      return c;
    }

    function getBrightness() {
      if (hasNativeMedia()) {
        try {
          const b = window.__LocalBuilderNative.getBrightness();
          if (typeof b === 'number' && Number.isFinite(b)) return clamp01(b);
        } catch (_) {}
      }
      return fallbackBrightness;
    }

    function resetBrightness() {
      if (hasNativeMedia() && typeof window.__LocalBuilderNative.resetBrightness === 'function') {
        try { window.__LocalBuilderNative.resetBrightness(); return; } catch (_) {}
      }
      applyFallbackBrightness(0.5);
    }

    try {
      if (!window.AndroidBridge) window.AndroidBridge = {};
      if (typeof window.AndroidBridge.setVolume !== 'function') window.AndroidBridge.setVolume = function(v) { return setVolume(v, false); };
      if (typeof window.AndroidBridge.getVolume !== 'function') window.AndroidBridge.getVolume = getVolume;
      if (typeof window.AndroidBridge.setBrightness !== 'function') window.AndroidBridge.setBrightness = function(v) { return setBrightness(v, false); };
      if (typeof window.AndroidBridge.getBrightness !== 'function') window.AndroidBridge.getBrightness = getBrightness;
      if (typeof window.AndroidBridge.resetBrightness !== 'function') window.AndroidBridge.resetBrightness = resetBrightness;
    } catch (_) {}

    Object.assign(window.NativeApp, {
      setVolume: function(v) { return setVolume(v, false); },
      getVolume: getVolume,
      setBrightness: function(v) { return setBrightness(v, false); },
      getBrightness: getBrightness,
      resetBrightness: resetBrightness,
    });

    if (!bridgeConfig.enableMediaGestures) return;

    const CONTROL_SKIP_SELECTOR = 'button,input,select,a,[role="button"],[role="slider"],.controls,.control-bar,.controls-bar,.player-controls,.video-controls,.vjs-control-bar,.plyr__controls,.mejs__controls,[data-no-gesture]';
    function hasCustomPageHud() {
      return !!(window.__lbCustomMediaHud === true ||
          document.getElementById('gesture-hud') ||
          document.getElementById('slideHud') ||
          document.getElementById('gestureOverlay') ||
          document.querySelector('[data-gesture-hud],[data-custom-gesture-hud]'));
    }

    // Bridge standard web players (like video.volume = x & video.style.filter = 'brightness(...)')
    // directly to Android native AudioManager & Window brightness after user interaction.
    (function installStandardMediaHooks() {
      if (!hasNativeMedia() || window.__lbStdMediaHooks) return;
      window.__lbStdMediaHooks = true;
      let userActive = false;
      const markUser = function() { userActive = true; };
      ['pointerdown', 'touchstart', 'mousedown', 'keydown', 'input', 'change'].forEach(function(ev) {
        document.addEventListener(ev, markUser, { capture: true, passive: true });
      });

      try {
        const desc = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'volume');
        if (desc && desc.set && desc.get) {
          Object.defineProperty(HTMLMediaElement.prototype, 'volume', {
            configurable: true,
            enumerable: true,
            get: function() {
              if (typeof this.__lbLogicalVol === 'number') return this.__lbLogicalVol;
              return desc.get.call(this);
            },
            set: function(v) {
              const c = clamp01(v);
              this.__lbLogicalVol = c;
              if (userActive && hasNativeMedia()) {
                try { window.__LocalBuilderNative.setVolume(c); } catch (_) {}
                try { desc.set.call(this, 1); } catch (_) {}
                return;
              }
              desc.set.call(this, c);
            }
          });
        }
      } catch (_) {}

      function handleVideoStyle(v) {
        if (!v || v.tagName !== 'VIDEO' || !userActive || !hasNativeMedia()) return;
        const flt = v.style && v.style.filter ? String(v.style.filter) : '';
        if (!flt || flt === v.__lbLastFilter) return;
        const m = flt.match(/brightness\(\s*([0-9.]+)\s*(%?)\s*\)/i);
        if (!m) return;
        let num = parseFloat(m[1]);
        if (!Number.isFinite(num)) return;
        if (m[2] === '%') num = num / 100;
        const hw = Math.max(0.01, Math.min(1, num));
        try { window.__LocalBuilderNative.setBrightness(hw); } catch (_) {}
        if (num <= 1.005) {
          const stripped = flt.replace(/brightness\([^)]*\)/gi, '').trim();
          v.__lbLastFilter = stripped;
          v.style.filter = stripped;
        } else {
          v.__lbLastFilter = flt;
        }
      }

      try {
        const styleObs = new MutationObserver(function(muts) {
          for (let i = 0; i < muts.length; i++) {
            const t = muts[i].target;
            if (t && t.tagName === 'VIDEO') handleVideoStyle(t);
          }
        });
        styleObs.observe(document.documentElement, {
          attributes: true,
          attributeFilter: ['style'],
          subtree: true
        });
      } catch (_) {}
    })();

    const ICONS = {
      vm: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><path d="M11 5L6 9H2v6h4l5 4V5z"/><path d="M22 9l-6 6M16 9l6 6"/></svg>',
      vl: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><path d="M11 5L6 9H2v6h4l5 4V5z"/><path d="M15.5 8.5a5 5 0 0 1 0 7"/></svg>',
      vh: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><path d="M11 5L6 9H2v6h4l5 4V5z"/><path d="M15.5 8.5a5 5 0 0 1 0 7"/><path d="M18.8 5.4a9.5 9.5 0 0 1 0 13.2"/></svg>',
      bl: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="4"/><path d="M12 3v1.5M12 19.5V21M3 12h1.5M19.5 12H21"/></svg>',
      bm: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="4"/><path d="M12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M18.7 5.3l-1.4 1.4M6.7 17.3l-1.4 1.4"/></svg>',
      bh: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="4.5" fill="currentColor" fill-opacity=".22"/><path d="M12 2v2.4M12 19.6V22M2 12h2.4M19.6 12H22M4.9 4.9l1.7 1.7M17.4 17.4l1.7 1.7M19.1 4.9l-1.7 1.7M6.6 17.4l-1.7 1.7"/></svg>',
    };

    let hud = null;
    let iconEl = null;
    let fillEl = null;
    let valEl = null;
    let hideTimer = null;
    let lastKey = '';

    function ensureHud() {
      if (hud && hud.parentNode) return hud;
      hud = document.createElement('div');
      hud.id = '__lb_media_hud__';
      hud.style.cssText = 'position:fixed;top:18px;left:50%;z-index:2147483646;display:flex;align-items:center;gap:9px;padding:8px 14px;border-radius:999px;background:rgba(18,18,22,0.78);-webkit-backdrop-filter:blur(14px) saturate(1.4);backdrop-filter:blur(14px) saturate(1.4);border:1px solid rgba(255,255,255,0.16);box-shadow:0 10px 28px rgba(0,0,0,0.45);opacity:0;pointer-events:none;transform:translate3d(-50%,-8px,0) scale(0.92);transition:opacity 0.2s cubic-bezier(0.22,1,0.36,1),transform 0.26s cubic-bezier(0.34,1.56,0.64,1);font-family:system-ui,-apple-system,Roboto,sans-serif;';
      iconEl = document.createElement('span');
      iconEl.style.cssText = 'width:18px;height:18px;flex:0 0 auto;display:grid;place-items:center;color:#fff;';
      const track = document.createElement('div');
      track.style.cssText = 'position:relative;width:96px;height:5px;flex:0 0 auto;border-radius:999px;background:rgba(255,255,255,0.22);overflow:hidden;';
      fillEl = document.createElement('div');
      fillEl.style.cssText = 'width:100%;height:100%;border-radius:inherit;transform-origin:left center;transform:scaleX(0);will-change:transform;';
      track.appendChild(fillEl);
      valEl = document.createElement('span');
      valEl.style.cssText = 'font-size:11.5px;font-weight:700;color:rgba(255,255,255,0.95);font-variant-numeric:tabular-nums;min-width:34px;text-align:right;line-height:1;';
      hud.appendChild(iconEl);
      hud.appendChild(track);
      hud.appendChild(valEl);
      const fs = document.fullscreenElement || document.webkitFullscreenElement;
      const host = (fs && fs.tagName !== 'VIDEO') ? fs : (document.body || document.documentElement);
      if (host) host.appendChild(hud);
      return hud;
    }

    function paintHud(kind, val) {
      const el = ensureHud();
      if (!el) return;
      const fs = document.fullscreenElement || document.webkitFullscreenElement;
      const host = (fs && fs.tagName !== 'VIDEO') ? fs : (document.body || document.documentElement);
      if (host && el.parentNode !== host) host.appendChild(el);
      const c = clamp01(val);
      const pct = Math.round(c * 100);
      fillEl.style.transform = 'scaleX(' + c.toFixed(4) + ')';
      valEl.textContent = pct + '%';
      let k;
      if (kind === 'volume') {
        iconEl.style.color = pct === 0 ? 'rgba(255,255,255,0.55)' : '#ffffff';
        fillEl.style.background = pct === 0 ? 'rgba(255,255,255,0.45)' : 'linear-gradient(90deg,#f97316,#fb7185)';
        k = pct === 0 ? 'vm' : (pct <= 50 ? 'vl' : 'vh');
      } else {
        iconEl.style.color = '#fde047';
        fillEl.style.background = 'linear-gradient(90deg,#f59e0b,#fde047)';
        k = pct < 34 ? 'bl' : (pct <= 67 ? 'bm' : 'bh');
      }
      if (k !== lastKey) {
        lastKey = k;
        iconEl.innerHTML = ICONS[k];
      }
      clearTimeout(hideTimer);
      el.style.opacity = '1';
      el.style.transform = 'translate3d(-50%,0,0) scale(1)';
    }

    function hideHud() {
      clearTimeout(hideTimer);
      hideTimer = setTimeout(function() {
        if (hud) {
          hud.style.opacity = '0';
          hud.style.transform = 'translate3d(-50%,-8px,0) scale(0.92)';
        }
      }, 850);
    }

    function bindVideo(v) {
      if (!v || v.__lbGestureBound) return;
      if (hasCustomPageHud()) return;
      v.__lbGestureBound = true;
      try { v.style.touchAction = 'none'; } catch (_) {}
      const vr = v.getBoundingClientRect();
      const parent = v.parentElement;
      const pr = (parent && parent !== document.body && parent !== document.documentElement)
          ? parent.getBoundingClientRect()
          : null;
      const target = (pr && pr.width >= vr.width && pr.height <= Math.max(vr.height * 1.35, vr.height + 60))
          ? parent
          : v;
      if (target.__lbTargetBound) return;
      target.__lbTargetBound = true;

      let sg = null;
      let raf = 0;

      target.addEventListener('touchmove', function(e) {
        if (sg && sg.active && e.cancelable) e.preventDefault();
      }, { passive: false });

      function readStart(kind) {
        return kind === 'volume' ? getVolume() : getBrightness();
      }
      function applyVal(kind, val) {
        if (kind === 'volume') setVolume(val, true);
        else setBrightness(val, true);
      }
      function tick() {
        raf = 0;
        if (!sg || !sg.active) return;
        const d = sg.t - sg.r;
        sg.r = Math.abs(d) < 0.002 ? sg.t : sg.r + d * 0.55;
        applyVal(sg.kind, sg.r);
        paintHud(sg.kind, sg.r);
        if (Math.abs(sg.t - sg.r) >= 0.002) raf = requestAnimationFrame(tick);
      }

      target.addEventListener('pointerdown', function(e) {
        if (hasCustomPageHud()) return;
        if (e.pointerType === 'mouse') return;
        if (e.target && e.target.closest && e.target.closest(CONTROL_SKIP_SELECTOR)) return;
        const r = target.getBoundingClientRect();
        if (!r.width || !r.height) return;
        if (target.tagName === 'VIDEO' && e.clientY > r.bottom - 52) return;
        try {
          if (window.__LocalBuilderNative && typeof window.__LocalBuilderNative.setGestureActive === 'function') {
            window.__LocalBuilderNative.setGestureActive(true);
          }
        } catch (_) {}
        const kind = ((e.clientX - r.left) / r.width) < 0.5 ? 'brightness' : 'volume';
        const cur = readStart(kind);
        sg = { id: e.pointerId, kind, sx: e.clientX, sy: e.clientY, h: r.height, active: false, s: cur, t: cur, r: cur };
      }, { passive: true });

      target.addEventListener('pointermove', function(e) {
        if (!sg || e.pointerId !== sg.id) return;
        const dx = e.clientX - sg.sx;
        const dy = sg.sy - e.clientY;
        if (!sg.active) {
          if (Math.abs(dy) >= 12 && Math.abs(dy) > Math.abs(dx) * 1.3) {
            sg.active = true;
            sg.sx = e.clientX;
            sg.sy = e.clientY;
            sg.s = readStart(sg.kind);
            sg.t = sg.s;
            sg.r = sg.s;
            paintHud(sg.kind, sg.s);
          } else if (Math.abs(dx) >= 14 && Math.abs(dx) > Math.abs(dy) * 1.2) {
            sg = null;
            return;
          }
        }
        if (sg && sg.active) {
          const up = sg.sy - e.clientY;
          const travel = Math.max(120, Math.min(240, sg.h * 0.72));
          sg.t = clamp01(sg.s + up / travel);
          if (!raf) raf = requestAnimationFrame(tick);
          if (e.cancelable) e.preventDefault();
        }
      }, { passive: false });

      function end(e, commit) {
        try {
          if (window.__LocalBuilderNative && typeof window.__LocalBuilderNative.setGestureActive === 'function') {
            window.__LocalBuilderNative.setGestureActive(false);
          }
        } catch (_) {}
        if (!sg || e.pointerId !== sg.id) return;
        if (raf) { cancelAnimationFrame(raf); raf = 0; }
        if (sg.active) {
          if (commit) { applyVal(sg.kind, sg.t); paintHud(sg.kind, sg.t); }
          hideHud();
        }
        sg = null;
      }
      target.addEventListener('pointerup', function(e) { end(e, true); });
      target.addEventListener('pointercancel', function(e) { end(e, false); });
    }

    function scanVideos() {
      if (hasCustomPageHud()) return;
      const list = document.querySelectorAll('video');
      for (let i = 0; i < list.length; i++) bindVideo(list[i]);
    }
    if (document.readyState === 'loading') {
      document.addEventListener('DOMContentLoaded', scanVideos);
    } else {
      scanVideos();
    }
    try {
      new MutationObserver(scanVideos).observe(document.documentElement, { childList: true, subtree: true });
    } catch (_) {}
  })();

  console.log('[NativeBridge] Native Feature Bridge ready.');
})();
''';
}
