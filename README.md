# 🚀 HTML App Builder

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20macOS-blue)](#platform-support)
[![Architecture](https://img.shields.io/badge/Architecture-Clean%20%2B%20Riverpod-teal)](#architecture)
[![Privacy](https://img.shields.io/badge/Privacy-100%25%20Offline%20%E2%80%A2%20Zero%20Telemetry-success)](#security--privacy-guarantees)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](#license)

**HTML App Builder** is a powerful, 100% offline-first studio application built with Flutter that transforms web projects (HTML5, CSS3, JavaScript, WebAssembly, Single Page Applications, and ZIP archives) into production-ready native Android packages (**APK** and **AAB**) directly on your device.

No build servers, no cloud queues, no token configurations, and no external toolchain dependencies required. Everything—from static AST code analysis, binary manifest rewriting, adaptive icon generation, to cryptographic APK signing—runs locally with complete privacy and zero data leakage.

---

## 🌟 Key Features

### ⚡ 1. Direct On-Device Native Build Engine
- **Zero Toolchain Overhead**: Generates production-ready APKs and AABs directly using a hardened, optimized Capacitor 8 Android runtime template (`capacitor_base_runtime.apk`).
- **Dynamic Binary AXML Compiler**: Directly patches compiled binary `AndroidManifest.xml` (AXML) archives without needing Gradle or Android SDK on the device:
  - Custom Package Identifier (`com.example.myapp`)
  - Application Display Name
  - Version Code & Version Name
  - Screen Orientation (Auto-rotate, Portrait, Landscape)
  - Injected runtime & install-time Android permissions
- **Pure-Dart APK Cryptographic Signer**: Supports standard Android **v1 (JAR signing)** and **v2/v3 (APK Signature Scheme)** schemes using RSA-SHA256, producing installable APKs accepted by all modern Android devices (Android 5.0 through Android 15+).
- **Direct APK Download & Installation**: Save compiled APKs with sanitized naming (`AppName_v1.0.0.apk`) or install directly on-device with zero friction.

### 🔍 2. 100% Offline Deterministic Code Scanner
- **Fast, Zero-Network Analysis**: Completely independent of cloud AI or remote APIs. Runs locally using deterministic AST scanners and regex pattern matchers.
- **Biometric Authentication (Universal Android 6.0 to 15+ Support)**:
  - Detects WebAuthn (`navigator.credentials`, `PublicKeyCredential`), `@aparajita/capacitor-biometric-auth`, `BiometricAuth`, and fingerprint APIs.
  - Automatically pairs modern `android.permission.USE_BIOMETRIC` (Android 9+) with legacy `android.permission.USE_FINGERPRINT` (Android 6.0–8.1) to guarantee fingerprint and biometric hardware works on all devices without security exceptions.
- **Push & System Notifications (Android 13+ Support)**:
  - Detects `Notification.requestPermission`, `new Notification`, `PushNotifications.*`, `LocalNotifications.*`, and Web Push Service Workers.
  - Automatically injects mandatory `android.permission.POST_NOTIFICATIONS` along with `android.permission.WAKE_LOCK` (for background notification processing) and `android.permission.VIBRATE`.
- **Hardware & Web API Detection**:
  - **Camera**: `navigator.mediaDevices.getUserMedia({ video: true })`, `Camera.getPhoto`, and `<input capture="camera">`
  - **Microphone**: Audio recording streams and Web Audio API (`RECORD_AUDIO` and `MODIFY_AUDIO_SETTINGS`)
  - **Geolocation**: GPS location tracking (`ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`)
  - **Storage & Gallery**: Direct file pickers, media photos, and downloads (`READ_MEDIA_IMAGES`, `READ_EXTERNAL_STORAGE`)
  - **Device & Haptics**: Vibration patterns, network status, wake lock, and clipboard access.

### 🎨 3. Modern Adaptive Icon Studio
- **Edge-to-Edge Adaptive Icons**: Generates full Android 8.0+ adaptive icon suites (`mipmap-anydpi-v26/ic_launcher.xml`) with separate foreground (`ic_launcher_foreground.png`) and background (`ic_launcher_background.png`) layers.
- **Safe Zone Geometry (72% Safe Canvas)**: Ensures icon artwork and text are never clipped on circular (Pixel), squircle (Samsung), or rounded rectangle (OnePlus/Xiaomi) launcher masks.
- **Smart Autocrop Engine**: Automatically detects and trims unwanted transparent outer padding and solid borders, ensuring imported icons look crisp and centered.
- **Full Density Suite**: Computes high-fidelity bicubic-filtered icons across all standard Android densities:
  - `mipmap-mdpi` (48px legacy / 108dp adaptive)
  - `mipmap-hdpi` (72px legacy / 162dp adaptive)
  - `mipmap-xhdpi` (96px legacy / 216dp adaptive)
  - `mipmap-xxhdpi` (144px legacy / 324dp adaptive)
  - `mipmap-xxxhdpi` (192px legacy / 432dp adaptive)
  - Circular masked variants (`ic_launcher_round.png`)

### 🎛️ 4. Modern UI & Unified Features Studio
- **Electric Orange Modern Palette**: Polished `#FF7A00` accent theme, dark/light surface modes, and crisp 1px borders.
- **Floating Dock Navigation**: Floating bottom navigation bar with fluid 260ms transitions and system bar inset protection (`SafeArea(bottom: true)`).
- **Unified Features & Permissions Studio**: Consolidates native features, Android permissions, and Capacitor plugins into a single, intuitive multi-tab management screen.
- **Hardware Back Button & Exit Handshake**:
  - Handles browser back navigation history (`window.history.back()`).
  - Preserves custom HTML modal exit dialogs without prematurely killing the host activity.
  - Optional native Material 3 exit confirmation dialog.

### 🔐 5. Keystore Management & Build Cache Control
- **Built-in Keystore Generator**: Generates industry-standard RSA (2048/4096-bit) and EC PKCS#12 / JKS signing profiles.
- **Secure Credentials Storage**: Passwords and private credentials encrypted via `flutter_secure_storage`.
- **Storage & Build Cache Sandboxing**: View local app directory path and safely purge temporary compilation and unpacking caches with one click.
- **Zip-Slip & Path Traversal Protection**: Complete sanitization of archive imports prevents directory traversal attacks.

---

## 🏗️ Architecture

```
┌────────────────────────────────────────────────────────────────────────┐
│                          PRESENTATION LAYER                            │
│  Dashboard │ Project Import │ Build Studio │ Customization │ Settings  │
│                (Riverpod State Notifiers & Providers)                  │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
┌───────────────────────────────────▼────────────────────────────────────┐
│                           BUSINESS LOGIC LAYER                         │
│  ProjectImportService │ CodeAnalyzerService │ NativeConversionRepo     │
│  PermissionEngine     │ AppIconGenerator    │ CapacitorGenerator       │
│  LocalBuildEngine     │ AxmlModifier        │ ApkSignerService         │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
┌───────────────────────────────────▼────────────────────────────────────┐
│                        DATA & INFRASTRUCTURE LAYER                     │
│  SQLite Database (AppDb) │ SecureStorage (Keys) │ LocalFileSystem      │
│  Pure-Dart Zip/APK       │ Cryptography Engine  │ Base Runtime APK     │
└────────────────────────────────────────────────────────────────────────┘
```

### 📁 Project Directory Structure

```text
lib/
├── main.dart                                # Application entry point & theme initialization
├── core/
│   ├── config/                              # Global app theme and design tokens
│   ├── database/                            # SQLite database schema and migrations
│   ├── filesystem/                          # Sandboxed local directory manager & cache cleaner
│   ├── logging/                             # Unified diagnostic logger
│   └── security/                            # Secure keystore storage & ZIP traversal validation
├── features/
│   ├── ai_permissions/                      # Offline permission analyzer & unified features screen
│   ├── build_engine/                        # Local packaging engine, binary AXML patcher & dialogs
│   ├── capacitor_generator/                 # Capacitor 8 native project generator
│   ├── code_analyzer/                       # HTML/JS static AST & regex permission detector
│   ├── customization/                       # App branding, icon autocrop & density generator
│   ├── dashboard/                           # Main dashboard & project overview
│   ├── native_conversion/                   # Web-to-native API compatibility mappings
│   ├── permission_manager/                  # Android permission registry & selector
│   ├── plugin_manager/                      # Capacitor plugin definitions & registry
│   ├── project_import/                      # ZIP & folder project importer
│   ├── project_manager/                     # Project lifecycle management & project cards
│   ├── settings/                            # App preferences, theme switch & cache manager
│   └── signing_manager/                     # Keystore manager & v1/v2/v3 APK signer
├── models/                                  # Immutable data models
├── repositories/                            # Data access repositories
└── shared/                                  # Reusable widgets and Riverpod providers
```

---

## 🚀 Getting Started

### Prerequisites
- **Flutter SDK**: `^3.11.3` or later
- **Dart SDK**: `^3.0.0` or later
- **Android Studio / Command-Line Tools** (Optional: only needed if developing the Flutter app itself)

### Installation & Setup

1. **Clone the repository:**
   ```bash
   git clone https://github.com/your-username/local_web_apkbuilder.git
   cd local_web_apkbuilder
   ```

2. **Install Flutter dependencies:**
   ```bash
   flutter pub get
   ```

3. **Verify codebase integrity:**
   ```bash
   flutter analyze
   ```

4. **Run automated test suite:**
   ```bash
   flutter test
   ```

5. **Launch the application:**
   ```bash
   # Run on connected Android device / emulator
   flutter run -d android

   # Run on desktop (Windows)
   flutter run -d windows
   ```

---

## 📖 How to Build an HTML App to APK

1. **Import Your Project**:
   - Tap **"Import Project"** on the Dashboard.
   - Choose a directory or a `.zip` archive containing your HTML, CSS, and JavaScript files (ensure an `index.html` exists in the root or public folder).
2. **Review Code Analysis & Permissions**:
   - The engine automatically scans your code for hardware usage (Camera, Microphone, Biometrics, Notifications, Geolocation, Storage).
   - Review and toggle Android permissions in the Unified Features & Permissions Studio.
3. **Customize App Details**:
   - Configure App Name, Android Package ID (`com.yourname.app`), Version Code, and Version Name.
   - Select display mode (Default / Fullscreen) and screen orientation (Auto-rotate, Portrait, Landscape).
   - Pick a custom **App Icon** (PNG/JPG/WEBP)—the generator will automatically format and generate all adaptive mipmap densities.
4. **Build & Sign**:
   - Open **Build Studio**.
   - Select your target build type (**APK** or **AAB**) and signing profile (**Debug** or **Custom Release Keystore**).
   - Tap **"Build APK"** to watch the real-time build progress.
5. **Install, Download or Share**:
   - Once completed, install the APK directly on your device, download it directly to your device storage, or share it via email, Drive, or messaging apps.

---

## 🧪 Testing

The project maintains comprehensive unit, widget, and integration test coverage (**63 of 63 tests passing**):

```bash
# Run all tests
flutter test

# Run code analyzer tests (including biometrics and push notifications)
flutter test test/code_analyzer_test.dart

# Run native conversion & plugin compatibility tests
flutter test test/native_conversion_test.dart

# Run icon generation and adaptive mipmap tests
flutter test test/app_icon_generator_test.dart test/output_apk_icon_verification_test.dart

# Run binary AXML modification tests
flutter test test/axml_modifier_test.dart test/axml_inspect_test.dart

# Run build engine packaging and signing tests
flutter test test/build_engine_test.dart

# Run UI and widget integration tests
flutter test test/widget_test.dart
```

---

## 🛡️ Security & Privacy Guarantees

- **100% Offline • Zero Telemetry**: Source code, assets, and generated credentials remain strictly on your local device.
- **Untrusted Code Execution Boundary**: Analyzed HTML and JavaScript code is never evaluated or executed during the analysis/build stage.
- **Encrypted Keystore Storage**: Signing keys and passwords are encrypted and isolated using Android Keystore / OS Keyring backing.
- **Zip-Slip Hardened**: Built-in canonical path validation blocks malicious zip archives containing path traversal payloads (`../`).

---

## 📄 License

This project is licensed under the [MIT License](LICENSE).
