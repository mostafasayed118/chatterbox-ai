/// Imports that already broke the layer rules when the boundary test landed.
///
/// Every row is debt: remove it as soon as the import is fixed. The test fails
/// on a new violation and on a row that no longer matches anything (`STALE`),
/// so a wave may add an exact row when clearing it would change behavior or
/// require another task's file, and the row names the task that deletes it.
/// Task 18 deletes the map.
const Map<String, Set<String>> kLegacyViolations = <String, Set<String>>{
  // Task 4 moved the crypto adapters under `core/data/`, but their consumers
  // are still layer-less. Each row clears when its consumer is placed:
  // `conversation_store` and `conversation_hydration` in Task 11,
  // `recovery_code_service` and the web gate in Task 13.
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
  // Task 5 moved `web_key_store.dart` into `core/data/keys/`; the pre-boot gate
  // is the only consumer outside `app/` and Task 13 moves it to `app/shell/`.
  'features/recovery/web_encryption_gate.dart': <String>{
    'core/data/crypto/conversation_cipher.dart',
    'core/data/crypto/secret_wrap.dart',
    'core/data/keys/web_key_store.dart',
  },
};
