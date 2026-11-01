import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../../../core/config/ai_config.dart';
import '../../../core/config/app_theme.dart';
import '../../../shared/providers.dart';
import '../../ai_permissions/data/nemotron_api_client.dart';
import '../../app_branding/presentation/app_icon_preview_dialog.dart';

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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.success,
          content: Text(
            token.isEmpty
                ? 'AI Token cleared. Anonymous mode active.'
                : 'AI Token securely saved!',
            style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
          ),
        ),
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
          _testResult = 'Connection successful! G4F Gemini 3.5 Flash Lite endpoint is online.';
        });
      } else {
        // Parse error message
        String errDetail = 'HTTP ${response.statusCode}';
        try {
          final json = jsonDecode(response.body);
          if (json is Map && json['error'] != null) {
            errDetail = json['error']['message'] ?? errDetail;
          }
        } catch (_) {}

        setState(() {
          _isTestSuccess = false;
          _testResult = 'Endpoint returned: $errDetail';
        });
      }
    } catch (e) {
      setState(() {
        _isTestSuccess = false;
        _testResult = 'Network error: $e';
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
      appBar: AppBar(
        title: const Text('Settings & Configuration'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Section: G4F Gemini 3.5 AI
          const Text(
            'G4F Gemini AI Configuration',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primarySky),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'AI Provider Endpoint',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppTheme.mutedText),
                  ),
                  const SizedBox(height: 4),
                  const SelectableText(
                    AIConfig.baseUrl,
                    style: TextStyle(fontSize: 13, fontFamily: 'monospace', color: AppTheme.neutralText),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Chat Completions Endpoint',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppTheme.mutedText),
                  ),
                  const SizedBox(height: 4),
                  const SelectableText(
                    AIConfig.endpoint,
                    style: TextStyle(fontSize: 12, fontFamily: 'monospace', color: AppTheme.neutralText),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'AI Model (ID)',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppTheme.mutedText),
                  ),
                  const SizedBox(height: 4),
                  const SelectableText(
                    AIConfig.model,
                    style: TextStyle(fontSize: 13, fontFamily: 'monospace', color: AppTheme.primarySky),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Label', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                            SelectableText(AIConfig.modelLabel, style: const TextStyle(fontSize: 11)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Server', style: TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                            SelectableText(AIConfig.server, style: const TextStyle(fontSize: 11)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 12),
                  const Text(
                    'Optional AI API Token / Cake Token',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Anonymous mode is the default. If you have a token from g4f.dev, paste it here for authenticated quota. It is stored securely on your device.',
                    style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                  ),
                  const SizedBox(height: 12),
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
                  Row(
                    children: [
                      ElevatedButton.icon(
                        onPressed: _saveToken,
                        icon: const Icon(Icons.save_outlined, size: 16),
                        label: const Text('Save Token'),
                      ),
                      const SizedBox(width: 12),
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
                        color: (_isTestSuccess ? AppTheme.success : AppTheme.error).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: (_isTestSuccess ? AppTheme.success : AppTheme.error).withValues(alpha: 0.3),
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

          const SizedBox(height: 24),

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
                      Icon(Icons.palette_outlined, color: AppTheme.primarySky, size: 22),
                      SizedBox(width: 8),
                      Text(
                        'Studio Launcher Icon Selection',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Preview and switch between 3 premium modern app icon designs. Changes apply immediately to the Android launcher icon across all densities without unwanted white borders.',
                    style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: () => AppIconPreviewDialog.show(context),
                    icon: const Icon(Icons.style_outlined, size: 16),
                    label: const Text('Preview & Choose App Icon'),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),

          // Section: Build Engine
          const Text(
            'Local Android Build Engine',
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
                      Icon(Icons.check_circle, color: AppTheme.success, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'Direct On-Device Standalone Builder',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Assembles native Capacitor 8 APKs locally using pure Dart packaging and APK v1/v2 signing. Fast, works offline, and requires zero cloud compiling.',
                    style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                  ),
                  const SizedBox(height: 12),
                  const Divider(),
                  const SizedBox(height: 8),
                  const Text(
                    'Secondary PRoot Toolchain',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Linux PRoot integration for running full ARM64 Gradle/Node toolchains on supported Android devices.',
                    style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),

          // Section: Appearance & Theme
          const Text(
            'Studio Appearance',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primarySky),
          ),
          const SizedBox(height: 8),
          Card(
            child: RadioGroup<ThemeMode>(
              groupValue: themeMode,
              onChanged: (mode) {
                if (mode != null) {
                  ref.read(themeModeProvider.notifier).setThemeMode(mode);
                }
              },
              child: const Column(
                children: [
                  RadioListTile<ThemeMode>(
                    title: Text('Dark Mode (Developer Slate)'),
                    value: ThemeMode.dark,
                  ),
                  RadioListTile<ThemeMode>(
                    title: Text('Light Mode'),
                    value: ThemeMode.light,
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

