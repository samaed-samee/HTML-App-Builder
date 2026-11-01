import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_theme.dart';
import '../../../shared/providers.dart';
import '../domain/project_importer.dart';

class ImportProjectDialog extends ConsumerStatefulWidget {
  const ImportProjectDialog({super.key});

  @override
  ConsumerState<ImportProjectDialog> createState() => _ImportProjectDialogState();
}

class _ImportProjectDialogState extends ConsumerState<ImportProjectDialog> {
  final _nameController = TextEditingController();
  final _packageIdController = TextEditingController();
  bool _isImporting = false;
  String? _errorMessage;
  int _selectedTab = 0; // 0 = ZIP, 1 = Individual files
  List<File> _selectedFiles = [];
  File? _selectedZipFile;

  @override
  void dispose() {
    _nameController.dispose();
    _packageIdController.dispose();
    super.dispose();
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
      } else {
        await importer.importIndividualFiles(
          _selectedFiles,
          projectName: customName ?? 'MyWebApp',
          customPackageId: customPkg,
        );
      }

      await ref.read(projectsProvider.notifier).refresh();

      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppTheme.success,
            content: Text(
              'Project imported successfully!',
              style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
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
                    label: Text('ZIP Project'),
                    icon: Icon(Icons.folder_zip_outlined),
                  ),
                  ButtonSegment(
                    value: 1,
                    label: Text('Individual Files'),
                    icon: Icon(Icons.insert_drive_file_outlined),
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
              ] else ...[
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
                        : const Text('Import & Analyze'),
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

