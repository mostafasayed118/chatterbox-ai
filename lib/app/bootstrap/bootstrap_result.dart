import 'package:chat_ai_app/app/di/app_providers.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/core/data/keys/secure_key_store.dart';
import 'package:chat_ai_app/core/data/keys/key_preferences.dart';
import 'package:chat_ai_app/core/domain/ports/key_store.dart';
import 'package:chat_ai_app/core/presentation/providers/key_store_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/core/storage/data/repositories/prefs_settings_repository.dart';
import 'package:chat_ai_app/core/storage/domain/settings_repository.dart';
import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_repository.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_repository_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/web_search_provider.dart';
import 'package:chat_ai_app/features/recovery/data/recovery_code_service.dart';
import 'package:chat_ai_app/features/recovery/presentation/providers/recovery_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Values computed from disk that must exist before `MyApp` is built.
class BootstrapResult {
  const BootstrapResult({
    required this.preferences,
    required this.conversationStore,
    required this.initialChatSnapshot,
    this.initialMessageWindows = const <String, MessageWindow>{},
    required this.keyStore,
    required this.initialApiKey,
    required this.keyStorageFailed,
    this.conversationCipher,
    this.conversationMigrationFailed = false,
    this.conversationRepository,
    this.settingsRepository,
  });

  final SharedPreferences preferences;
  final ConversationStore conversationStore;

  /// The rewritten storage adapter, or null when `useNewStorage` is off or
  /// the legacy migration failed.
  final ConversationRepository? conversationRepository;

  /// The typed settings adapter; when null, boot installs the prefs fallback.
  final SettingsRepository? settingsRepository;
  final InitialChatSnapshot initialChatSnapshot;
  final Map<String, MessageWindow> initialMessageWindows;
  final KeyStore keyStore;

  /// The cipher that encrypted this launch's store, or null when plaintext.
  final ConversationCipher? conversationCipher;

  /// The saved (or successfully migrated) key, never a whitespace-only value.
  final String initialApiKey;

  /// True when any key-storage step could not be confirmed.
  final bool keyStorageFailed;

  /// True when encrypting the legacy history could not be completed.
  ///
  /// Startup still succeeds with the plaintext records intact; the migration
  /// retries on the next launch.
  final bool conversationMigrationFailed;

  /// Provider overrides that hand the boot values to the app.
  List<Override> get overrides => <Override>[
    sharedPreferencesProvider.overrideWithValue(preferences),
    conversationsEncryptedProvider.overrideWithValue(
      conversationCipher != null,
    ),
    conversationStoreProvider.overrideWithValue(conversationStore),
    if (conversationRepository != null)
      conversationRepositoryProvider.overrideWithValue(conversationRepository!),
    settingsRepositoryProvider.overrideWithValue(
      settingsRepository ?? PrefsSettingsRepository(preferences),
    ),
    conversationCipherProvider.overrideWithValue(conversationCipher),
    initialChatSnapshotProvider.overrideWithValue(initialChatSnapshot),
    initialMessageWindowsProvider.overrideWithValue(initialMessageWindows),
    if (conversationRepository != null)
      initialHydratedConversationIdsProvider.overrideWithValue(<String>{
        if (initialChatSnapshot.activeId != null) initialChatSnapshot.activeId!,
      }),
    keyStoreProvider.overrideWithValue(keyStore),
    webSearchKeyStoreProvider.overrideWithValue(
      const SecureKeyStore(storageKey: 'search.brave_key'),
    ),
    keyPreferencesProvider.overrideWithValue(KeyPreferences(preferences)),
    initialApiKeyProvider.overrideWithValue(initialApiKey),
    initialKeyStorageFailedProvider.overrideWithValue(keyStorageFailed),
    initialConversationMigrationFailedProvider.overrideWithValue(
      conversationMigrationFailed,
    ),
    recoveryCodeServiceProvider.overrideWithValue(
      RecoveryCodeService(cipher: conversationCipher, preferences: preferences),
    ),
  ];
}
