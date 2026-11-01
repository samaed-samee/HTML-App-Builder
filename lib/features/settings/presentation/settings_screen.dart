import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../../../core/config/ai_config.dart';
import '../../../core/config/app_theme.dart';
import '../../../shared/providers.dart';
import '../../ai_permissions/data/nemotron_api_client.dart';
import '../../app_branding/presentation/app_icon_preview_dialog.dart';
import '../../signing_manager/presentation/keystore_management_dialog.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _tokenController = TextEditingController();
  bool _obscureToken = true;
  bool _isTestingConnection = false;
  String? _testResult;
  bool _isTestSuccess = false;

  @override
  void initState() {
    super.initState();
    _loadToken();
  }

  Future<void> _loadToken() async {
    final storage = ref.read(secureCredentialsStorageProvider);
    final token = await storage.getAiToken();
    if (token != null && mounted) {
      _tokenController.text = token;
    }
  }

  @override
  void dispose() {
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _saveToken() async {
    final storage = ref.read(secureCredentialsStorageProvider);
    final token = _tokenController.text.trim();
    await storage.saveAiToken(token);
    ref.invalidate(aiTokenProvider);

    if (mounted) {
      AppToast.show(
        context,
        token.isEmpty
            ? 'AI Token cleared. Anonymous mode active.'
            : 'AI Token securely saved on device!',
      );
    }
  }

  Future<void> _testAiConnection() async {
    setState(() {
      _isTestingConnection = true;
      _testResult = null;
    });

    try {
      final token = _tokenController.text.trim();
      final headers = <String, String>{
        'Content-Type': 'application/json',
      };
      if (token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      final body = jsonEncode({
        'model': AIConfig.model,
        'messages': [
          {'role': 'user', 'content': 'Test connectivity'}
        ],
      });

      final response = await http
          .post(
            NemotronApiClient.resolveEndpoint(AIConfig.endpoint),
            headers: headers,
            body: body,
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        setState(() {
          _isTestSuccess = true;
          _testResult = 'Connection successful! G4F AI endpoint is online.';
        });
      } else {
        setState(() {
          _isTestSuccess = false;
          _testResult = 'Service responded with code: ${response.statusCode}. Anonymous fallback active.';
        });
      }
    } catch (e) {
      setState(() {
        _isTestSuccess = false;
        _testResult = 'Connection timed out or failed: $e. Offline static analysis will be used.';
      });
    } finally {
      if (mounted) {
        setState(() => _isTestingConnection = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      backgroundColor: AppTheme.surfaceBg(context),
      appBar: AppBar(
        title: const Text('Settings & Preferences'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
        children: [
          // Section: Studio Appearance & Theme
          const Text(
            'Studio Appearance',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primarySky),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.palette_outlined, color: AppTheme.primarySky, size: 22),
                      SizedBox(width: 10),
                      Text(
                        'Interface Theme Mode',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        avatar: const Icon(Icons.brightness_auto, size: 16),
                        label: const Text('System Default'),
                        selected: themeMode == ThemeMode.system,
                        onSelected: (_) =>
                            ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.system),
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.dark_mode, size: 16),
                        label: const Text('Dark Mode'),
                        selected: themeMode == ThemeMode.dark,
                        onSelected: (_) =>
                            ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.dark),
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.light_mode, size: 16),
                        label: const Text('Light Mode'),
                        selected: themeMode == ThemeMode.light,
                        onSelected: (_) =>
                            ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.light),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Section: App Branding & Launcher Icon
          const Text(
            'App Branding & Launcher Icon',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primarySky),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.style_outlined, color: AppTheme.secondaryIndigo, size: 22),
                      SizedBox(width: 10),
                      Text(
                        'Studio Launcher Icon Selection',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Preview and switch between 3 premium modern app icons (Electric Fusion, Cyber Shield, Prism Studio). Applied edge-to-edge with adaptive mipmaps.',
                    style: TextStyle(fontSize: 13, color: AppTheme.textMuted(context)),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: () => AppIconPreviewDialog.show(context),
                    icon: const Icon(Icons.palette_outlined, size: 16),
                    label: const Text('Choose Studio Icon'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Section: Keystores & Signing
          const Text(
            'APK & AAB Cryptographic Signing',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primarySky),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.vpn_key_outlined, color: AppTheme.warning, size: 22),
                      SizedBox(width: 10),
                      Text(
                        'Signing Profiles & Keystores',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Create, import, or manage PKCS#12 and JKS signing keystores. Keys are encrypted and securely stored on your device.',
                    style: TextStyle(fontSize: 13, color: AppTheme.textMuted(context)),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (ctx) => const KeystoreManagementDialog(),
                      );
                    },
                    icon: const Icon(Icons.key, size: 16),
                    label: const Text('Manage Keystores'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Section: G4F Gemini AI Configuration
          const Text(
            'AI Permission Intelligence',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primarySky),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.psychology_outlined, color: AppTheme.primarySky, size: 22),
                      SizedBox(width: 10),
                      Text(
                        'Optional AI Token / Cake Token',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Anonymous mode is active by default. If you have an API token from g4f.dev, you can paste it here to increase quota. If offline, the built-in deterministic static analyzer will be used.',
                    style: TextStyle(fontSize: 13, color: AppTheme.textMuted(context)),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _tokenController,
                    obscureText: _obscureToken,
                    decoration: InputDecoration(
                      labelText: 'API Token / Cake Token',
                      hintText: 'Leave empty for anonymous mode',
                      suffixIcon: IconButton(
                        icon: Icon(_obscureToken ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => _obscureToken = !_obscureToken),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      ElevatedButton.icon(
                        onPressed: _saveToken,
                        icon: const Icon(Icons.save_outlined, size: 16),
                        label: const Text('Save Token'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _isTestingConnection ? null : _testAiConnection,
                        icon: _isTestingConnection
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.network_check, size: 16),
                        label: const Text('Test Connection'),
                      ),
                    ],
                  ),
                  if (_testResult != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: (_isTestSuccess ? AppTheme.success : AppTheme.error)
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: (_isTestSuccess ? AppTheme.success : AppTheme.error)
                              .withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _isTestSuccess ? Icons.check_circle : Icons.error_outline,
                            color: _isTestSuccess ? AppTheme.success : AppTheme.error,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _testResult!,
                              style: TextStyle(
                                fontSize: 12,
                                color: _isTestSuccess ? AppTheme.success : AppTheme.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Section: About
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.primarySky.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.terminal, color: AppTheme.primarySky, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'HTML App Builder v1.0.0',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Offline, 100% On-Device Android APK & AAB Studio. No remote server tracking, complete privacy.',
                          style: TextStyle(fontSize: 12, color: AppTheme.textMuted(context)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
