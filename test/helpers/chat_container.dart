import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/core/domain/ports/key_store.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/presentation/providers/key_store_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/notifications/data/prefs_reminder_store.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/notification_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_ai_service.dart';
import 'fake_ai_gateway.dart';

/// Fresh empty mock preferences.
Future<SharedPreferences> mockPreferences() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  return SharedPreferences.getInstance();
}

/// Standard [ProviderContainer] for chat tests.
///
/// Overrides [sharedPreferencesProvider], [keyStoreProvider] and
/// [aiServiceProvider]; pass [prefs] to share preferences with another
/// container, [keyStore] to inspect key persistence, and [extraOverrides]
/// for test-specific providers. The container is disposed automatically.
Future<ProviderContainer> buildChatContainer({
  FakeAiService? fake,
  FakeAiGateway? gateway,
  SharedPreferences? prefs,
  KeyStore? keyStore,
  List<Override> extraOverrides = const <Override>[],
}) async {
  final SharedPreferences preferences = prefs ?? await mockPreferences();
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      sharedPreferencesProvider.overrideWithValue(preferences),
      conversationStoreProvider.overrideWithValue(
        PrefsConversationStore(preferences),
      ),
      keyStoreProvider.overrideWithValue(keyStore ?? MemoryKeyStore()),
      aiServiceProvider.overrideWithValue(fake ?? FakeAiService()),
      if (gateway != null) aiGatewayProvider.overrideWithValue(gateway),
      reminderStoreProvider.overrideWith(
        (ref) => PrefsReminderStore(ref.watch(sharedPreferencesProvider)),
      ),
      ...extraOverrides,
    ],
  );
  addTearDown(container.dispose);
  return container;
}
