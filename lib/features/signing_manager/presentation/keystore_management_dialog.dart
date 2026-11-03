import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_theme.dart';
import '../../../models/signing_profile.dart';
import '../../../shared/providers.dart';
import '../domain/keystore_generator.dart';
import '../domain/keystore_service.dart';

class KeystoreManagementDialog extends ConsumerStatefulWidget {
  final bool restrictDefault;

  const KeystoreManagementDialog({
    super.key,
    this.restrictDefault = false,
  });

  @override
  ConsumerState<KeystoreManagementDialog> createState() => _KeystoreManagementDialogState();
}

class _KeystoreManagementDialogState extends ConsumerState<KeystoreManagementDialog> {
  int _selectedTab = 0; // 0 = Select/Saved, 1 = Generate, 2 = Import

  // New Keystore Form Controllers
  final _fileNameCtrl = TextEditingController(text: 'release.keystore');
  final _passwordCtrl = TextEditingController();
  final _aliasCtrl = TextEditingController(text: 'release_key');
  final _cnCtrl = TextEditingController(text: 'Android Developer');
  final _orgCtrl = TextEditingController(text: 'Mobile App Studio');
  final _cityCtrl = TextEditingController(text: 'City');
  final _stateCtrl = TextEditingController(text: 'State');
  final _countryCtrl = TextEditingController(text: 'US');
  final int _validityYears = 25;

  // Import Form Controllers
  File? _importedFile;
  final _importAliasCtrl = TextEditingController();
  final _importPassCtrl = TextEditingController();

