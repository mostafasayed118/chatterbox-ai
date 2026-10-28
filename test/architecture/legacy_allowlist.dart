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
  // Task 7 layered `core/ai`, so `api_config.dart` now sits in `data/` while
  // both presentation and still-layer-less settings code read `ApiConfig`.
  // The value object is read by a provider declaration (R7 keeps providers in
  // presentation) and by two settings widgets that only need its constants,
  // so each row clears when its consumer stops naming the class:
  //   - `ai_providers` clears in Task 15, which centralizes `app/di/` (or when
  //     the PM rules `ApiConfig` into `domain/`; see the Task 7 report).
  //   - the two settings rows clear in Task 14, which owns both files and must
  //     replace the `ApiConfig` static reads — its import-prefix rewrite alone
  //     would only re-key them to `presentation/`.
  'core/ai/presentation/providers/ai_providers.dart': <String>{
    'core/ai/data/api_config.dart',
  },
  'features/settings/screens/settings_screen.dart': <String>{
    'core/ai/data/api_config.dart',
  },
  'features/settings/widgets/settings_sections.dart': <String>{
    'core/ai/data/api_config.dart',
  },
};
