import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the default conversation store is unavailable', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: <Override>[sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    expect(
      () => container.read(conversationStoreProvider),
      throwsA(isA<UnimplementedError>()),
      reason:
          'a plaintext fallback must not hide a missing encryption boot on '
          'any platform, web included',
    );
  });

  test('an injected store is used unchanged', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final store = PrefsConversationStore(prefs);
    final container = ProviderContainer(
      overrides: <Override>[conversationStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);

    expect(container.read(conversationStoreProvider), same(store));
  });
}
