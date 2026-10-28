/// Imports that already broke the layer rules when the boundary test landed.
///
/// Every row is debt: remove it as soon as the import is fixed. The test fails
/// on a new violation and on a row that no longer matches anything (`STALE`),
/// so a wave may add an exact row when clearing it would change behavior or
/// require another task's file, and the row names the task that deletes it.
/// Task 18 deletes the map.
const Map<String, Set<String>> kLegacyViolations = <String, Set<String>>{
  // Task 4 moved the crypto adapters under `core/data/`, while these consumers
  // were still layer-less. The chat files lose the rows in Task 9 (store split
  // plus the hydration move); the recovery service and the web gate in Task 13.
  'core/storage/conversation_hydration.dart': <String>{
    'core/data/crypto/conversation_cipher.dart',
    'features/chat/domain/entities/conversation.dart',
    'features/chat/domain/ports/conversation_store.dart',
  },
  'core/storage/conversation_store.dart': <String>{
    'core/data/crypto/conversation_cipher.dart',
    'features/chat/domain/entities/conversation.dart',
    'features/chat/domain/ports/conversation_store.dart',
  },
  'core/storage/memory_conversation_store.dart': <String>{
    'features/chat/domain/entities/conversation.dart',
    'features/chat/domain/ports/conversation_store.dart',
  },
  'core/storage/recovery_code_service.dart': <String>{
    'core/data/crypto/conversation_cipher.dart',
    'core/data/crypto/secret_wrap.dart',
    'features/chat/domain/ports/conversation_store.dart',
  },
  // Task 5 moved `web_key_store.dart` into `core/data/keys/`; the pre-boot gate
  // is the only consumer outside `app/` and Task 13 moves it to `app/shell/`.
  'features/recovery/web_encryption_gate.dart': <String>{
    'core/data/crypto/conversation_cipher.dart',
    'core/data/crypto/secret_wrap.dart',
    'core/data/keys/web_key_store.dart',
    'features/chat/domain/ports/conversation_store.dart',
  },
  // Task 8 moved the chat entities and the store port into
  // `features/chat/domain/`. `conversationStoreProvider` keeps this edge until
  // Task 11 moves it into chat presentation. The settings screen's "retry
  // encrypted migration" action and `web_key_store`'s pre-boot envelope scan
  // are not relocated by any earlier task, so their rows retire with the map
  // in Task 18 unless a later wave extracts a port.
  'core/presentation/providers/storage_providers.dart': <String>{
    'features/chat/domain/ports/conversation_store.dart',
  },
  'core/data/keys/web_key_store.dart': <String>{
    'features/chat/domain/ports/conversation_store.dart',
  },
  'features/settings/screens/settings_screen.dart': <String>{
    'features/chat/domain/ports/conversation_store.dart',
  },
};
