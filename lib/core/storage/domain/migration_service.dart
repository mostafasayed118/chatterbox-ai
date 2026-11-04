/// Result of migrating the legacy SharedPreferences history.
enum MigrationStatus { notNeeded, success, failed }

final class MigrationResult {
  const MigrationResult({
    required this.status,
    this.migrated = 0,
    this.skipped = 0,
    this.error,
  });

  final MigrationStatus status;
  final int migrated;
  final int skipped;
  final String? error;

  @override
  String toString() =>
      'MigrationResult(${status.name}, migrated: $migrated, skipped: $skipped'
      '${error == null ? '' : ', error: $error'})';
}

/// One-shot import of the pre-rewrite history.
abstract interface class MigrationService {
  Future<MigrationResult> run();
}
