import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_web_apkbuilder/core/config/app_theme.dart';
import 'package:local_web_apkbuilder/features/app_branding/domain/app_branding_service.dart';
import 'package:local_web_apkbuilder/features/app_branding/presentation/app_icon_preview_dialog.dart';

void main() {
  testWidgets('AppIconPreviewDialog renders all 3 options and details', (WidgetTester tester) async {
    // Set a realistic studio screen width
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final brandingService = AppBrandingService();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: AppIconPreviewDialog(
            brandingService: brandingService,
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Verify Title
    expect(find.text('HTML App Builder — App Icons'), findsOneWidget);

    // Verify all 3 options are listed
    expect(find.textContaining('Electric Fusion'), findsWidgets);
    expect(find.textContaining('Cyber Shield'), findsWidgets);
    expect(find.textContaining('Prism Studio'), findsWidgets);

    // Verify badges and labels
    expect(find.text('Squircle'), findsWidgets);
    expect(find.text('Circle'), findsWidgets);
    expect(find.text('Adaptive 108dp'), findsWidgets);
    expect(find.text('Zero White Borders'), findsWidgets);
  });
}
