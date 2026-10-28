import 'package:chat_ai_app/core/data/keys/key_preferences.dart';
import 'package:chat_ai_app/core/data/keys/secure_key_store.dart';
import 'package:chat_ai_app/core/domain/ports/key_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Outcome of [migrateLegacyKey].
class LegacyKeyMigration {
  const LegacyKeyMigration({this.sessionKey, this.storageFailed = false});

  /// The trimmed legacy key to use for the current session, when one existed.
  final String? sessionKey;

  /// True when a storage step could not be confirmed, so the plaintext
  /// preference was kept (or a cleanup failed) and the next launch must retry.
  final bool storageFailed;
}

/// Moves the plaintext legacy key into [store].
///
/// A removed key leaves a tombstone ([SecureKeyStore.clearedPreferencesKey]);
/// when it is set the plaintext copy is deleted and never re-imported. A key
/// that is already in secure storage always wins over the old plaintext value,
/// so a migration can never resurrect or overwrite a newer key.
///
/// Otherwise the plaintext copy is removed only after [store] confirms the
/// write and reads the exact value back. On failure it is kept so a later
/// launch can retry; the caller keeps using [LegacyKeyMigration.sessionKey] for
/// the current session instead of dropping the credential.
Future<LegacyKeyMigration> migrateLegacyKey(
  SharedPreferences preferences,
  KeyStore store,
) async {
  final KeyPreferences keyPreferences = KeyPreferences(preferences);
  final String? legacyKey = keyPreferences.legacyKey;
  if (keyPreferences.removalTombstone) {
    final bool removed =
        legacyKey == null || await keyPreferences.removeLegacyKey();
    return LegacyKeyMigration(storageFailed: !removed);
  }
  if (legacyKey == null || legacyKey.trim().isEmpty) {
    return const LegacyKeyMigration();
  }
  final String trimmed = legacyKey.trim();

  // Secure storage is authoritative. An existing key was saved later than the
  // plaintext copy (or the copy would already be gone); overwriting it would
  // silently roll the credential back. A failed read is NOT an empty store:
  // the newer key must stay untouched until the keychain can be read again.
  final KeyReadResult existing = await store.readWithStatus();
  if (existing.failed) {
    return LegacyKeyMigration(sessionKey: trimmed, storageFailed: true);
  }
  if (existing.value != null && existing.value!.trim().isNotEmpty) {
    final bool cleaned = await keyPreferences.removeLegacyKey();
    return LegacyKeyMigration(
      sessionKey: existing.value!.trim(),
      storageFailed: !cleaned,
    );
  }

  final bool written = await store.write(trimmed);
  final KeyReadResult stored =
      written ? await store.readWithStatus() : const KeyReadResult.missing();
  if (!written || stored.failed || stored.value != trimmed) {
    return LegacyKeyMigration(sessionKey: trimmed, storageFailed: true);
  }
  final bool cleaned = await keyPreferences.removeLegacyKey();
  return LegacyKeyMigration(sessionKey: trimmed, storageFailed: !cleaned);
}
