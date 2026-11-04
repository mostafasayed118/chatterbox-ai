import 'package:drift/drift.dart' show driftRuntimeOptions;

/// Test bootstrap for the SQLite backend.
///
/// `sqlite3` 3.8 resolves its native library through Dart native assets, so the
/// host tests need no manual `DynamicLibrary.open`. The function is kept as the
/// single place a future host quirk would be handled.
void configureSqliteForTests() {
  // Reopening the same file in migration/key-loss tests is intentional.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
}
