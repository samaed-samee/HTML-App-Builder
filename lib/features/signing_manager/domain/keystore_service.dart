import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import '../../../core/database/app_database.dart';
import '../../../core/database/tables.dart';
import '../../../core/filesystem/file_storage_service.dart';
import '../../../core/security/secure_credentials_storage.dart';
import '../../../models/signing_profile.dart';
import 'keystore_generator.dart';

/// Service managing keystore creation, import, and secure credentials on Android.
class KeystoreService {
  final FileStorageService _fileStorageService;
  final SecureCredentialsStorage _secureStorage;
  final AppDatabase _appDatabase;

  KeystoreService({
    FileStorageService? fileStorageService,
    SecureCredentialsStorage? secureStorage,
    AppDatabase? appDatabase,
  })  : _fileStorageService = fileStorageService ?? FileStorageService(),
        _secureStorage = secureStorage ?? SecureCredentialsStorage(),
        _appDatabase = appDatabase ?? AppDatabase();

  /// Generates a real PKCS#12 Android keystore with RSA 2048 key and X.509 certificate.
  Future<SigningProfile> generateKeystore({
    required String profileName,
    required KeystoreParams params,
    bool isDefault = false,
  }) async {
    final keystoresDir = await _fileStorageService.getKeystoresDir();
    final cleanFileName = params.fileName.replaceAll('.keystore', '').replaceAll('.jks', '');
    final keystoreFile = File(p.join(keystoresDir.path, '$cleanFileName.keystore'));

    // Generate real PKCS#12 keystore file on disk
    await KeystoreGenerator.generateKeystore(
      outputFile: keystoreFile,
      params: params,
    );

    // Securely persist password in encrypted storage
    await _secureStorage.saveKeystorePassword(params.keyAlias, params.keystorePassword);

    final profile = SigningProfile(
      id: isDefault ? 'profile_builtin_default' : 'profile_${DateTime.now().millisecondsSinceEpoch}',
      profileName: profileName,
      keystorePath: keystoreFile.path,
      keyAlias: params.keyAlias,
      isDefault: isDefault,
      createdAt: DateTime.now(),
    );

    // If default, unset previous default
    final db = await _appDatabase.database;
    if (isDefault) {
      await db.update(
        DatabaseTables.tableSigningProfiles,
        {'is_default': 0},
      );
    }

    await db.insert(DatabaseTables.tableSigningProfiles, profile.toMap());
    return profile;
  }

  /// Imports an existing `.keystore`, `.jks`, or `.p12` file from device storage.
  Future<SigningProfile> importKeystore({
    required File sourceFile,
    required String profileName,
    required String keyAlias,
    required String password,
  }) async {
    final keystoresDir = await _fileStorageService.getKeystoresDir();
    final destFile = File(p.join(keystoresDir.path, p.basename(sourceFile.path)));

    // Copy file safely
    await sourceFile.copy(destFile.path);

    // Securely store credentials
    await _secureStorage.saveKeystorePassword(keyAlias, password);

    final profile = SigningProfile(
      id: 'profile_${DateTime.now().millisecondsSinceEpoch}',
      profileName: profileName,
      keystorePath: destFile.path,
      keyAlias: keyAlias,
      isDefault: false,
      createdAt: DateTime.now(),
    );

    final db = await _appDatabase.database;
    await db.insert(DatabaseTables.tableSigningProfiles, profile.toMap());
    return profile;
  }

  /// Retrieves all saved signing profiles.
  Future<List<SigningProfile>> getAllProfiles() async {
    final db = await _appDatabase.database;
    final maps = await db.query(
      DatabaseTables.tableSigningProfiles,
      orderBy: 'created_at DESC',
    );
    return maps.map((m) => SigningProfile.fromMap(m)).toList();
  }

  /// Stable AndroidKeyStore alias for a project's unique signing identity.
  ///
  /// Unlike the old fixed `LocalAppBuilderReleaseKey` entry, this alias is
  /// derived from the package name so every generated app gets its own key.
  /// That prevents multiple unrelated apps from sharing one certificate (which
  /// makes Play Protect treat them as the same unknown app) while keeping the
  /// signature stable across rebuilds of the same project.
  static String autoAliasForPackage(String packageId) {
    final digest = sha256.convert(utf8.encode(packageId.trim().toLowerCase())).toString();
    return 'lb_app_${digest.substring(0, 24)}';
  }

  /// Generates a cryptographically strong random keystore password.
  static String generateRandomPassword() {
    const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();
    return List<String>.generate(32, (_) => alphabet[random.nextInt(alphabet.length)]).join();
  }

  /// Returns the default signing profile or generates a verified default.
  Future<SigningProfile> getOrCreateDefaultProfile({String? appName}) async {
    final db = await _appDatabase.database;
    final maps = await db.query(
      DatabaseTables.tableSigningProfiles,
      where: 'is_default = 1',
      limit: 1,
    );

    if (maps.isNotEmpty) {
      final existing = SigningProfile.fromMap(maps.first);
      // Legacy profiles used a hardcoded password. Keep them working if the
      // secret still exists in secure storage, but never reuse a predictable
      // password for newly generated keys.
      final existingPassword = await _secureStorage.getKeystorePassword(existing.keyAlias);
      if (existingPassword != null && existingPassword.isNotEmpty) {
        return existing;
      }
      await db.delete(
        DatabaseTables.tableSigningProfiles,
        where: 'is_default = 1',
      );
    }

    final password = generateRandomPassword();
    return await generateKeystore(
      profileName: 'Standard Release Key (Default)',
      isDefault: true,
      params: KeystoreParams(
        fileName: 'standard_release.keystore',
        keystorePassword: password,
        keyAlias: 'release',
        keyPassword: password,
        commonName: (appName != null && appName.trim().isNotEmpty) ? appName.trim() : 'HTML Web App',
        organization: (appName != null && appName.trim().isNotEmpty) ? '${appName.trim()} Studio' : 'HTML App Publisher',
        city: 'San Francisco',
        state: 'CA',
        countryCode: 'US',
      ),
    );
  }

  /// Gets or generates the default debug keystore profile with 'androiddebugkey'
  Future<SigningProfile> getOrCreateDebugProfile() async {
    final keystoresDir = await _fileStorageService.getKeystoresDir();
    final keystoreFile = File(p.join(keystoresDir.path, 'debug.keystore'));

    if (!await keystoreFile.exists()) {
      await KeystoreGenerator.generateKeystore(
        outputFile: keystoreFile,
        params: KeystoreParams(
          fileName: 'debug.keystore',
          keystorePassword: 'androiddebugkey',
          keyAlias: 'androiddebugkey',
          keyPassword: 'androiddebugkey',
          commonName: 'Android Debug',
          organization: 'Android',
          city: 'Mountain View',
          state: 'CA',
          countryCode: 'US',
        ),
      );
      await _secureStorage.saveKeystorePassword('androiddebugkey', 'androiddebugkey');
    }

    return SigningProfile(
      id: 'profile_debug',
      profileName: 'Android Debug Key',
      keystorePath: keystoreFile.path,
      keyAlias: 'androiddebugkey',
      isDefault: false,
      createdAt: DateTime.now(),
    );
  }

  /// Retrieves the saved keystore password for the specified alias.
  Future<String?> getPassword(String keyAlias) async {
    return await _secureStorage.getKeystorePassword(keyAlias);
  }
}
