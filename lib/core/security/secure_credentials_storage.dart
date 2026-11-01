import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../config/ai_config.dart';

/// Secure storage service using Android Keystore / encrypted preferences.
///
/// Ensures private tokens and keystore passwords are never stored in plain text.
/// Includes resilient in-memory fallback for headless test environments.
class SecureCredentialsStorage {
  final FlutterSecureStorage _storage;
  final Map<String, String> _inMemoryFallback = {};

  SecureCredentialsStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                encryptedSharedPreferences: true,
              ),
            );

  /// Retrieves the optional G4F Gemini API / Cake token.
  Future<String?> getAiToken() async {
    try {
      final val = await _storage.read(key: AIConfig.secureStorageTokenKey);
      if (val != null && val.isNotEmpty) return val;
      final legacy = await _storage.read(key: 'g4f_nemotron_ai_token');
      if (legacy != null && legacy.isNotEmpty) return legacy;
    } catch (_) {}
    return _inMemoryFallback[AIConfig.secureStorageTokenKey] ??
        _inMemoryFallback['g4f_nemotron_ai_token'];
  }

  /// Saves the optional G4F NVIDIA Nemotron API / Cake token.
  Future<void> saveAiToken(String token) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      await clearAiToken();
    } else {
      _inMemoryFallback[AIConfig.secureStorageTokenKey] = trimmed;
      try {
        await _storage.write(
          key: AIConfig.secureStorageTokenKey,
          value: trimmed,
        );
      } catch (_) {}
    }
  }

  /// Removes the stored AI token, returning to anonymous mode.
  Future<void> clearAiToken() async {
    _inMemoryFallback.remove(AIConfig.secureStorageTokenKey);
    try {
      await _storage.delete(key: AIConfig.secureStorageTokenKey);
    } catch (_) {}
  }

  /// Securely stores a Keystore password.
  Future<void> saveKeystorePassword(String alias, String password) async {
    final key = 'keystore_pwd_$alias';
    _inMemoryFallback[key] = password;
    try {
      await _storage.write(
        key: key,
        value: password,
      );
    } catch (_) {}
  }

  /// Retrieves a Keystore password.
  Future<String?> getKeystorePassword(String alias) async {
    final key = 'keystore_pwd_$alias';
    try {
      final val = await _storage.read(key: key);
      if (val != null) return val;
    } catch (_) {}
    return _inMemoryFallback[key];
  }

  static bool get isMobileDevice => Platform.isAndroid || Platform.isIOS;

  /// General-purpose persistent value reader with in-memory fallback.
  Future<String?> readValue(String key) async {
    if (!isMobileDevice) {
      return _inMemoryFallback[key];
    }
    try {
      final val = await _storage.read(key: key).timeout(const Duration(seconds: 4));
      if (val != null) return val;
    } catch (_) {}
    return _inMemoryFallback[key];
  }

  /// General-purpose persistent value writer with in-memory fallback.
  Future<void> writeValue(String key, String value) async {
    _inMemoryFallback[key] = value;
    if (!isMobileDevice) {
      return;
    }
    try {
      await _storage.write(key: key, value: value).timeout(const Duration(seconds: 4));
    } catch (_) {}
  }
}
