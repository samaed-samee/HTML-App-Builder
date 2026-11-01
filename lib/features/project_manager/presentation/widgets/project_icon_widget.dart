import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../../../../core/config/app_theme.dart';
import '../../../../models/project.dart';
import '../../../../shared/providers.dart';

/// Renders the custom launcher icon for a project, auto-discovering
/// icons from project configuration or source web assets with graceful fallbacks.
class ProjectIconWidget extends ConsumerStatefulWidget {
  final Project project;
  final double size;
  final double borderRadius;

  const ProjectIconWidget({
    super.key,
    required this.project,
    this.size = 46.0,
    this.borderRadius = 12.0,
  });

  @override
  ConsumerState<ProjectIconWidget> createState() => _ProjectIconWidgetState();
}

class _ProjectIconWidgetState extends ConsumerState<ProjectIconWidget> {
  File? _resolvedIconFile;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _resolveProjectIcon();
  }

  @override
  void didUpdateWidget(covariant ProjectIconWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project.id != widget.project.id ||
        oldWidget.project.updatedAt != widget.project.updatedAt) {
      _resolveProjectIcon();
    }
  }

  Future<void> _resolveProjectIcon() async {
    try {
      final repo = ref.read(projectRepositoryProvider);
      final config = await repo.getConfiguration(widget.project.id);

      File? iconFile;

      // 1. Check explicitly configured icon in project configuration
      if (config?.appIconPath != null && config!.appIconPath!.isNotEmpty) {
        final f = File(config.appIconPath!);
        if (await f.exists()) {
          iconFile = f;
        }
      }

      // 2. If not found, search in project source and webRoot directories
      if (iconFile == null) {
        final searchDirs = [
          widget.project.webRootPath,
          widget.project.sourcePath,
        ];

        final commonNames = [
          'icon.png',
          'app_icon.png',
          'app-icon.png',
          'logo.png',
          'favicon.png',
          'icon.webp',
          'icon.jpg',
          'assets/icon.png',
          'assets/logo.png',
          'images/icon.png',
          'img/icon.png',
          'img/logo.png',
        ];

        for (final dirPath in searchDirs) {
          if (dirPath.isEmpty) continue;
          final d = Directory(dirPath);
          if (!await d.exists()) continue;

          for (final name in commonNames) {
            final f = File(p.join(d.path, name));
            if (await f.exists()) {
              iconFile = f;
              break;
            }
          }
          if (iconFile != null) break;
        }
      }

      if (mounted) {
        setState(() {
          _resolvedIconFile = iconFile;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasCustomIcon = _resolvedIconFile != null && !_isLoading;

    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: AppTheme.primaryOrange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(widget.borderRadius),
        border: Border.all(
          color: hasCustomIcon
              ? AppTheme.primaryOrange.withValues(alpha: 0.4)
              : AppTheme.borderCol(context),
          width: 1,
        ),
        boxShadow: hasCustomIcon
            ? [
                BoxShadow(
                  color: AppTheme.primaryOrange.withValues(alpha: 0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: hasCustomIcon
          ? Image.file(
              _resolvedIconFile!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _buildFallback(context),
            )
          : _buildFallback(context),
    );
  }

  Widget _buildFallback(BuildContext context) {
    final initial = widget.project.name.trim().isNotEmpty
        ? widget.project.name.trim()[0].toUpperCase()
        : 'W';

    return Center(
      child: Text(
        initial,
        style: const TextStyle(
          color: AppTheme.primaryOrange,
          fontWeight: FontWeight.bold,
          fontSize: 20,
        ),
      ),
    );
  }
}

