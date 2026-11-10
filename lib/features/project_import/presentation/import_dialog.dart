import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_theme.dart';
import '../../../shared/providers.dart';
import '../domain/project_importer.dart';

class ImportProjectDialog extends ConsumerStatefulWidget {
  final int initialTab;
  const ImportProjectDialog({super.key, this.initialTab = 0});

  @override
  ConsumerState<ImportProjectDialog> createState() => _ImportProjectDialogState();
}

class _ImportProjectDialogState extends ConsumerState<ImportProjectDialog> {
  final _nameController = TextEditingController();
  final _packageIdController = TextEditingController();
  final _urlController = TextEditingController();
  bool _isImporting = false;
  String? _errorMessage;
  late int _selectedTab; // 0 = ZIP, 1 = Individual files, 2 = Website URL
  List<File> _selectedFiles = [];
  File? _selectedZipFile;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab.clamp(0, 2);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _packageIdController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  void _onUrlChanged(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;

    String urlToParse = clean;
    if (!urlToParse.startsWith('http://') && !urlToParse.startsWith('https://')) {
      urlToParse = 'https://$urlToParse';
    }

    try {
      final uri = Uri.parse(urlToParse);
      if (uri.host.isNotEmpty) {
        final hostParts = uri.host.split('.');
        if (hostParts.length >= 2) {
          final domainName = hostParts.length > 2 && hostParts.first == 'www'
              ? hostParts[1]
              : hostParts[0];
          final derivedName = domainName
              .split(RegExp(r'[-_]'))
              .map((w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '')
              .join(' ');
          if (_nameController.text.isEmpty) {
            _nameController.text = derivedName;
          }

          final cleanDomain = domainName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
          if (_packageIdController.text.isEmpty && cleanDomain.isNotEmpty) {
            _packageIdController.text = 'com.$cleanDomain.app';
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _pasteFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (data?.text != null && data!.text!.trim().isNotEmpty) {
        final text = data.text!.trim();
        _urlController.text = text;
        _onUrlChanged(text);
        setState(() => _errorMessage = null);
      }
    } catch (_) {}
  }

  Future<void> _pickZipFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip'],
      );

      if (result != null && result.files.single.path != null) {
        setState(() {
          _selectedZipFile = File(result.files.single.path!);
          if (_nameController.text.isEmpty) {
            _nameController.text = result.files.single.name.replaceAll('.zip', '');
          }
          _errorMessage = null;
        });
      }
    } catch (e) {
      setState(() => _errorMessage = 'Failed to select file: $e');
    }
  }

  Future<void> _pickIndividualFiles() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.any,
      );

