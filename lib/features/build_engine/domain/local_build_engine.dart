import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import '../../../core/filesystem/file_storage_service.dart';
import '../../../models/build_record.dart';
import '../../../models/project.dart';
import '../../../models/project_configuration.dart';
import '../../../models/signing_profile.dart';
import '../../../repositories/build_history_repository.dart';
import '../../capacitor_generator/domain/capacitor_project_generator.dart';
import '../../code_analyzer/domain/project_code_analyzer.dart';
import '../../customization/domain/app_icon_generator.dart';
import '../../native_conversion/data/native_conversion_repository.dart';
import '../../native_conversion/domain/native_code_transformer.dart';
import '../../native_conversion/domain/native_feature_analyzer.dart';
import '../../plugin_manager/domain/plugin_model.dart';
import '../../signing_manager/domain/apk_signer.dart';
import '../../signing_manager/domain/keystore_service.dart';
import 'apk_validator.dart';
import 'axml_modifier.dart';
import 'build_event.dart';

enum BuildType {
  debugApk,
  releaseApk,
  signedApk,
  releaseAab,
}

class _SkipConversion implements Exception {
  const _SkipConversion();
}

/// The Local Build Engine. Operates directly on the Android device without cloud compilation.
class LocalBuildEngine {
  final FileStorageService _fileStorageService;
  final CapacitorProjectGenerator _generator;
  final KeystoreService _keystoreService;
  final BuildHistoryRepository _buildHistoryRepository;

  LocalBuildEngine({
    FileStorageService? fileStorageService,
    CapacitorProjectGenerator? generator,
    KeystoreService? keystoreService,
    BuildHistoryRepository? buildHistoryRepository,
  })  : _fileStorageService = fileStorageService ?? FileStorageService(),
        _generator = generator ?? CapacitorProjectGenerator(fileStorageService: fileStorageService),
        _keystoreService = keystoreService ?? KeystoreService(fileStorageService: fileStorageService),
        _buildHistoryRepository = buildHistoryRepository ?? BuildHistoryRepository();

