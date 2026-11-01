/// SQL DDL definitions for Local App Builder database.
class DatabaseTables {
  static const String tableProjects = 'projects';
  static const String tableProjectFiles = 'project_files';
  static const String tablePermissions = 'permissions';
  static const String tablePlugins = 'plugins';
  static const String tableConfigurations = 'configurations';
  static const String tableBuildHistory = 'build_history';
  static const String tableAnalysisCache = 'analysis_cache';
  static const String tableSigningProfiles = 'signing_profiles';

  static const String createProjectsTable = '''
    CREATE TABLE IF NOT EXISTS $tableProjects (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      description TEXT,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      source_path TEXT NOT NULL,
      web_root_path TEXT NOT NULL,
      content_hash TEXT,
      package_id TEXT NOT NULL,
      version_name TEXT NOT NULL,
      version_code INTEGER NOT NULL
    );
  ''';

  static const String createProjectFilesTable = '''
    CREATE TABLE IF NOT EXISTS $tableProjectFiles (
      id TEXT PRIMARY KEY,
      project_id TEXT NOT NULL,
      relative_path TEXT NOT NULL,
      file_type TEXT NOT NULL,
      size_bytes INTEGER NOT NULL,
      last_modified INTEGER NOT NULL,
      FOREIGN KEY(project_id) REFERENCES $tableProjects(id) ON DELETE CASCADE
    );
  ''';

  static const String createPermissionsTable = '''
    CREATE TABLE IF NOT EXISTS $tablePermissions (
      id TEXT PRIMARY KEY,
      project_id TEXT NOT NULL,
      permission_name TEXT NOT NULL,
      status TEXT NOT NULL,
      source_file TEXT,
      line_number INTEGER,
      api_evidence TEXT,
      explanation TEXT,
      confidence REAL NOT NULL DEFAULT 1.0,
      is_approved INTEGER NOT NULL DEFAULT 0,
      FOREIGN KEY(project_id) REFERENCES $tableProjects(id) ON DELETE CASCADE
    );
  ''';

  static const String createPluginsTable = '''
    CREATE TABLE IF NOT EXISTS $tablePlugins (
      id TEXT PRIMARY KEY,
      project_id TEXT NOT NULL,
      plugin_id TEXT NOT NULL,
      package_name TEXT NOT NULL,
      version TEXT NOT NULL,
      is_builtin INTEGER NOT NULL DEFAULT 1,
      is_enabled INTEGER NOT NULL DEFAULT 1,
      manifest_tags_json TEXT,
      permissions_json TEXT,
      FOREIGN KEY(project_id) REFERENCES $tableProjects(id) ON DELETE CASCADE
    );
  ''';

  static const String createConfigurationsTable = '''
    CREATE TABLE IF NOT EXISTS $tableConfigurations (
      id TEXT PRIMARY KEY,
      project_id TEXT NOT NULL UNIQUE,
      app_name TEXT NOT NULL,
      package_id TEXT NOT NULL,
      version_name TEXT NOT NULL,
      version_code INTEGER NOT NULL,
      orientation TEXT NOT NULL DEFAULT 'unspecified',
      theme_mode TEXT NOT NULL DEFAULT 'system',
      app_icon_path TEXT,
      webview_settings_json TEXT,
      FOREIGN KEY(project_id) REFERENCES $tableProjects(id) ON DELETE CASCADE
    );
  ''';

  static const String createBuildHistoryTable = '''
    CREATE TABLE IF NOT EXISTS $tableBuildHistory (
      id TEXT PRIMARY KEY,
      project_id TEXT NOT NULL,
      build_type TEXT NOT NULL,
      output_path TEXT NOT NULL,
      file_size_bytes INTEGER NOT NULL,
      duration_ms INTEGER NOT NULL,
      status TEXT NOT NULL,
      logs TEXT,
      created_at INTEGER NOT NULL,
      FOREIGN KEY(project_id) REFERENCES $tableProjects(id) ON DELETE CASCADE
    );
  ''';

  static const String createAnalysisCacheTable = '''
    CREATE TABLE IF NOT EXISTS $tableAnalysisCache (
      id TEXT PRIMARY KEY,
      project_hash TEXT NOT NULL UNIQUE,
      analyzer_version TEXT NOT NULL,
      analysis_json TEXT NOT NULL,
      created_at INTEGER NOT NULL
    );
  ''';

  static const String createSigningProfilesTable = '''
    CREATE TABLE IF NOT EXISTS $tableSigningProfiles (
      id TEXT PRIMARY KEY,
      profile_name TEXT NOT NULL,
      keystore_path TEXT NOT NULL,
      key_alias TEXT NOT NULL,
      is_default INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL
    );
  ''';
}

