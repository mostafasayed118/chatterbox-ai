import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/storage/key_store.dart';
import 'package:chat_ai_app/features/notifications/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  const keyStore = SecureKeyStore();

  // One-way migration: earlier builds kept the key in plaintext preferences.
  // Move it into the platform keychain and only delete the plaintext copy once
  // the keychain read returns that exact key, so a host without a working
  // keychain cannot lose it.
  final legacyKey = preferences.getString(SecureKeyStore.legacyPreferencesKey);
  if (legacyKey != null && legacyKey.trim().isNotEmpty) {
    final trimmed = legacyKey.trim();
    await keyStore.write(trimmed);
    final stored = await keyStore.read();
    if (stored == trimmed) {
      await preferences.remove(SecureKeyStore.legacyPreferencesKey);
    }
  }

  final initialApiKey = (await keyStore.read()) ?? '';

  // Installs the notification channel and, on iOS, the notification-centre
  // delegate. Safe on web/desktop: every call degrades to a no-op.
  final notifications = NotificationService();
  await notifications.init();

  runApp(
    ProviderScope(
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(preferences),
        keyStoreProvider.overrideWithValue(keyStore),
        initialApiKeyProvider.overrideWithValue(initialApiKey),
        notificationServiceProvider.overrideWithValue(notifications),
      ],
      child: const MyApp(),
    ),
  );
}