  bool _isLoading = false;
  String? _errorMessage;
  List<SigningProfile> _profiles = [];

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    final storage = ref.read(fileStorageServiceProvider);
    final db = ref.read(appDatabaseProvider);
    final service = KeystoreService(fileStorageService: storage, appDatabase: db);
    final list = await service.getAllProfiles();
    if (mounted) {
      final hasCustomKey = list.any((p) => !p.isBuiltInDefault);
      setState(() {
        _profiles = list;
        if (widget.restrictDefault && !hasCustomKey) {
          _selectedTab = 1;
        }
      });
    }
  }

  @override
  void dispose() {
    _fileNameCtrl.dispose();
    _passwordCtrl.dispose();
    _aliasCtrl.dispose();
    _cnCtrl.dispose();
    _orgCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _countryCtrl.dispose();
    _importAliasCtrl.dispose();
    _importPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _generateKeystore() async {
    final pass = _passwordCtrl.text.trim();
    final alias = _aliasCtrl.text.trim();
    final fileName = _fileNameCtrl.text.trim();

    if (pass.length < 6) {
      setState(() => _errorMessage = 'Password must be at least 6 characters long.');
      return;
    }
    if (alias.isEmpty || fileName.isEmpty) {
      setState(() => _errorMessage = 'Alias and Filename cannot be empty.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final storage = ref.read(fileStorageServiceProvider);
      final db = ref.read(appDatabaseProvider);
      final service = KeystoreService(fileStorageService: storage, appDatabase: db);

      final profile = await service.generateKeystore(
        profileName: 'Release Key ($alias)',
        isDefault: false,
        params: KeystoreParams(
          fileName: fileName,
          keystorePassword: pass,
          keyAlias: alias,
          keyPassword: pass,
          validityYears: _validityYears,
          commonName: _cnCtrl.text.trim(),
          organization: _orgCtrl.text.trim(),
          city: _cityCtrl.text.trim(),
          state: _stateCtrl.text.trim(),
          countryCode: _countryCtrl.text.trim().toUpperCase(),
        ),
      );

      if (mounted) {
        Navigator.pop(context, profile);
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to generate keystore: $e';
      });
    }
  }

  Future<void> _pickAndImportKeystore() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
      );

      if (result != null && result.files.single.path != null) {
        setState(() {
          _importedFile = File(result.files.single.path!);
          _errorMessage = null;
        });
      }
    } catch (e) {
      setState(() => _errorMessage = 'File selection error: $e');
    }
  }

  Future<void> _importKeystore() async {
    if (_importedFile == null) {
      setState(() => _errorMessage = 'Please select a keystore file to import.');
      return;
    }
    final alias = _importAliasCtrl.text.trim();
    final pass = _importPassCtrl.text.trim();

    if (alias.isEmpty || pass.isEmpty) {
      setState(() => _errorMessage = 'Alias and Password are required.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final storage = ref.read(fileStorageServiceProvider);
      final db = ref.read(appDatabaseProvider);
      final service = KeystoreService(fileStorageService: storage, appDatabase: db);

      final profile = await service.importKeystore(
        sourceFile: _importedFile!,
        profileName: 'Imported ($alias)',
        keyAlias: alias,
        password: pass,
      );

      if (mounted) {
        Navigator.pop(context, profile);
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to import keystore: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        constraints: BoxConstraints(
          maxWidth: 540,
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Android Keystore Manager',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Saved Keys')),
                  ButtonSegment(value: 1, label: Text('Generate New')),
                  ButtonSegment(value: 2, label: Text('Import')),
                ],
                selected: {_selectedTab},
                onSelectionChanged: (set) => setState(() {
                  _selectedTab = set.first;
                  _errorMessage = null;
                }),
              ),
              const SizedBox(height: 16),

              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.error.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(color: AppTheme.error, fontSize: 13),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              if (_selectedTab == 0) ...[
                // Saved Profiles List
                if (widget.restrictDefault) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.warning.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.info_outline, color: AppTheme.warning, size: 18),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Google Play requires developer-owned keystores for AAB. Default keys are blocked for AAB builds.',
                            style: TextStyle(fontSize: 12, color: AppTheme.warning),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_profiles.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No keystores saved yet. Generate or import one.',
                        style: TextStyle(color: AppTheme.mutedText),
                      ),
                    ),
                  )
                else
                  ..._profiles.map((p) {
                    final isBlocked = widget.restrictDefault && p.isBuiltInDefault;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: isBlocked
                              ? AppTheme.error.withValues(alpha: 0.3)
                              : AppTheme.borderCol(context),
                        ),
                      ),
                      color: isBlocked
                          ? AppTheme.error.withValues(alpha: 0.04)
                          : AppTheme.cardBg(context),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: (isBlocked ? AppTheme.error : AppTheme.primarySky)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                isBlocked ? Icons.lock_outline_rounded : Icons.vpn_key_rounded,
                                color: isBlocked ? AppTheme.error : AppTheme.primarySky,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          p.profileName,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            color: isBlocked ? AppTheme.mutedText : null,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (p.isBuiltInDefault) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: (isBlocked ? AppTheme.error : AppTheme.primarySky)
                                                .withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(4),
                                            border: Border.all(
                                              color: (isBlocked ? AppTheme.error : AppTheme.primarySky)
                                                  .withValues(alpha: 0.4),
                                            ),
                                          ),
                                          child: Text(
                                            isBlocked ? 'Blocked for AAB' : 'Default Key',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: isBlocked ? AppTheme.error : AppTheme.primarySky,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    isBlocked
                                        ? 'Default keys are not accepted by Google Play Console. Please select or create a custom key.'
                                        : 'Alias: ${p.keyAlias}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isBlocked
                                          ? AppTheme.error.withValues(alpha: 0.85)
                                          : AppTheme.mutedText,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton(
                              onPressed: isBlocked ? null : () => Navigator.pop(context, p),
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                visualDensity: VisualDensity.compact,
                                backgroundColor: isBlocked ? Colors.grey.withValues(alpha: 0.15) : null,
                              ),
                              child: Text(
                                isBlocked ? 'Blocked' : 'Use Key',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isBlocked ? AppTheme.mutedText : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ] else if (_selectedTab == 1) ...[
                // Generate New Keystore Tab
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.warning.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: AppTheme.warning, size: 20),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Keep this keystore and password safe. If lost, you will not be able to publish updates to your app.',
                          style: TextStyle(fontSize: 12, color: AppTheme.warning),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _fileNameCtrl,
                  decoration: const InputDecoration(labelText: 'Keystore File Name', hintText: 'release.keystore'),
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (ctx, constraints) {
                    final isCompact = constraints.maxWidth < 420;
                    if (isCompact) {
                      return Column(
                        children: [
                          TextField(
                            controller: _aliasCtrl,
                            decoration: const InputDecoration(labelText: 'Key Alias', hintText: 'my_key'),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _passwordCtrl,
                            obscureText: true,
                            decoration: const InputDecoration(labelText: 'Password (min 6 chars)'),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _cnCtrl,
                            decoration: const InputDecoration(labelText: 'Your Name (CN)'),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _orgCtrl,
                            decoration: const InputDecoration(labelText: 'Organization (O)'),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _cityCtrl,
                            decoration: const InputDecoration(labelText: 'City (L)'),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _countryCtrl,
                            maxLength: 2,
                            decoration: const InputDecoration(labelText: 'Country Code (e.g. US, IN)'),
                          ),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _aliasCtrl,
                                decoration: const InputDecoration(labelText: 'Key Alias', hintText: 'my_key'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _passwordCtrl,
                                obscureText: true,
                                decoration: const InputDecoration(labelText: 'Password (min 6 chars)'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _cnCtrl,
                                decoration: const InputDecoration(labelText: 'Your Name (CN)'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _orgCtrl,
                                decoration: const InputDecoration(labelText: 'Organization (O)'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _cityCtrl,
                                decoration: const InputDecoration(labelText: 'City (L)'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _countryCtrl,
                                maxLength: 2,
                                decoration: const InputDecoration(labelText: 'Country Code (e.g. US, IN)'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.end,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _isLoading ? null : _generateKeystore,
                      icon: _isLoading
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.vpn_key),
                      label: const Text('Generate Keystore & Select'),
                    ),
                  ],
                ),
              ] else ...[
                // Import Keystore Tab
                OutlinedButton.icon(
                  onPressed: _pickAndImportKeystore,
                  icon: const Icon(Icons.file_open),
                  label: Text(_importedFile == null ? 'Select .keystore / .jks File' : 'Change Keystore File'),
                ),
                if (_importedFile != null) ...[
                  const SizedBox(height: 6),
                  Text('Selected: ${_importedFile!.path}', style: const TextStyle(fontSize: 12, color: AppTheme.primarySky)),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _importAliasCtrl,
                  decoration: const InputDecoration(labelText: 'Key Alias'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _importPassCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Keystore Password'),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _isLoading ? null : _importKeystore,
                      icon: const Icon(Icons.file_upload),
                      label: const Text('Import & Select Key'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
