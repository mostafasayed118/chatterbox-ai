/// Imports that already broke the layer rules when the boundary test landed.
///
/// Every row is debt: remove it as soon as the import is fixed. The test fails
/// on a new violation and on a row that no longer matches anything (`STALE`),
/// so a wave may add an exact row when clearing it would change behavior or
/// require another task's file, and the row names the task that deletes it.
/// Task 18 deletes the map.
const Map<String, Set<String>> kLegacyViolations = <String, Set<String>>{
  // Task 4 moved the crypto adapters under `core/data/`, and Task 9 moved the
  // chat store implementations and the hydration mapper under
  // `features/chat/data/`, so the chat files no longer reach a feature from
  // `core/`. The recovery service's row clears in Task 13.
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
  // encrypted migration" action clears its row in Task 11 as well (the banner
  // becomes a chat-owned tile), and `web_key_store`'s pre-boot envelope scan
  // clears its row in Task 13 (the scan becomes `ConversationEnvelopeReader`).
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
