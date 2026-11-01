# 🚀 HTML App Builder

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20macOS-blue)](#platform-support)
[![Architecture](https://img.shields.io/badge/Architecture-Clean%20%2B%20Riverpod-teal)](#architecture)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](#license)

**HTML App Builder** is a powerful, offline-first studio application built with Flutter that transforms any web project (HTML5, CSS3, JavaScript, WebAssembly, single-page applications, and ZIP archives) into production-ready native Android packages (**APK** and **AAB**) directly on your device.

No remote build servers, no cloud queues, and no external toolchain dependencies required. Everything—from static code analysis, binary manifest rewriting, adaptive icon generation, to cryptographic APK signing—runs 100% locally with complete privacy and zero data leakage.

---

## 🌟 Key Features

### ⚡ 1. Direct On-Device Native Build Engine
- **Zero Toolchain Overhead**: Generates production-ready APKs and AABs directly using a hardened, optimized Capacitor 8 Android runtime template (`capacitor_base_runtime.apk`).
- **Dynamic Binary AXML Merger**: Directly patches the compiled binary `AndroidManifest.xml` (AXML) in the APK archive:
  - Custom Package Identifier (`com.example.myapp`)
  - App Version Name & Version Code
  - Application Display Name
  - Dynamic runtime & install-time Android permissions
- **Pure-Dart APK Cryptographic Signer**: Supports standard Android **v1 (JAR signing)** and **v2 (APK Signature Scheme v2)** schemes using RSA-SHA256, producing installable APKs accepted by all modern Android devices (Android 5.0 through Android 15+).
- **Optional Gradle Toolchain Fallback**: Automatically discovers and invokes local Gradle tasks when available in environments with a full Android SDK installed.

### 🎨 2. Modern App Branding & Adaptive Icon Studio
- **Edge-to-Edge Adaptive Icons**: Generates full Android 8.0+ adaptive icon suites (`mipmap-anydpi-v26/ic_launcher.xml`) with separate foreground (`ic_launcher_foreground.png`) and background (`ic_launcher_background.png`) layers.
- **Smart Autocrop Engine**: Automatically detects and trims unwanted transparent outer padding and solid white/light border frames, ensuring icons fill the launcher tile edge-to-edge.
- **Full Density Suite**: Computes high-fidelity bicubic-filtered icons across all standard Android densities:
  - `mipmap-mdpi` (48px legacy / 108dp adaptive)
  - `mipmap-hdpi` (72px legacy / 162dp adaptive)
  - `mipmap-xhdpi` (96px legacy / 216dp adaptive)
  - `mipmap-xxhdpi` (144px legacy / 324dp adaptive)
  - `mipmap-xxxhdpi` (192px legacy / 432dp adaptive)
  - Circular masked variants (`ic_launcher_round.png`)
- **In-App Branding Switcher**: Choose from 3 pre-built premium modern launcher icon styles for the builder app itself:
  1. ⚡ **Electric Fusion** (Midnight Obsidian & Cyber Neon Cyan)
  2. 🛡️ **Cyber Shield** (Deep Emerald & Solar Gold)
  3. 🔮 **Prism Studio** (Sunset Coral & Rose Gold)

### 📱 3. Deep Native Hardware & Web Integration
- **Camera & WebRTC Streaming**: Direct `WebChromeClient.onPermissionRequest` native bridges handle runtime camera requests (`navigator.mediaDevices.getUserMedia({ video: true })`) effortlessly.
- **Microphone & Audio Processing**: Auto-configures and routes `RECORD_AUDIO` and `MODIFY_AUDIO_SETTINGS` permissions so web apps can record voice, analyze frequency spectrums, or stream microphone input without hardware access errors.
- **Back Button & Exit Handshake**:
  - **History Navigation**: Gracefully navigates browser back history (`window.history.back()`).
  - **HTML Modal Preservation**: Seamlessly handles web-based exit confirmation dialogs without prematurely killing the host activity.
  - **Native Exit Dialog Option**: Optional native Material 3 exit confirmation dialog.

### 🧠 4. Hybrid AI & Deterministic Code Analyzer
- **Static AST & Pattern Analyzer**: Inspects imported web assets to identify required hardware features, DOM APIs, and permissions before compilation.
- **NVIDIA Nemotron 3 Ultra 550B Integration**: Optional AI analysis backed by G4F with SHA-256 caching and offline fallbacks.
- **Granular Permission Manager**: Review, add, or revoke individual Android permissions before triggering the build.

### 🔐 5. Keystore & Security Management
- **Built-in Keystore Generator**: Generates industry-standard RSA (2048/4096-bit) and EC PKCS#12 / JKS signing profiles.
- **Secure Credentials Storage**: Passwords and private credentials encrypted via `flutter_secure_storage`.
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
│  ProjectImportService │ CodeAnalyzerService │ NemotronAiService        │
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
│   ├── config/                              # Global app theme and AI configuration
│   ├── database/                            # SQLite database schema and migrations
│   ├── filesystem/                          # Sandboxed local directory manager
│   ├── logging/                             # Unified logger
│   └── security/                            # Secure keystore storage & ZIP traversal validation
├── features/
│   ├── ai_permissions/                      # NVIDIA Nemotron AI permission analyzer
│   ├── app_branding/                        # In-app branding switcher & launcher icon updater
│   ├── build_engine/                        # Local packaging engine & binary AXML patcher
│   ├── capacitor_generator/                 # Capacitor 8 native project generator
│   ├── code_analyzer/                       # HTML/JS static AST & regex permission detector
│   ├── customization/                       # App branding, icon autocrop & density generator
│   ├── dashboard/                           # Main dashboard & project overview
│   ├── native_conversion/                   # Web-to-native API compatibility mappings
│   ├── permission_manager/                  # Android permission registry & selector
│   ├── plugin_manager/                      # Capacitor plugin definitions & registry
│   ├── project_import/                      # ZIP & folder project importer
│   ├── project_manager/                     # Project lifecycle management
│   ├── settings/                            # App preferences & global configuration
│   └── signing_manager/                     # Keystore manager & v1/v2 APK signer
├── models/                                  # Immutable data models
├── repositories/                            # Data access repositories
└── shared/                                  # Reusable widgets and Riverpod providers
```

---

## 🚀 Getting Started

### Prerequisites
- **Flutter SDK**: `^3.11.3` or later
- **Dart SDK**: `^3.0.0` or later
- **Android Studio / Command-Line Tools** (Optional: only needed if developing the Flutter app itself or using Gradle builds)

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

4. **Run all automated tests:**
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
   - The engine automatically scans your code for hardware usage (e.g. Camera, Microphone, Geolocation, Storage).
   - Review and toggle any extra Android permissions needed.
3. **Customize App Details**:
   - Configure App Name, Android Package ID (`com.yourname.app`), Version Code, and Version Name.
   - Set status bar colors, display mode (Default / Fullscreen), and back button exit behaviors.
   - Pick a custom **App Icon** (PNG/JPG/WEBP)—the generator will automatically remove white borders and generate all adaptive mipmap densities.
4. **Build & Sign**:
   - Open **Build Studio**.
   - Select your target build type (**APK** or **AAB**) and signing profile (**Debug** or **Custom Release Keystore**).
   - Tap **"Build APK"** and watch the real-time build progress.
5. **Install or Share**:
   - Once completed, install the APK directly to your device or share it via email, Drive, or messaging apps.

---

## 🧪 Testing

The project maintains comprehensive unit, widget, and integration test coverage:

```bash
# Run all tests
flutter test

# Run icon generation and adaptive mipmap tests
flutter test test/app_icon_generator_test.dart test/output_apk_icon_verification_test.dart

# Run binary AXML modification tests
flutter test test/axml_modifier_test.dart test/axml_inspect_test.dart

# Run build engine packaging tests
flutter test test/build_engine_test.dart
```

---

## 🛡️ Security & Privacy Guarantees

- **No Remote Servers**: Source code and generated credentials remain strictly on your local device.
- **Untrusted Code Execution Boundary**: Analyzed HTML and JavaScript code is never evaluated or executed during the analysis/build stage.
- **Encrypted Keystore Storage**: Signing keys and passwords are encrypted and isolated using Android Keystore / OS Keyring backing.
- **Zip-Slip Hardened**: Built-in canonical path validation blocks malicious zip archives containing path traversal payloads (`../`).

---

## 📄 License

This project is licensed under the [MIT License](LICENSE).
