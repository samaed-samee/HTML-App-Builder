import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_theme.dart';
import '../../../shared/providers.dart';
import '../../signing_manager/presentation/keystore_management_dialog.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isClearingCache = false;
  String? _storagePath;

  @override
  void initState() {
    super.initState();
    _loadStorageInfo();
  }

  Future<void> _loadStorageInfo() async {
    final storage = ref.read(fileStorageServiceProvider);
    final baseDir = await storage.getBaseDir();
    if (mounted) {
      setState(() {
        _storagePath = baseDir.path;
      });
    }
  }

  Future<void> _clearCache() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.cleaning_services_outlined, color: AppTheme.primarySky),
            SizedBox(width: 10),
            Text('Clear Build Cache?'),
          ],
        ),
        content: const Text(
          'This will purge temporary build artifacts and unpacked compilation caches. Your saved projects and signing keystores will NOT be affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primarySky),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear Cache'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _isClearingCache = true);
      try {
        final storage = ref.read(fileStorageServiceProvider);
        final freedBytes = await storage.clearBuildCache();
        final kbFreed = (freedBytes / 1024).toStringAsFixed(1);
        if (mounted) {
          AppToast.show(
            context,
            'Build cache cleared! Freed $kbFreed KB.',
            icon: Icons.check_circle_outline,
          );
        }
      } catch (e) {
        if (mounted) {
          AppToast.show(
            context,
            'Failed to clear cache: $e',
            isError: true,
          );
        }
      } finally {
        if (mounted) {
          setState(() => _isClearingCache = false);
        }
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
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          // Header Card with Logo & About
          _buildAppHeaderCard(context),
          const SizedBox(height: 20),

          // Section 1: Appearance & Theme Mode
          _buildAppearanceCard(context, themeMode),
          const SizedBox(height: 20),

          // Section 2: Cryptographic Keystores & Signing
          _buildKeystoreCard(context),
          const SizedBox(height: 20),

          // Section 3: Storage & Build Cache
          _buildStorageCard(context),
          const SizedBox(height: 20),

          // Section 4: Engine Architecture & Diagnostics
          _buildDiagnosticsCard(context),
        ],
      ),
    );
  }

  Widget _buildAppHeaderCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardBg(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderCol(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // App Logo
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.asset(
              'assets/icons/app_logo.png',
              width: 68,
              height: 68,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: AppTheme.primarySky.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.apps, size: 36, color: AppTheme.primarySky),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'HTML App Builder',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.primarySky,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'v1.0.0',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Offline On-Device Android APK & AAB Studio',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.textMuted(context),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppTheme.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '100% Offline • Zero Telemetry',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.textMuted(context),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppearanceCard(BuildContext context, ThemeMode themeMode) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.cardBg(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderCol(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.palette_outlined, color: AppTheme.primarySky, size: 22),
              SizedBox(width: 10),
              Text(
                'Interface Appearance',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Choose your preferred studio interface lighting style.',
            style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted(context)),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.system,
                  label: Text('System'),
                  icon: Icon(Icons.brightness_auto, size: 16),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.dark,
                  label: Text('Dark'),
                  icon: Icon(Icons.dark_mode_outlined, size: 16),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.light,
                  label: Text('Light'),
                  icon: Icon(Icons.light_mode_outlined, size: 16),
                ),
              ],
              selected: {themeMode},
              onSelectionChanged: (Set<ThemeMode> newSelection) {
                ref.read(themeModeProvider.notifier).setThemeMode(newSelection.first);
              },
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: const BoxDecoration(
                  color: AppTheme.primarySky,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Accent: Electric Orange (#FF7A00)',
                style: TextStyle(fontSize: 12, color: AppTheme.textMuted(context)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKeystoreCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.cardBg(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderCol(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.vpn_key_outlined, color: AppTheme.warning, size: 22),
              SizedBox(width: 10),
              Text(
                'APK & AAB Signing Keystores',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Create, import, or manage PKCS#12 and JKS cryptographic signing keys for Google Play and side-loading. Keystores are AES-256 encrypted on this device.',
            style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted(context)),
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
            label: const Text('Manage Signing Keystores'),
          ),
        ],
      ),
    );
  }

  Widget _buildStorageCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.cardBg(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderCol(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.storage_outlined, color: AppTheme.secondaryIndigo, size: 22),
              SizedBox(width: 10),
              Text(
                'Storage & Cache Sandboxing',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Local storage sandbox for compiled APK outputs, temporary build extraction, and project assets.',
            style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted(context)),
          ),
          if (_storagePath != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.borderCol(context)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.folder_open, size: 16, color: AppTheme.primarySky),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _storagePath!,
                      style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _isClearingCache ? null : _clearCache,
            icon: _isClearingCache
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.delete_sweep_outlined, size: 16),
            label: const Text('Clear Build Cache'),
          ),
        ],
      ),
    );
  }

  Widget _buildDiagnosticsCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.cardBg(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderCol(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.memory_outlined, color: AppTheme.success, size: 22),
              SizedBox(width: 10),
              Text(
                'Engine Architecture & Diagnostics',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildDiagnosticRow(
            context,
            'Compilation Engine',
            'Pure-Dart Binary AXML Compiler',
            Icons.speed,
          ),
          const Divider(height: 16),
          _buildDiagnosticRow(
            context,
            'Android Target Support',
            'Android 10 to Android 15+ (API 29–35+)',
            Icons.android,
          ),
          const Divider(height: 16),
          _buildDiagnosticRow(
            context,
            'Code & Permission Analysis',
            'Deterministic Static AST & Regex (100% Offline)',
            Icons.verified_user_outlined,
          ),
          const Divider(height: 16),
          _buildDiagnosticRow(
            context,
            'Signing Signature Schemes',
            'APK Signature Scheme v2 & v3 (Pure Dart)',
            Icons.lock_outline,
          ),
        ],
      ),
    );
  }

  Widget _buildDiagnosticRow(
    BuildContext context,
    String title,
    String value,
    IconData icon,
  ) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppTheme.textMuted(context)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(fontSize: 11, color: AppTheme.textMuted(context)),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
