import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/database/app_database.dart';
import '../core/filesystem/file_storage_service.dart';
import '../core/security/secure_credentials_storage.dart';
import '../models/build_record.dart';
import '../models/project.dart';
import '../repositories/build_history_repository.dart';
import '../repositories/project_repository.dart';

// Core Service Providers
final appDatabaseProvider = Provider<AppDatabase>((ref) => AppDatabase());
final fileStorageServiceProvider = Provider<FileStorageService>((ref) => FileStorageService());
final secureCredentialsStorageProvider = Provider<SecureCredentialsStorage>((ref) => SecureCredentialsStorage());

final projectRepositoryProvider = Provider<ProjectRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final storage = ref.watch(fileStorageServiceProvider);
  return ProjectRepository(appDatabase: db, fileStorageService: storage);
});

final buildHistoryRepositoryProvider = Provider<BuildHistoryRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return BuildHistoryRepository(appDatabase: db);
});

// Projects State Notifier
class ProjectsNotifier extends AsyncNotifier<List<Project>> {
  @override
  Future<List<Project>> build() async {
    final repo = ref.read(projectRepositoryProvider);
    return await repo.getAllProjects();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(projectRepositoryProvider);
      return await repo.getAllProjects();
    });
  }

  Future<void> deleteProject(String id) async {
    final repo = ref.read(projectRepositoryProvider);
    await repo.deleteProject(id);
    await refresh();
  }
}

final projectsProvider = AsyncNotifierProvider<ProjectsNotifier, List<Project>>(
  ProjectsNotifier.new,
);

final recentProjectsProvider = FutureProvider<List<Project>>((ref) async {
  // Watch projectsProvider so this updates whenever projects change
  ref.watch(projectsProvider);
  final repo = ref.read(projectRepositoryProvider);
  return await repo.getRecentProjects(limit: 5);
});

final totalProjectCountProvider = FutureProvider<int>((ref) async {
  ref.watch(projectsProvider);
  final repo = ref.read(projectRepositoryProvider);
  return await repo.getTotalProjectCount();
});

final lastBuildRecordProvider = FutureProvider<BuildRecord?>((ref) async {
  final repo = ref.read(buildHistoryRepositoryProvider);
  return await repo.getLastBuild();
});

final allBuildsProvider = FutureProvider<List<BuildRecord>>((ref) async {
  final repo = ref.read(buildHistoryRepositoryProvider);
  return await repo.getAllBuilds();
});

// Settings & Preferences State
final aiTokenProvider = FutureProvider<String?>((ref) async {
  final secureStorage = ref.read(secureCredentialsStorageProvider);
  return await secureStorage.getAiToken();
});

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.dark);

  void setThemeMode(ThemeMode mode) => state = mode;
  void toggle() => state = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
}

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier();
});

