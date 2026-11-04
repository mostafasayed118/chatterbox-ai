import 'package:chat_ai_app/app/bootstrap/bootstrap_result.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/storage/data/repositories/prefs_settings_repository.dart';
import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:chat_ai_app/features/chat/data/datasources/memory_conversation_store.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the prefs settings repository round-trips JSON values', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final repo = PrefsSettingsRepository(prefs);

    await repo.put('advanced_settings', <String, Object?>{'maxTokens': 8192});
    await repo.put('count', 3);

    final values = await repo.loadAll();
    expect(values['advanced_settings'], <String, Object?>{'maxTokens': 8192});
    expect(values['count'], 3);

    await repo.remove('count');
    expect((await repo.loadAll()).containsKey('count'), isFalse);
    await repo.clear();
    expect(await repo.loadAll(), isEmpty);
  });

  test(
    'a boot without an explicit repository installs the prefs fallback',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();

      final result = BootstrapResult(
        preferences: prefs,
        conversationStore: MemoryConversationStore(),
        initialChatSnapshot: const (
          conversations: <Conversation>[],
          activeId: null,
        ),
        keyStore: MemoryKeyStore(),
        initialApiKey: '',
        keyStorageFailed: false,
      );

      final container = ProviderContainer(overrides: result.overrides);
      addTearDown(container.dispose);

      expect(
        container.read(settingsRepositoryProvider),
        isA<PrefsSettingsRepository>(),
      );
    },
  );

  test('an explicit settings repository wins', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final explicit = PrefsSettingsRepository(prefs);

    final result = BootstrapResult(
      preferences: prefs,
      conversationStore: MemoryConversationStore(),
      settingsRepository: explicit,
      initialChatSnapshot: const (
        conversations: <Conversation>[],
        activeId: null,
      ),
      keyStore: MemoryKeyStore(),
      initialApiKey: '',
      keyStorageFailed: false,
    );

    final container = ProviderContainer(overrides: result.overrides);
    addTearDown(container.dispose);

    expect(container.read(settingsRepositoryProvider), same(explicit));
  });
}
