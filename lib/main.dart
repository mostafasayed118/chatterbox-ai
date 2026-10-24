import 'package:chat_ai_app/app/app.dart';
import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/storage/conversation_store.dart';
import 'package:chat_ai_app/core/storage/key_store.dart';
import 'package:chat_ai_app/core/storage/storage_providers.dart';
import 'package:chat_ai_app/features/chat/providers/initial_chat_snapshot.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();

  // One store instance for the whole launch. It decodes the snapshot and also
  // performs every later write, so the fingerprint caches seeded below stay
  // warm; a second instance would rewrite every thread on the first save.
  final chatStore = PrefsConversationStore(preferences);
  final ConversationHydrationPayload payload = chatStore.readHydrationPayload();
  final InitialChatSnapshot initialChatSnapshot = await compute(
    decodeHydrationPayload,
    payload,
  );
  chatStore.seedFromHydration(payload, initialChatSnapshot);

  const keyStore = SecureKeyStore();

  // One-way migration: earlier builds kept the key in plaintext preferences.
  // A removed key leaves a tombstone, so the old plaintext copy is never
  // re-imported. The plaintext copy is removed only after the keychain
  // confirms the write, so a host without a working keychain cannot lose the
  // key; the failure is surfaced through [keyStorageFailedProvider].
  final LegacyKeyMigration migration = await migrateLegacyKey(
    preferences,
    keyStore,
  );

  // A failed delete can leave the credential in the OS store; the tombstone is
  // the user's decision and must win for this launch.
  final bool keyCleared =
      preferences.getBool(SecureKeyStore.clearedPreferencesKey) ?? false;
  final String? secureKey = keyCleared ? null : await keyStore.read();
  final String initialApiKey =
      (secureKey != null && secureKey.trim().isNotEmpty)
          ? secureKey
          : (migration.sessionKey ?? '');

  runApp(
    ProviderScope(
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(preferences),
        conversationStoreProvider.overrideWithValue(chatStore),
        initialChatSnapshotProvider.overrideWithValue(initialChatSnapshot),
        keyStoreProvider.overrideWithValue(keyStore),
        initialApiKeyProvider.overrideWithValue(initialApiKey),
        initialKeyStorageFailedProvider.overrideWithValue(
          migration.storageFailed,
        ),
      ],
      child: const MyApp(),
    ),
  );
}