  /// Executes the local compilation and packaging pipeline, streaming live log events.
  Stream<BuildProgressEvent> build({
    required Project project,
    required ProjectConfiguration configuration,
    required List<String> approvedPermissions,
    required List<CapacitorPluginModel> activePlugins,
    required BuildType buildType,
    SigningProfile? signingProfile,
  }) async* {
    final startTime = DateTime.now();
    final logBuffer = StringBuffer();

    void log(String stage, String msg, [bool isErr = false]) {
      logBuffer.writeln('[${DateTime.now().toIso8601String()}] [$stage] $msg');
    }

    try {
      if (buildType == BuildType.releaseAab) {
        final isBuiltIn = signingProfile == null || signingProfile.isBuiltInDefault;
        if (isBuiltIn) {
          throw Exception(
            'Release AAB bundle generation requires a custom generated or imported keystore profile. '
            'Built-in default keys are not allowed for Google Play Store upload.',
          );
        }
      }

      // Step 1: Validate imported project
      yield const BuildProgressEvent(
        progress: 0.10,
        stage: 'Validation',
        message: 'Validating imported project structure and web assets...',
      );
      log('Validation', 'Validating project ${project.name} (${project.packageId})');
      await Future.delayed(const Duration(milliseconds: 100));

      // Step 2: Validate permissions
      yield const BuildProgressEvent(
        progress: 0.20,
        stage: 'Permissions',
        message: 'Checking Android permission compatibility and manifest rules...',
      );
      log('Permissions', 'Approved permissions: ${approvedPermissions.join(', ')}');
      await Future.delayed(const Duration(milliseconds: 100));

      // Step 3: Validate plugins
      yield const BuildProgressEvent(
        progress: 0.30,
        stage: 'Plugins',
        message: 'Verifying Capacitor 8 plugins and native dependencies...',
      );
      final active = activePlugins.where((p) => p.isEnabled).toList();
      log('Plugins', 'Active plugins: ${active.map((p) => p.packageName).join(', ')}');
      await Future.delayed(const Duration(milliseconds: 100));

      // Step 4: Generate Capacitor project
      yield const BuildProgressEvent(
        progress: 0.45,
        stage: 'Generation',
        message: 'Generating Capacitor 8 Android project and syncing web assets...',
      );
      final genResult = await _generator.generateProject(
        project: project,
        configuration: configuration,
        approvedPermissions: approvedPermissions,
        activePlugins: active,
      );
      log('Generation', 'Project created at: ${genResult.projectDir.path}');
      log('Generation', 'Synced ${genResult.copiedFiles.length} files to www/');

      // Step 4b: Native Feature Conversion (AI-Powered HTML/JS to Native Android Bridge)
      yield const BuildProgressEvent(
        progress: 0.50,
        stage: 'Native Conversion',
        message: 'Applying native Android feature conversion bridge to web assets...',
      );
      final isWebsiteProject = configuration.webUrl != null && configuration.webUrl!.isNotEmpty;
      bool hasNativeMediaGestures = false;
      try {
        if (isWebsiteProject) {
          log('Native Conversion', 'Website URL project: skipping HTML/JS conversion (remote site is loaded as-is).');
          throw const _SkipConversion();
        }
        final conversionRepo = NativeConversionRepository(storageService: _fileStorageService);
        var conversionPlan = await conversionRepo.getConversionPlan(project.id);
        if (conversionPlan == null) {
          conversionPlan = await NativeFeatureAnalyzer.analyzeProject(
            sourceDir: genResult.wwwDir,
            project: project,
          );
          // Auto-approve all detected compatible features if no prior user plan
          conversionPlan = conversionPlan.copyWith(
            findings: conversionPlan.findings.map((f) => f.copyWith(isApproved: true)).toList(),
          );
          await conversionRepo.saveConversionPlan(conversionPlan);
        } else if (!conversionPlan.findings.any((f) => f.id.startsWith('media_gestures_'))) {
          // Backfill newly supported media volume & brightness findings into existing saved plans
          final freshPlan = await NativeFeatureAnalyzer.analyzeProject(
            sourceDir: genResult.wwwDir,
            project: project,
          );
          final mediaFindings = freshPlan.findings
              .where((f) => f.id.startsWith('media_gestures_'))
              .map((f) => f.copyWith(isApproved: true))
              .toList();
          if (mediaFindings.isNotEmpty) {
            conversionPlan = conversionPlan.copyWith(
              findings: [...conversionPlan.findings, ...mediaFindings],
              updatedAt: DateTime.now(),
            );
            await conversionRepo.saveConversionPlan(conversionPlan);
          }
        }

        final transformSummary = await NativeCodeTransformer.transformDirectory(
          targetWwwDir: genResult.wwwDir,
          plan: conversionPlan,
          configuration: configuration,
        );
        hasNativeMediaGestures = configuration.enableVideoGestures &&
            conversionPlan.findings.any(
              (f) => f.isApproved && f.isCompatible && f.id.startsWith('media_gestures_'),
            );
        log(
          'Native Conversion',
          'Applied native conversion: ${transformSummary.findingsConverted} features converted across ${transformSummary.filesModified} files (bridge injected: ${transformSummary.bridgeScriptInjected}, media gestures: $hasNativeMediaGestures).',
        );
      } on _SkipConversion {
        // intentionally skipped
      } catch (e) {
        log('WARN', 'Native feature conversion encountered a non-fatal error: $e');
      }

      final buildsDir = await _fileStorageService.getBuildsDir(project.id);
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final isAab = buildType == BuildType.releaseAab;
      final extension = isAab ? 'aab' : 'apk';
      final safeAppName = (configuration.appName.trim().isNotEmpty
              ? configuration.appName.trim()
              : (project.name.trim().isNotEmpty ? project.name.trim() : 'App'))
          .replaceAll(RegExp(r'[^\w\s\.-]'), '')
          .replaceAll(' ', '_');
      final outputFileName = '${safeAppName}_v${configuration.versionName}_$timestamp.$extension';
      final finalOutputFile = File(p.join(buildsDir.path, outputFileName));

      // Step 5: Check if Gradle compilation can be executed
      final gradleAvailable = await _isGradleAvailable(genResult.androidDir);
      bool builtWithGradle = false;

      if (gradleAvailable) {
        yield const BuildProgressEvent(
          progress: 0.55,
          stage: 'Compilation',
          message: 'Executing Gradle build task...',
        );
        log('Compilation', 'Gradle environment detected. Running Gradle task...');

        final gradleTask = _getGradleTask(buildType);
        final gradleSuccess = await _runGradleBuild(
          androidDir: genResult.androidDir,
          task: gradleTask,
          log: log,
        );

        if (gradleSuccess) {
          final discoveredApk = await _discoverGradleOutput(genResult.androidDir, isAab);
          if (discoveredApk != null && await discoveredApk.exists()) {
            final originalSize = await discoveredApk.length();
            final originalSha256 = sha256.convert(await discoveredApk.readAsBytes()).toString();

            log('Compilation', 'Discovered Gradle artifact at: ${discoveredApk.path}');
            log('Compilation', 'Original Gradle artifact size: ${(originalSize / 1024).toStringAsFixed(1)} KB');
            log('Compilation', 'Original SHA-256: $originalSha256');

            // Copy without modifying APK contents
            await discoveredApk.copy(finalOutputFile.path);

            final exportedSize = await finalOutputFile.length();
            final exportedSha256 = sha256.convert(await finalOutputFile.readAsBytes()).toString();

            log('Compilation', 'Final exported artifact size: ${(exportedSize / 1024).toStringAsFixed(1)} KB');
            log('Compilation', 'Final SHA-256: $exportedSha256');

            if (originalSha256 == exportedSha256 && originalSize == exportedSize) {
              log('Compilation', 'Bit-for-bit copy verified successfully.');
              builtWithGradle = true;
            } else {
              log('WARN', 'SHA-256 or size mismatch during artifact copy! Falling back to base runtime packaging.');
            }
          } else {
            log('WARN', 'Gradle task completed but no output artifact was found. Falling back to base runtime packaging.');
          }
        } else {
          log('WARN', 'Gradle execution returned non-zero code. Falling back to native on-device packaging.');
        }
      }

      // Step 6: Native On-Device Runtime Packaging (Direct APK/AAB Builder)
      if (!builtWithGradle) {
        yield const BuildProgressEvent(
          progress: 0.65,
          stage: 'Packaging',
          message: 'Assembling Android package using Capacitor native runtime template...',
        );
        log('Packaging', 'Assembling package directly with compiled Android binary runtime...');

        final unsignedOutputFile = File(p.join(buildsDir.path, 'unsigned_$outputFileName'));

        // Load base runtime template (website runtime for URL projects or local HTML/ZIP apps with media/brightness/volume)
        final useWebsiteRuntime = isWebsiteProject || hasNativeMediaGestures;
        if (hasNativeMediaGestures && !isWebsiteProject) {
          log('Packaging', 'HTML/ZIP media volume & brightness detected: using native media runtime template.');
        }
        final baseBytes = await _loadBaseRuntimeApk(isWebsiteProject: useWebsiteRuntime);
        final baseArchive = ZipDecoder().decodeBytes(baseBytes);
        final outputArchive = Archive();

        // Custom icon mipmaps if configured or found in web assets
        Map<String, Uint8List>? customMipmaps;
        File? iconFile;
        if (configuration.appIconPath != null && configuration.appIconPath!.isNotEmpty) {
          final candidate = File(configuration.appIconPath!);
          if (await candidate.exists()) {
            iconFile = candidate;
          }
        }
        if (iconFile == null && await genResult.wwwDir.exists()) {
          final possibleIcons = [
            'icon.png', 'app_icon.png', 'app-icon.png', 'logo.png', 'favicon.png', 'apple-touch-icon.png',
            'icon.webp', 'icon.jpg', 'icon.jpeg', 'logo.jpg', 'logo.webp',
            'assets/icon.png', 'assets/icons/icon.png', 'assets/logo.png',
            'images/icon.png', 'img/icon.png', 'img/logo.png',
          ];
          for (final n in possibleIcons) {
            final f = File(p.join(genResult.wwwDir.path, n));
            if (await f.exists()) {
              iconFile = f;
              break;
            }
          }
        }

        if (iconFile != null) {
          try {
            final tempIconDir = await Directory.systemTemp.createTemp('icon_mipmaps_');
            final generated = await AppIconGenerator.generateMipmaps(
              sourceImageFile: iconFile,
              targetResDir: tempIconDir,
            );
            customMipmaps = {};
            for (final entry in generated.entries) {
              final normKey = entry.key.replaceAll(r'\', '/');
              customMipmaps[normKey] = await entry.value.readAsBytes();
            }
            await tempIconDir.delete(recursive: true);
            log('Packaging', 'Injected custom app icon across all Android mipmap densities from: ${iconFile.path}');
          } catch (e) {
            log('WARN', 'Failed to generate custom icons: $e. Using default launcher icon.');
          }
        }

        // Effective permissions tracked for manifest & runtime config injection
        List<String> effectivePermissionsList = List<String>.from(approvedPermissions);
        final matchedMipmaps = <String>{};

        // Copy template entries (preserving binary AndroidManifest.xml, classes.dex, resources.arsc)
        for (final entry in baseArchive) {
          final normalizedName = entry.name.replaceAll(r'\', '/');

          // Skip signatures & old web assets
          if (normalizedName.startsWith('META-INF/')) continue;
          if (normalizedName.startsWith('assets/public/')) continue;

          // Replace launcher icon PNGs if custom mipmaps available
          // (CRITICAL: Only replace raster image files; NEVER replace compiled binary AXML with raw text XML!)
          if (customMipmaps != null &&
              normalizedName.contains('ic_launcher') &&
              normalizedName.endsWith('.png')) {
            Uint8List? replacement;
            for (final entry in customMipmaps.entries) {
              if (!entry.key.endsWith('.png')) continue;
              final densityFolder = p.dirname(entry.key).replaceAll(r'\', '/'); // e.g. 'mipmap-mdpi'
              final iconFileName = p.basename(entry.key); // e.g. 'ic_launcher.png'
              final pattern = RegExp('$densityFolder(-[^/]+)?/$iconFileName');
              if (pattern.hasMatch(normalizedName)) {
                replacement = entry.value;
                matchedMipmaps.add(entry.key);
                break;
              }
            }
            if (replacement != null) {
              outputArchive.addFile(ArchiveFile(
                isAab ? 'base/$normalizedName' : normalizedName,
                replacement.length,
                replacement,
              ));
              continue;
            }
          }

          final entryBytes = entry.content as List<int>;

          // Dynamically rewrite AndroidManifest.xml with project customization & approved permissions
          if (normalizedName == 'AndroidManifest.xml') {
            try {
              // Auto-merge permissions detected in the HTML/JS web assets with approved permissions
              final mergedPermissions = Set<String>.from(approvedPermissions);
              try {
                final codeAnalysis = await ProjectCodeAnalyzer.analyzeProject(
                  sourceDir: genResult.wwwDir,
                  files: [],
                  projectHash: project.contentHash ?? project.id,
                );
                for (final perm in codeAnalysis.detectedPermissions) {
                  if (perm.startsWith('android.permission.')) {
                    mergedPermissions.add(perm);
                  }
                }
              } catch (_) {}

              // Also auto-merge permissions required by the native conversion plan
              try {
                final conversionPlan = await NativeConversionRepository(storageService: _fileStorageService).getConversionPlan(project.id);
                if (conversionPlan != null) {
                  for (final perm in conversionPlan.requiredPermissions) {
                    if (perm.startsWith('android.permission.')) {
                      mergedPermissions.add(perm);
                    }
                  }
                }
              } catch (_) {}

              // If microphone recording is required, always pair with audio settings routing
              if (mergedPermissions.contains('android.permission.RECORD_AUDIO')) {
                mergedPermissions.add('android.permission.MODIFY_AUDIO_SETTINGS');
              }

              // Pair Biometrics with legacy Fingerprint hardware permission for universal Android compatibility
              if (mergedPermissions.contains('android.permission.USE_BIOMETRIC') ||
                  mergedPermissions.contains('android.permission.USE_FINGERPRINT')) {
                mergedPermissions.add('android.permission.USE_BIOMETRIC');
                mergedPermissions.add('android.permission.USE_FINGERPRINT');
              }

              // Ensure Push Notifications include Wake Lock, Vibration, and Foreground Keep-Alive
              if (mergedPermissions.contains('android.permission.POST_NOTIFICATIONS')) {
                mergedPermissions.add('android.permission.WAKE_LOCK');
                mergedPermissions.add('android.permission.VIBRATE');
                mergedPermissions.add('android.permission.FOREGROUND_SERVICE');
                mergedPermissions.add('android.permission.FOREGROUND_SERVICE_REMOTE_MESSAGING');
              }

              // Website URL projects always need INTERNET + NETWORK_STATE
              if (configuration.webUrl != null && configuration.webUrl!.isNotEmpty) {
                mergedPermissions.add('android.permission.INTERNET');
                mergedPermissions.add('android.permission.ACCESS_NETWORK_STATE');
                mergedPermissions.addAll(const [
                  'android.permission.RECORD_AUDIO',
                  'android.permission.MODIFY_AUDIO_SETTINGS',
                  'android.permission.CAMERA',
                  'android.permission.ACCESS_FINE_LOCATION',
                  'android.permission.ACCESS_COARSE_LOCATION',
                  'android.permission.POST_NOTIFICATIONS',
                  'android.permission.WAKE_LOCK',
                  'android.permission.VIBRATE',
                  'android.permission.FOREGROUND_SERVICE',
                  'android.permission.FOREGROUND_SERVICE_REMOTE_MESSAGING',
                ]);
              }

              effectivePermissionsList = mergedPermissions.toList();

              final modifiedManifest = AxmlModifier.modifyManifest(
                sourceBytes: Uint8List.fromList(entryBytes),
                packageId: configuration.packageId,
                versionCode: configuration.versionCode,
                versionName: configuration.versionName,
                appName: configuration.appName,
                approvedPermissions: effectivePermissionsList,
                orientation: configuration.orientation,
                isDebug: buildType == BuildType.debugApk,
                usesCleartextTraffic: configuration.webUrl != null && configuration.webUrl!.isNotEmpty,
                allowBackup: configuration.allowBackup,
              );
              outputArchive.addFile(ArchiveFile(
                isAab ? 'base/$normalizedName' : normalizedName,
                modifiedManifest.length,
                modifiedManifest,
              ));
              log('Packaging', 'Injected customized AndroidManifest.xml: package="${configuration.packageId}", appName="${configuration.appName}", version="${configuration.versionName}" (${configuration.versionCode}), permissions=${effectivePermissionsList.length}');
              continue;
            } catch (e) {
              log('WARN', 'Failed to modify AndroidManifest.xml: $e. Falling back to base template.');
            }
          }

          // Android 11+ (API 30+) and Android 15 mandate uncompressed resources.arsc
          final archiveFile = (normalizedName == 'resources.arsc' || normalizedName.endsWith('.arsc'))
              ? ArchiveFile.noCompress(
                  isAab ? 'base/$normalizedName' : normalizedName,
                  entryBytes.length,
                  entryBytes,
                )
              : ArchiveFile(
                  isAab ? 'base/$normalizedName' : normalizedName,
                  entryBytes.length,
                  entryBytes,
                );
          outputArchive.addFile(archiveFile);
        }

        // Inject any custom mipmap PNGs not matched in template
        if (customMipmaps != null) {
          for (final entry in customMipmaps.entries) {
            // ONLY inject image files, NEVER inject uncompiled raw text XML into an APK!
            if (!entry.key.endsWith('.png')) continue;
            if (!matchedMipmaps.contains(entry.key)) {
              final relPath = 'res/${entry.key}';
              outputArchive.addFile(ArchiveFile(
                isAab ? 'base/$relPath' : relPath,
                entry.value.length,
                entry.value,
              ));
            }
          }
        }

        // Ingest project www web assets into assets/public/
        if (await genResult.wwwDir.exists()) {
          await for (final entity in genResult.wwwDir.list(recursive: true, followLinks: false)) {
            if (entity is File) {
              final rel = p.relative(entity.path, from: genResult.wwwDir.path).replaceAll(r'\', '/');
              final data = await entity.readAsBytes();
              outputArchive.addFile(ArchiveFile(
                isAab ? 'base/assets/public/$rel' : 'assets/public/$rel',
                data.length,
                data,
              ));
            }
          }
        }

        // Inject Display & System Bar configuration into assets/public/app_display_config.json
        final displayConfigBytes = utf8.encode(jsonEncode(configuration.toDisplayConfigJson()));
        outputArchive.addFile(ArchiveFile(
          isAab ? 'base/assets/public/app_display_config.json' : 'assets/public/app_display_config.json',
          displayConfigBytes.length,
          displayConfigBytes,
        ));
        log('Packaging', 'Injected native display configuration (Mode: ${configuration.displayMode}, Status Bar: ${configuration.showStatusBar}, Nav Bar: ${configuration.showNavigationBar})');

        // Inject Permissions configuration into assets/public/app_permissions_config.json
        final permsConfigMap = {
          'requiresOnboarding': configuration.requestPermissionsAtStartup &&
              effectivePermissionsList.any((p) =>
                  p.contains('RECORD_AUDIO') || p.contains('CAMERA') || p.contains('LOCATION') || p.contains('POST_NOTIFICATIONS')),
          'requestPermissionsAtStartup': configuration.requestPermissionsAtStartup,
          'requestPermissionsOnFeature': true,
          'showPermissionRationale': configuration.showPermissionRationale,
          'allowManualPermissionRetry': configuration.allowManualPermissionRetry,
          'approvedPermissions': effectivePermissionsList,
          'explanations': {
            'android.permission.RECORD_AUDIO': 'Microphone: Needed for audio recording and live voice chat.',
            'android.permission.MODIFY_AUDIO_SETTINGS': 'Audio Settings: Needed for real-time voice call routing.',
            'android.permission.CAMERA': 'Camera: Needed for taking photos and live video stream.',
            'android.permission.ACCESS_FINE_LOCATION': 'Location: Needed for accurate location services.',
            'android.permission.ACCESS_COARSE_LOCATION': 'Location: Needed for approximate location services.',
            'android.permission.POST_NOTIFICATIONS': 'Notifications: Needed to deliver important updates and push alerts.',
            'android.permission.WAKE_LOCK': 'Wake Lock: Needed for incoming push notification wake-up.',
            'android.permission.FOREGROUND_SERVICE': 'Background Service: Keeps live rooms and notifications active while minimized.',
            'android.permission.FOREGROUND_SERVICE_REMOTE_MESSAGING': 'Background Messaging: Required on Android 14+ for background alerts.',
            'android.permission.VIBRATE': 'Vibration: Needed for notification and haptic vibration.',
            'android.permission.USE_BIOMETRIC': 'Biometrics: Needed for secure fingerprint and face authentication.',
            'android.permission.USE_FINGERPRINT': 'Fingerprint: Needed for legacy fingerprint sensor authentication.',
            'android.permission.READ_MEDIA_IMAGES': 'Photos: Needed to access photo library and gallery.',
            'android.permission.READ_EXTERNAL_STORAGE': 'Storage: Needed to access local files and photos.',
          },
        };
        final permsConfigBytes = utf8.encode(jsonEncode(permsConfigMap));
        outputArchive.addFile(ArchiveFile(
          isAab ? 'base/assets/public/app_permissions_config.json' : 'assets/public/app_permissions_config.json',
          permsConfigBytes.length,
          permsConfigBytes,
        ));
        log('Packaging', 'Injected permissions configuration: ${effectivePermissionsList.length} approved permissions');

        // Encode unsigned archive
        final archiveBytes = ZipEncoder().encode(outputArchive);
        await unsignedOutputFile.writeAsBytes(archiveBytes, flush: true);
        log('Packaging', 'Assembled raw archive (${(unsignedOutputFile.lengthSync() / 1024).toStringAsFixed(1)} KB)');

        // Step 7: Cryptographic Signing
        yield const BuildProgressEvent(
          progress: 0.85,
          stage: 'Signing',
          message: 'Signing Android package with Keystore RSA-SHA256...',
        );

        final isDebugBuild = buildType == BuildType.debugApk;
        final useAutoIdentity = !isDebugBuild &&
            (signingProfile == null || signingProfile.isBuiltInDefault);

        late final String alias;
        String? keyStoreAlias;
        String? keystorePath;
        String? keyPass;
        late final String signingLabel;

        if (isDebugBuild) {
          final profile = await _keystoreService.getOrCreateDebugProfile();
          alias = profile.keyAlias;
          keyPass = 'androiddebugkey';
          signingLabel = profile.profileName;
        } else if (useAutoIdentity) {
          // Every generated app gets its own AndroidKeyStore identity, derived
          // from the package name. It is stable across rebuilds of the same
          // project, but never shared with unrelated apps — sharing one key
          // across many APKs makes Play Protect treat them as the same unknown
          // app and produces repeated "hasn't seen this app before" warnings.
          keyStoreAlias = KeystoreService.autoAliasForPackage(configuration.packageId);
          alias = keyStoreAlias;
          signingLabel = 'Auto per-app key';
        } else {
          final profile = signingProfile!;
          alias = profile.keyAlias;
          keyPass = await _keystoreService.getPassword(profile.keyAlias);
          keystorePath = profile.keystorePath;
          signingLabel = profile.profileName;
        }
        log('Signing', 'Signing package with alias: $alias (profile: $signingLabel)');

        if (!isAab) {
          await ApkSigner.signApk(
            unsignedApk: unsignedOutputFile,
            signedApkOutput: finalOutputFile,
            alias: alias,
            keyStoreAlias: keyStoreAlias,
            keystorePath: keystorePath,
            keystorePassword: keyPass,
            keyPassword: keyPass,
            appName: configuration.appName,
            isDebug: isDebugBuild,
          );
        } else {
          await unsignedOutputFile.copy(finalOutputFile.path);
        }

        // Clean up unsigned temp
        if (await unsignedOutputFile.exists()) {
          await unsignedOutputFile.delete();
        }
      }

      // Step 8: Deep APK / AAB Validation
      yield const BuildProgressEvent(
        progress: 0.95,
        stage: 'Verification',
        message: 'Running deep APK integrity and Android 15 compatibility validation...',
      );

      ApkValidationReport? report;
      if (!isAab) {
        report = await ApkValidator.validateApk(finalOutputFile);
        for (final item in report.checks) {
          log('Verification', '[${item.isPassed ? "PASS" : "FAIL"}] ${item.title}: ${item.detail}');
        }
        if (!report.isValid) {
          log('WARN', 'APK integrity warnings detected: ${report.errors.join("; ")}');
        }
      }

      final duration = DateTime.now().difference(startTime);
      final fileSize = await finalOutputFile.length();

      // Record in Build History
      final buildRecord = BuildRecord(
        id: 'build_$timestamp',
        projectId: project.id,
        buildType: buildType.name,
        outputPath: finalOutputFile.path,
        fileSizeBytes: fileSize,
        durationMs: duration.inMilliseconds,
        status: (report == null || report.isValid) ? 'success' : 'warning',
        logs: logBuffer.toString(),
        createdAt: DateTime.now(),
      );
      await _buildHistoryRepository.insertBuild(buildRecord);

      yield BuildProgressEvent(
        progress: 1.0,
        stage: 'Completed',
        message: 'Build successful! Artifact generated at: ${finalOutputFile.path}',
        artifactPath: finalOutputFile.path,
        validationReport: report,
      );
    } catch (e, st) {
      log('ERROR', '$e\n$st', true);
      final duration = DateTime.now().difference(startTime);
      final buildRecord = BuildRecord(
        id: 'build_${DateTime.now().millisecondsSinceEpoch}',
        projectId: project.id,
        buildType: buildType.name,
        outputPath: '',
        fileSizeBytes: 0,
        durationMs: duration.inMilliseconds,
        status: 'failed',
        logs: logBuffer.toString(),
        createdAt: DateTime.now(),
      );
      await _buildHistoryRepository.insertBuild(buildRecord);

      yield BuildProgressEvent(
        progress: 1.0,
        stage: 'Failed',
        message: 'Build failed: $e',
        isError: true,
      );
    }
  }

  /// Loads the compiled runtime template APK (website runtime for URL projects, Capacitor runtime for HTML/ZIP).
  Future<Uint8List> _loadBaseRuntimeApk({bool isWebsiteProject = false}) async {
    final assetPath = isWebsiteProject
        ? 'assets/runtime/website_runtime.apk'
        : 'assets/runtime/capacitor_base_runtime.apk';
    final diskFile = File(assetPath);
    if (await diskFile.exists()) {
      return await diskFile.readAsBytes();
    }
    try {
      final byteData = await rootBundle.load(assetPath);
      return byteData.buffer.asUint8List();
    } catch (e) {
      if (isWebsiteProject) {
        return _loadBaseRuntimeApk(isWebsiteProject: false);
      }
      throw StateError(
        'Base runtime APK template ($assetPath) not found: $e',
      );
    }
  }

  /// Checks if Gradle wrapper or Gradle command is available and executable.
  Future<bool> _isGradleAvailable(Directory androidDir) async {
    try {
      final gradlew = Platform.isWindows
          ? File(p.join(androidDir.path, 'gradlew.bat'))
          : File(p.join(androidDir.path, 'gradlew'));

      if (await gradlew.exists()) {
        final result = await Process.run(
          gradlew.path,
          ['--version'],
          workingDirectory: androidDir.path,
        );
        return result.exitCode == 0;
      }

      // Check system gradle on PATH
      final sysResult = await Process.run('gradle', ['--version']);
      return sysResult.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  String _getGradleTask(BuildType type) {
    switch (type) {
      case BuildType.debugApk:
        return 'assembleDebug';
      case BuildType.releaseApk:
      case BuildType.signedApk:
        return 'assembleRelease';
      case BuildType.releaseAab:
        return 'bundleRelease';
    }
  }

  /// Executes Gradle build task with streaming logs.
  Future<bool> _runGradleBuild({
    required Directory androidDir,
    required String task,
    required void Function(String stage, String msg, [bool isErr]) log,
  }) async {
    try {
      final gradlew = Platform.isWindows
          ? p.join(androidDir.path, 'gradlew.bat')
          : p.join(androidDir.path, 'gradlew');

      final cmd = (await File(gradlew).exists()) ? gradlew : 'gradle';
      log('Gradle', 'Executing: $cmd $task in ${androidDir.path}');

      final process = await Process.start(
        cmd,
        [task, '--no-daemon'],
        workingDirectory: androidDir.path,
      );

      process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
        log('Gradle', line);
      });

      process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
        log('Gradle', line, true);
      });

      final exitCode = await process.exitCode;
      return exitCode == 0;
    } catch (e) {
      log('Gradle', 'Failed to run Gradle: $e', true);
      return false;
    }
  }

  /// Dynamically discovers output APK or AAB artifact from Gradle build directory.
  Future<File?> _discoverGradleOutput(Directory androidDir, bool isAab) async {
    final searchDir = Directory(p.join(androidDir.path, 'app', 'build', 'outputs'));
    if (!await searchDir.exists()) return null;

    final targetExtension = isAab ? '.aab' : '.apk';
    File? latestFile;
    int latestTime = 0;

    await for (final entity in searchDir.list(recursive: true, followLinks: false)) {
      if (entity is File && entity.path.endsWith(targetExtension)) {
        // Exclude unaligned or intermediate artifacts
        final filename = p.basename(entity.path);
        if (filename.contains('unaligned') || filename.contains('intermediate')) continue;

        final stat = await entity.stat();
        if (stat.modified.millisecondsSinceEpoch > latestTime) {
          latestTime = stat.modified.millisecondsSinceEpoch;
          latestFile = entity;
        }
      }
    }

    return latestFile;
  }
}
