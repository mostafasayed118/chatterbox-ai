/// Checked preference operations the API-key lifecycle needs from storage.
///
/// Declared here so presentation decides *when* the legacy plaintext copy and
/// the removal tombstone change without depending on the preferences adapter.
abstract interface class ApiKeyPreferences {
  /// Clears the removal tombstone after a verified secure save.
  Future<bool> clearRemovalTombstone();

  /// Records that the user removed the key.
  Future<bool> writeRemovalTombstone();

  /// Removes the plaintext legacy copy.
  Future<bool> removeLegacyKey();
}
