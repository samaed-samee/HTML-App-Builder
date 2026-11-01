import 'package:flutter/material.dart';
import '../../../core/config/app_theme.dart';
import '../domain/app_branding_service.dart';

/// Interactive preview and selector dialog for HTML App Builder launcher icons.
class AppIconPreviewDialog extends StatefulWidget {
  final AppBrandingService brandingService;
  final VoidCallback? onIconChanged;

  const AppIconPreviewDialog({
    super.key,
    required this.brandingService,
    this.onIconChanged,
  });

  static Future<void> show(BuildContext context, {AppBrandingService? brandingService, VoidCallback? onIconChanged}) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AppIconPreviewDialog(
        brandingService: brandingService ?? AppBrandingService(),
        onIconChanged: onIconChanged,
      ),
    );
  }

  @override
  State<AppIconPreviewDialog> createState() => _AppIconPreviewDialogState();
}

class _AppIconPreviewDialogState extends State<AppIconPreviewDialog> {
  int _selectedIndex = 0;
  bool _isLoading = true;
  bool _isApplying = false;

  @override
  void initState() {
    super.initState();
    _loadCurrentSelection();
  }

  Future<void> _loadCurrentSelection() async {
    final idx = await widget.brandingService.getSelectedIconIndex();
    if (mounted) {
      setState(() {
        _selectedIndex = idx;
        _isLoading = false;
      });
    }
  }

  Future<void> _applySelection(int index) async {
    setState(() => _isApplying = true);
    final success = await widget.brandingService.applyIconToAndroidLauncher(index);
    if (!mounted) return;

    setState(() {
      if (success) _selectedIndex = index;
      _isApplying = false;
    });

    final opt = AppBrandingService.options[index];
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.success,
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.black, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Applied "${opt.name}" to HTML App Builder launcher icon!',
                  style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 3),
        ),
      );

      widget.onIconChanged?.call();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.error,
          content: Text('Failed to apply "${opt.name}" launcher icon.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppTheme.darkSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.darkBorder),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.primarySky.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.palette_outlined, color: AppTheme.primarySky, size: 26),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'HTML App Builder — App Icons',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Select a premium launcher icon for the studio. Edge-to-edge Android adaptive icons (Android 8 to 16).',
                          style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppTheme.mutedText),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Divider(color: AppTheme.darkBorder),
              const SizedBox(height: 16),

              // Content
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.separated(
                        itemCount: AppBrandingService.options.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 16),
                        itemBuilder: (ctx, index) {
                          final opt = AppBrandingService.options[index];
                          final isSelected = _selectedIndex == index;

                          return Container(
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppTheme.darkCardHover
                                  : AppTheme.darkCard,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? opt.accentColors.first
                                    : AppTheme.darkBorder,
                                width: isSelected ? 2 : 1,
                              ),
                            ),
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                // Icon Mockup Previews
                                Row(
                                  children: [
                                    // Squircle Preview
                                    Column(
                                      children: [
                                        Container(
                                          width: 68,
                                          height: 68,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(16),
                                            boxShadow: [
                                              BoxShadow(
                                                color: opt.accentColors.first.withValues(alpha: 0.35),
                                                blurRadius: 10,
                                                offset: const Offset(0, 4),
                                              ),
                                            ],
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: Image.asset(
                                            opt.assetPath,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) => Container(
                                              color: opt.accentColors.first,
                                              child: const Icon(Icons.image_not_supported, color: Colors.white),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        const Text(
                                          'Squircle',
                                          style: TextStyle(fontSize: 10, color: AppTheme.mutedText),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 12),
                                    // Circle Preview
                                    Column(
                                      children: [
                                        Container(
                                          width: 68,
                                          height: 68,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            boxShadow: [
                                              BoxShadow(
                                                color: opt.accentColors.last.withValues(alpha: 0.3),
                                                blurRadius: 10,
                                                offset: const Offset(0, 4),
                                              ),
                                            ],
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: Image.asset(
                                            opt.assetPath,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) => Container(
                                              color: opt.accentColors.last,
                                              child: const Icon(Icons.image_not_supported, color: Colors.white),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        const Text(
                                          'Circle',
                                          style: TextStyle(fontSize: 10, color: AppTheme.mutedText),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 18),

                                // Text Information
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        spacing: 8,
                                        runSpacing: 4,
                                        children: [
                                          Text(
                                            'Option ${index + 1}: ${opt.name}',
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white,
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: opt.accentColors.first.withValues(alpha: 0.2),
                                              borderRadius: BorderRadius.circular(6),
                                              border: Border.all(
                                                color: opt.accentColors.first.withValues(alpha: 0.4),
                                              ),
                                            ),
                                            child: Text(
                                              opt.subtitle,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: opt.accentColors.first,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          if (isSelected)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: AppTheme.success.withValues(alpha: 0.2),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.check, size: 12, color: AppTheme.success),
                                                  SizedBox(width: 4),
                                                  Text(
                                                    'ACTIVE ICON',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.bold,
                                                      color: AppTheme.success,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        opt.description,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.mutedText,
                                          height: 1.35,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      const Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          _TechBadge(label: 'Adaptive 108dp'),
                                          _TechBadge(label: 'Zero White Borders'),
                                          _TechBadge(label: 'Bicubic High-DPI'),
                                          _TechBadge(label: 'Android 10 - 16'),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(width: 14),

                                // Action Button
                                SizedBox(
                                  width: 130,
                                  child: ElevatedButton.icon(
                                    onPressed: (_isApplying || isSelected)
                                        ? null
                                        : () => _applySelection(index),
                                    icon: isSelected
                                        ? const Icon(Icons.check, size: 16)
                                        : const Icon(Icons.app_registration, size: 16),
                                    label: Text(isSelected ? 'Selected' : 'Apply Icon'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isSelected
                                          ? AppTheme.darkBorder
                                          : opt.accentColors.first,
                                      foregroundColor: isSelected ? Colors.white70 : Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 12),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),

              const SizedBox(height: 16),
              const Divider(color: AppTheme.darkBorder),
              const SizedBox(height: 12),

              // Bottom bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, size: 16, color: AppTheme.mutedText),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Icon updates apply to android/app/src/main/res/ mipmap densities immediately.',
                            style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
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

class _TechBadge extends StatelessWidget {
  final String label;
  const _TechBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.darkBorder.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 10, color: Colors.white70),
      ),
    );
  }
}
