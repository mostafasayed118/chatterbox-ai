import 'package:chat_ai_app/app/di/app_overrides.dart';
import 'package:chat_ai_app/app/shell/boot_loader.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/notification_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the split shell exposes BootLoader and every port resolves', () async {
    // compile-time pin: the shell path must exist
    expect(BootLoader, isNotNull);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(prefs),
        ...appOverrides(),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(aiServiceFactoryProvider), isNotNull);
    expect(container.read(notificationPlatformProvider), isNotNull);
    expect(container.read(reminderStoreProvider), isNotNull);
  });
}