      if (result != null && result.paths.isNotEmpty) {
        setState(() {
          _selectedFiles = result.paths
              .where((path) => path != null)
              .map((path) => File(path!))
              .toList();
          if (_nameController.text.isEmpty && _selectedFiles.isNotEmpty) {
            _nameController.text = 'MyWebApp';
          }
          _errorMessage = null;
        });
      }
    } catch (e) {
      setState(() => _errorMessage = 'Failed to select files: $e');
    }
  }

  Future<void> _executeImport() async {
    if (_selectedTab == 0 && _selectedZipFile == null) {
      setState(() => _errorMessage = 'Please choose a ZIP archive to import.');
      return;
    }
    if (_selectedTab == 1 && _selectedFiles.isEmpty) {
      setState(() => _errorMessage = 'Please select at least one file (HTML/JS/CSS).');
      return;
    }
    if (_selectedTab == 2 && _urlController.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Please enter or paste a valid website URL.');
      return;
    }

    setState(() {
      _isImporting = true;
      _errorMessage = null;
    });

    try {
      final fileStorage = ref.read(fileStorageServiceProvider);
      final projectRepo = ref.read(projectRepositoryProvider);
      final importer = ProjectImporter(
        fileStorageService: fileStorage,
        projectRepository: projectRepo,
      );

      final customName = _nameController.text.trim().isEmpty ? null : _nameController.text.trim();
      final customPkg = _packageIdController.text.trim().isEmpty ? null : _packageIdController.text.trim();

      if (_selectedTab == 0) {
        await importer.importZipFile(
          _selectedZipFile!,
          customName: customName,
          customPackageId: customPkg,
        );
      } else if (_selectedTab == 1) {
        await importer.importIndividualFiles(
          _selectedFiles,
          projectName: customName ?? 'MyWebApp',
          customPackageId: customPkg,
        );
      } else {
        await importer.importWebsiteUrl(
          url: _urlController.text.trim(),
          customName: customName,
          customPackageId: customPkg,
        );
      }

      await ref.read(projectsProvider.notifier).refresh();

      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.success,
            content: Text(
              _selectedTab == 2
                  ? 'Website imported successfully! Ready to build APK.'
                  : 'Project imported successfully!',
              style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
            ),
          ),
        );
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isImporting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        constraints: BoxConstraints(
          maxWidth: 520,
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
                      'Import Project',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: _isImporting ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(
                    value: 0,
                    label: Text('ZIP'),
                    icon: Icon(Icons.folder_zip_outlined),
                  ),
                  ButtonSegment(
                    value: 1,
                    label: Text('Files'),
                    icon: Icon(Icons.insert_drive_file_outlined),
                  ),
                  ButtonSegment(
                    value: 2,
                    label: Text('Website URL'),
                    icon: Icon(Icons.language_rounded),
                  ),
                ],
                selected: {_selectedTab},
                onSelectionChanged: (set) {
                  setState(() {
                    _selectedTab = set.first;
                    _errorMessage = null;
                  });
                },
              ),
              const SizedBox(height: 20),
              if (_selectedTab == 0) ...[
                OutlinedButton.icon(
                  onPressed: _isImporting ? null : _pickZipFile,
                  icon: const Icon(Icons.upload_file),
                  label: Text(_selectedZipFile == null ? 'Select ZIP Archive...' : 'Change ZIP Archive'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
                if (_selectedZipFile != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Selected: ${_selectedZipFile!.path.split(Platform.pathSeparator).last}',
                    style: const TextStyle(fontSize: 12, color: AppTheme.primarySky),
                  ),
                ],
              ] else if (_selectedTab == 1) ...[
                OutlinedButton.icon(
                  onPressed: _isImporting ? null : _pickIndividualFiles,
                  icon: const Icon(Icons.add_circle_outline),
                  label: Text(_selectedFiles.isEmpty
                      ? 'Select HTML, CSS, JS Files...'
                      : 'Add / Change Files (${_selectedFiles.length} selected)'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
                if (_selectedFiles.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${_selectedFiles.length} files selected',
                    style: const TextStyle(fontSize: 12, color: AppTheme.primarySky),
                  ),
                ],
              ] else ...[
                // Website URL Tab
                TextField(
                  controller: _urlController,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  enableSuggestions: false,
                  onChanged: _onUrlChanged,
                  decoration: InputDecoration(
                    labelText: 'Website URL',
                    hintText: 'https://example.com',
                    prefixIcon: const Icon(Icons.link_rounded),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.paste_rounded, size: 20),
                      tooltip: 'Paste from clipboard',
                      onPressed: _isImporting ? null : _pasteFromClipboard,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.primarySky.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.primarySky.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline_rounded, color: AppTheme.primarySky, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Converts any web URL into an installable Android app with offline connection retry, back navigation, and full hardware permissions.',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 11.5,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'App Name (Optional)',
                  hintText: 'e.g. My Portfolio',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _packageIdController,
                decoration: const InputDecoration(
                  labelText: 'Android Package ID (Optional)',
                  hintText: 'e.g. com.example.myportfolio',
                  prefixIcon: Icon(Icons.fingerprint),
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.error.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: AppTheme.error, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: AppTheme.error, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: _isImporting ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: _isImporting ? null : _executeImport,
                    child: _isImporting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                          )
                        : Text(_selectedTab == 2 ? 'Create Web App' : 'Import & Analyze'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
