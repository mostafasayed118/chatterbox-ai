/// Imports that already broke the layer rules when the boundary test landed.
///
/// Every row is debt: remove it as soon as the import is fixed. The test fails
/// on a new violation and on a row that no longer matches anything (`STALE`),
/// so a migration wave may add an exact row only for a file it does not own,
/// and that row names the task that deletes it. Task 18 deletes the map.
const Map<String, Set<String>> kLegacyViolations = <String, Set<String>>{
  // Task 4 moved the crypto adapters under `core/data/`, but their consumers
  // are still layer-less. Each row clears when its consumer is placed:
  // `storage_providers` in Task 6, `conversation_store` and
  // `conversation_hydration` in Task 11, `recovery_code_service` and the web
  // gate in Task 13.
  'core/storage/conversation_hydration.dart': <String>{
    'core/data/crypto/conversation_cipher.dart',
  },
  'core/storage/conversation_store.dart': <String>{
    'core/data/crypto/conversation_cipher.dart',
  },
  'core/storage/recovery_code_service.dart': <String>{
    'core/data/crypto/conversation_cipher.dart',
    'core/data/crypto/secret_wrap.dart',
  },
  'core/storage/storage_providers.dart': <String>{
    'core/data/crypto/conversation_cipher.dart',
  },
  // Task 5 moved `web_key_store.dart` into `core/data/keys/`; the pre-boot gate
  // is the only consumer outside `app/` and Task 13 moves it to `app/shell/`.
  'features/recovery/web_encryption_gate.dart': <String>{
    'core/data/crypto/conversation_cipher.dart',
    'core/data/crypto/secret_wrap.dart',
    'core/data/keys/web_key_store.dart',
  },
  // Task 5's provider declares the port but still constructs the preference
  // adapter; Task 6 must leave `core/presentation/**` free of `core/data/`
  // imports, so it moves the construction to the composition root.
  'core/presentation/providers/key_store_providers.dart': <String>{
    'core/data/keys/key_preferences.dart',
  },
};
