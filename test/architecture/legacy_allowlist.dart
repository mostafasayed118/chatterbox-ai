/// Imports that already broke the layer rules when the boundary test landed.
///
/// Every row is debt: remove it as soon as the import is fixed. The test fails
/// on a new violation and on a row that no longer matches anything (`STALE`),
/// so this map can only shrink. Task 18 deletes it.
const Map<String, Set<String>> kLegacyViolations = <String, Set<String>>{
  // Task 4 moved the crypto adapters under `core/data/`, but their consumers
  // are still layer-less. Each row clears when its consumer is placed:
  // `web_key_store` in Task 5, `storage_providers` in Task 6,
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
  'core/storage/storage_providers.dart': <String>{
    'core/data/crypto/conversation_cipher.dart',
  },
  'core/storage/web_key_store.dart': <String>{
    'core/data/crypto/conversation_cipher.dart',
    'core/data/crypto/secret_wrap.dart',
  },
  'features/recovery/web_encryption_gate.dart': <String>{
    'core/data/crypto/conversation_cipher.dart',
    'core/data/crypto/secret_wrap.dart',
  },
};
