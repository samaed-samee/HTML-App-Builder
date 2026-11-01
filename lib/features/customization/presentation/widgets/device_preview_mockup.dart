import 'dart:io';
import 'package:flutter/material.dart';
import '../../../../core/config/app_theme.dart';

class DevicePreviewMockup extends StatelessWidget {
  final String appName;
  final String displayMode;
  final bool showStatusBar;
  final String statusBarColor;
  final String statusBarIconColor;
  final bool showNavigationBar;
  final String navigationBarColor;
  final String navigationBarIconColor;
  final String? appIconPath;

  const DevicePreviewMockup({
    super.key,
    required this.appName,
    required this.displayMode,
    required this.showStatusBar,
    required this.statusBarColor,
    required this.statusBarIconColor,
    required this.showNavigationBar,
    required this.navigationBarColor,
    required this.navigationBarIconColor,
    this.appIconPath,
  });

  Color _parseHex(String hex, Color fallback) {
    try {
      final clean = hex.replaceAll('#', '').trim().toLowerCase();
      if (clean == 'transparent' || clean == '00000000') {
        return Colors.transparent;
      }
      if (clean.length == 6) {
        return Color(int.parse('FF$clean', radix: 16));
      } else if (clean.length == 8) {
        return Color(int.parse(clean, radix: 16));
      }
    } catch (_) {}
    return fallback;
  }

  Color _computeIconColor(Color bgColor, String mode) {
    if (mode == 'light') return Colors.white;
    if (mode == 'dark') return Colors.black87;
    // auto mode
    if (bgColor == Colors.transparent) return Colors.white;
    return bgColor.computeLuminance() > 0.5 ? Colors.black87 : Colors.white;
  }

  @override
  Widget build(BuildContext context) {
    final isFullscreen = displayMode == 'fullscreen';
    final isCustom = displayMode == 'custom';

    final effectiveShowStatusBar = isFullscreen ? false : (isCustom ? showStatusBar : true);
    final effectiveShowNavBar = isFullscreen ? false : (isCustom ? showNavigationBar : true);

    final statusBgColor = _parseHex(statusBarColor, const Color(0xFF212121));
    final statusIconColor = _computeIconColor(statusBgColor, statusBarIconColor);

    final navBgColor = _parseHex(navigationBarColor, const Color(0xFF212121));
    final navIconColor = _computeIconColor(navBgColor, navigationBarIconColor);

    final hasIcon = appIconPath != null && appIconPath!.isNotEmpty && File(appIconPath!).existsSync();

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.remove_red_eye_outlined, size: 14, color: AppTheme.primarySky),
              const SizedBox(width: 6),
              Text(
                'Live Device Preview (${displayMode.toUpperCase()})',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primarySky,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Smartphone Outer Body
          Container(
            width: 210,
            height: 380,
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: const Color(0xFF475569), width: 3),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black45,
                  blurRadius: 16,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(29),
              child: Stack(
                children: [
                  // Web App Screen Area
                  Column(
                    children: [
                      // Top Status Bar
                      if (effectiveShowStatusBar)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          height: 24,
                          color: statusBgColor == Colors.transparent ? Colors.black26 : statusBgColor,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '09:41',
                                style: TextStyle(
                                  color: statusIconColor,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Row(
                                children: [
                                  Icon(Icons.wifi, size: 11, color: statusIconColor),
                                  const SizedBox(width: 4),
                                  Icon(Icons.battery_full, size: 11, color: statusIconColor),
                                ],
                              ),
                            ],
                          ),
                        ),

                      // Middle Web Application Content
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          color: const Color(0xFF0F172A),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // App Mini Header
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                color: const Color(0xFF1E293B),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 20,
                                      height: 20,
                                      decoration: BoxDecoration(
                                        color: Colors.black26,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: hasIcon
                                          ? Image.file(File(appIconPath!), fit: BoxFit.cover)
                                          : const Icon(Icons.android, size: 14, color: AppTheme.primarySky),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        appName.isNotEmpty ? appName : 'Web App',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              // Web App Body Mockup
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF334155),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 18,
                                              height: 18,
                                              decoration: BoxDecoration(
                                                color: AppTheme.primarySky.withValues(alpha: 0.3),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: const Icon(Icons.web, size: 11, color: AppTheme.primarySky),
                                            ),
                                            const SizedBox(width: 6),
                                            const Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text('Local Web App', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white), overflow: TextOverflow.ellipsis),
                                                  Text('Edge-to-edge content', style: TextStyle(fontSize: 7, color: AppTheme.mutedText), overflow: TextOverflow.ellipsis),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Expanded(
                                        child: Container(
                                          width: double.infinity,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF1E293B),
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(color: const Color(0xFF334155), width: 0.5),
                                          ),
                                          padding: const EdgeInsets.all(8),
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                isFullscreen
                                                    ? Icons.fullscreen
                                                    : (effectiveShowStatusBar && effectiveShowNavBar
                                                        ? Icons.fit_screen
                                                        : Icons.splitscreen),
                                                size: 26,
                                                color: AppTheme.primarySky,
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                isFullscreen
                                                    ? 'Fullscreen Mode'
                                                    : (effectiveShowStatusBar && effectiveShowNavBar
                                                        ? 'Default Mode'
                                                        : 'Custom System Bars'),
                                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
                                                textAlign: TextAlign.center,
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                isFullscreen
                                                    ? 'Immersive sticky mode active.\nZero bezel gap.'
                                                    : 'Status: ${effectiveShowStatusBar ? "ON" : "OFF"}\nNav: ${effectiveShowNavBar ? "ON" : "OFF"}',
                                                style: const TextStyle(fontSize: 8, color: AppTheme.mutedText),
                                                textAlign: TextAlign.center,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Bottom Navigation Bar
                      if (effectiveShowNavBar)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          height: 24,
                          color: navBgColor,
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Icon(Icons.arrow_back_ios_new, size: 10, color: navIconColor),
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: navIconColor, width: 1.5),
                                ),
                              ),
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(2),
                                  border: Border.all(color: navIconColor, width: 1.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),

                  // Speaker grill / Camera punch hole at top
                  Positioned(
                    top: 4,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        width: 48,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),

                  // Transient bar indicator banner in Fullscreen Mode
                  if (isFullscreen)
                    Positioned(
                      bottom: 8,
                      left: 12,
                      right: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.primarySky.withValues(alpha: 0.5)),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.swipe_up, size: 11, color: AppTheme.primarySky),
                            SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                'Swipe edge for transient bars',
                                style: TextStyle(fontSize: 8, color: Colors.white, fontWeight: FontWeight.bold),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isFullscreen
                ? 'Immersive Sticky Fullscreen (Zero Insets)'
                : 'Top: ${effectiveShowStatusBar ? statusBarColor : "Hidden"} | Bottom: ${effectiveShowNavBar ? navigationBarColor : "Hidden"}',
            style: const TextStyle(fontSize: 9, color: AppTheme.mutedText),
          ),
        ],
      ),
    );
  }
}
