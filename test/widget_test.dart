import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_web_apkbuilder/core/database/app_database.dart';
import 'package:local_web_apkbuilder/core/filesystem/file_storage_service.dart';
import 'package:local_web_apkbuilder/main.dart';
import 'package:local_web_apkbuilder/shared/providers.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory tempDir;
  late FileStorageService storageService;
  late AppDatabase appDb;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ui_test_');
    storageService = FileStorageService(baseDir: tempDir);
    appDb = AppDatabase(fileStorageService: storageService);
  });

  tearDown(() async {
    await appDb.close();
    try {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    } catch (_) {}
  });

  testWidgets('App renders Dashboard, navigation destinations, and metrics', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          fileStorageServiceProvider.overrideWithValue(storageService),
          appDatabaseProvider.overrideWithValue(appDb),
        ],
        child: const LocalAppBuilderRoot(),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // Verify Dashboard title and hero cards
    expect(find.text('HTML App Builder'), findsWidgets);
    expect(find.text('Turn Web Code into Native APK/AAB'), findsOneWidget);
    expect(find.text('Total Projects'), findsOneWidget);
    expect(find.text('Capacitor Plugins'), findsOneWidget);
    expect(find.text('Build Engine'), findsOneWidget);

    // Verify navigation destinations
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Projects'), findsWidgets);
    expect(find.text('Plugins'), findsWidgets);
    expect(find.text('Builds'), findsWidgets);
    expect(find.text('Settings'), findsWidgets);

    // Tap on Plugins in navigation bar
    await tester.tap(find.text('Plugins').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Capacitor Plugins & APIs'), findsOneWidget);
    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('Geolocation'), findsOneWidget);

    // Tap on Settings in navigation bar
    await tester.tap(find.text('Settings').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Settings & Preferences'), findsOneWidget);
    expect(find.text('Interface Appearance'), findsOneWidget);
    expect(find.text('APK & AAB Signing Keystores'), findsOneWidget);
    expect(find.text('Storage & Cache Sandboxing'), findsOneWidget);
    expect(find.text('Engine Architecture & Diagnostics'), findsOneWidget);
  });
}
