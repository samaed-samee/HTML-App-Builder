import 'package:flutter/material.dart';
import '../../../core/config/app_theme.dart';
import '../../../models/project.dart';
import '../data/native_conversion_repository.dart';
import '../domain/native_conversion_plan.dart';
import '../domain/native_feature_category.dart';
import '../domain/native_feature_finding.dart';
import 'widgets/feature_finding_card.dart';

/// Screen allowing developers to review, configure, and approve native feature conversions.
class NativeCompatibilityScreen extends StatefulWidget {
  final Project project;

  const NativeCompatibilityScreen({super.key, required this.project});

  @override
  State<NativeCompatibilityScreen> createState() => _NativeCompatibilityScreenState();
}

class _NativeCompatibilityScreenState extends State<NativeCompatibilityScreen> {
  final NativeConversionRepository _repository = NativeConversionRepository();
  NativeConversionPlan? _plan;
  bool _isLoading = true;
  bool _isSaving = false;
  NativeFeatureCategory? _selectedCategory;

  @override
  void initState() {
    super.initState();
    _loadOrAnalyzePlan();
  }

  Future<void> _loadOrAnalyzePlan({bool forceRefresh = false}) async {
    setState(() => _isLoading = true);
    try {
      final plan = await _repository.analyzeAndGeneratePlan(
        project: widget.project,
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _plan = plan;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.error,
            content: Text('Failed to analyze project: $e'),
          ),
        );
      }
    }
  }

  void _toggleApproval(int index, bool? val) {
    if (_plan == null) return;
    final updatedFindings = List<NativeFeatureFinding>.from(_plan!.findings);
    updatedFindings[index] = updatedFindings[index].copyWith(
      isApproved: val ?? false,
      conversionStatus: (val ?? false) ? 'approved' : 'ignored',
    );
    setState(() {
      _plan = _plan!.copyWith(findings: updatedFindings, updatedAt: DateTime.now());
    });
  }

  void _applyAllCompatible() {
    if (_plan == null) return;
    final updated = _plan!.findings.map((f) {
      if (f.isCompatible) {
        return f.copyWith(isApproved: true, conversionStatus: 'approved');
      }
      return f;
    }).toList();
    setState(() {
      _plan = _plan!.copyWith(findings: updated, updatedAt: DateTime.now());
    });
  }

  void _deselectAll() {
    if (_plan == null) return;
    final updated = _plan!.findings.map((f) => f.copyWith(isApproved: false, conversionStatus: 'ignored')).toList();
    setState(() {
      _plan = _plan!.copyWith(findings: updated, updatedAt: DateTime.now());
    });
  }

  Future<void> _savePlan() async {
    if (_plan == null) return;
    setState(() => _isSaving = true);
    try {
      await _repository.saveConversionPlan(_plan!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.success,
            content: Text(
              '${_plan!.approvedCount} native feature conversions saved for project!',
              style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Native Compatibility Analysis – ${widget.project.name}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Re-Analyze Source Files',
            onPressed: () => _loadOrAnalyzePlan(forceRefresh: true),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Analyzing HTML, JS & Web APIs with Native Conversion Engine...'),
                ],
              ),
            )
          : _buildContent(),
      bottomNavigationBar: _plan != null ? _buildBottomBar() : null,
    );
  }

  Widget _buildContent() {
    if (_plan == null || _plan!.findings.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle_outline, size: 56, color: AppTheme.success),
              const SizedBox(height: 16),
              const Text(
                'No Complex Browser APIs Detected',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'This web app uses standard mobile-friendly web layout without blocking dialogs or non-native web APIs.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.mutedText),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () => _loadOrAnalyzePlan(forceRefresh: true),
                icon: const Icon(Icons.refresh),
                label: const Text('Re-Scan Project'),
              ),
            ],
          ),
        ),
      );
    }

    final filteredFindings = _selectedCategory == null
        ? _plan!.findings
        : _plan!.findings.where((f) => f.category == _selectedCategory).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Summary Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.darkCard,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.darkBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.auto_awesome, color: AppTheme.primarySky, size: 22),
                  const SizedBox(width: 8),
                  const Text(
                    'AI Native Conversion Engine',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const Spacer(),
                  Text(
                    '${_plan!.compatibleCount} of ${_plan!.totalCount} Compatible',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.success, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'The engine inspects your HTML and JavaScript files and replaces browser-based APIs (dialogs, clipboard, share, mailto, back-button) with high-performance native Android implementations.',
                style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _buildStatTile('Detected', '${_plan!.totalCount}', AppTheme.primarySky),
                  const SizedBox(width: 10),
                  _buildStatTile('Compatible', '${_plan!.compatibleCount}', AppTheme.success),
                  const SizedBox(width: 10),
                  _buildStatTile('Plugins', '${_plan!.requiredPlugins.length}', Colors.amber),
                  const SizedBox(width: 10),
                  _buildStatTile('Permissions', '${_plan!.requiredPermissions.length}', Colors.orange),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Quick Action Bar
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _applyAllCompatible,
                  icon: const Icon(Icons.done_all, size: 16),
                  label: const Text('Apply All Compatible', style: TextStyle(fontSize: 12)),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
                ),
                TextButton(
                  onPressed: _deselectAll,
                  child: const Text('Deselect All', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            Text(
              '${_plan!.approvedCount} selected',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.primarySky),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Category Filter Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChip(
                label: Text('All (${_plan!.totalCount})'),
                selected: _selectedCategory == null,
                onSelected: (_) => setState(() => _selectedCategory = null),
                selectedColor: AppTheme.primarySky.withValues(alpha: 0.25),
              ),
              const SizedBox(width: 6),
              for (final cat in NativeFeatureCategory.values)
                if (_plan!.findings.any((f) => f.category == cat)) ...[
                  FilterChip(
                    label: Text('${cat.displayName} (${_plan!.findings.where((f) => f.category == cat).length})'),
                    selected: _selectedCategory == cat,
                    onSelected: (selected) => setState(() => _selectedCategory = selected ? cat : null),
                    selectedColor: AppTheme.primarySky.withValues(alpha: 0.25),
                  ),
                  const SizedBox(width: 6),
                ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Findings List
        for (int i = 0; i < filteredFindings.length; i++)
          FeatureFindingCard(
            finding: filteredFindings[i],
            onToggleApproval: (val) {
              final originalIndex = _plan!.findings.indexOf(filteredFindings[i]);
              _toggleApproval(originalIndex, val);
            },
          ),
      ],
    );
  }

  Widget _buildStatTile(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: color)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 10, color: AppTheme.mutedText)),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        color: AppTheme.darkCard,
        border: Border(top: BorderSide(color: AppTheme.darkBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_plan!.approvedCount} native conversions active',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                Text(
                  _plan!.requiredPermissions.isEmpty
                      ? 'No extra permissions needed.'
                      : '${_plan!.requiredPermissions.length} permissions auto-managed.',
                  style: const TextStyle(fontSize: 11, color: AppTheme.mutedText),
                ),
              ],
            ),
          ),
          ElevatedButton.icon(
            onPressed: _isSaving ? null : _savePlan,
            icon: _isSaving
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save, size: 16),
            label: const Text('Save Settings'),
          ),
        ],
      ),
    );
  }
}

