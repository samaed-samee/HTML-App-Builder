import 'package:flutter/material.dart';
import '../../../core/config/app_theme.dart';
import '../domain/app_branding_service.dart';

/// Modern interactive preview and selector dialog for HTML App Builder launcher icons.
class AppIconPreviewDialog extends StatefulWidget {
  final AppBrandingService brandingService;
  final VoidCallback? onIconChanged;

  const AppIconPreviewDialog({
    super.key,
    required this.brandingService,
    this.onIconChanged,
  });

  static Future<void> show(
    BuildContext context, {
    AppBrandingService? brandingService,
    VoidCallback? onIconChanged,
  }) {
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
      AppToast.show(
        context,
        'Applied "${opt.name}" as studio launcher icon!',
        icon: Icons.check_circle,
      );
      widget.onIconChanged?.call();
    } else {
      AppToast.show(
        context,
        'Failed to apply "${opt.name}".',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppTheme.surfaceBg(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppTheme.borderCol(context)),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(22),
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
                    child: const Icon(Icons.palette_outlined, color: AppTheme.primarySky, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Studio Launcher Icons',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.textMain(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Choose an edge-to-edge adaptive icon design for HTML App Builder.',
                          style: TextStyle(fontSize: 12, color: AppTheme.textMuted(context)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: AppTheme.textMuted(context)),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Divider(height: 1, color: AppTheme.borderCol(context)),
              const SizedBox(height: 16),

              // Content
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.separated(
                        itemCount: AppBrandingService.options.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 14),
                        itemBuilder: (ctx, index) {
                          final opt = AppBrandingService.options[index];
                          final isSelected = _selectedIndex == index;

                          return InkWell(
                            onTap: _isApplying ? null : () => _applySelection(index),
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppTheme.primarySky.withValues(alpha: 0.08)
                                    : AppTheme.cardBg(context),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected
                                      ? AppTheme.primarySky
                                      : AppTheme.borderCol(context),
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  // Icon Mockup Preview
                                  Container(
                                    width: 64,
                                    height: 64,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(14),
                                      boxShadow: [
                                        BoxShadow(
                                          color: opt.accentColors.first.withValues(alpha: 0.3),
                                          blurRadius: 8,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: Image.asset(
                                      opt.assetPath,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  const SizedBox(width: 16),

                                  // Information
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              opt.name,
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                                color: AppTheme.textMain(context),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            if (isSelected)
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                    horizontal: 7, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: AppTheme.success.withValues(alpha: 0.15),
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: const Text(
                                                  'ACTIVE',
                                                  style: TextStyle(
                                                    color: AppTheme.success,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          opt.subtitle,
                                          style: TextStyle(
                                            color: AppTheme.primarySky,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          opt.description,
                                          style: TextStyle(
                                            color: AppTheme.textMuted(context),
                                            fontSize: 11,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Radio selection indicator
                                  const SizedBox(width: 8),
                                  Icon(
                                    isSelected
                                        ? Icons.check_circle
                                        : Icons.radio_button_unchecked,
                                    color: isSelected
                                        ? AppTheme.primarySky
                                        : AppTheme.textMuted(context),
                                    size: 24,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),

              const SizedBox(height: 14),
              Divider(height: 1, color: AppTheme.borderCol(context)),
              const SizedBox(height: 12),

              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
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
