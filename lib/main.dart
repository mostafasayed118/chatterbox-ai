import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/storage/key_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  const keyStore = SecureKeyStore();

  // One-way migration: earlier builds kept the key in plaintext preferences.
  // Move it into the platform keychain and only then delete the plaintext
  // copy, so a host without a working keychain cannot lose the key.
  final legacyKey = preferences.getString(SecureKeyStore.legacyPreferencesKey);
  if (legacyKey != null && legacyKey.trim().isNotEmpty) {
    await keyStore.write(legacyKey.trim());
    final stored = await keyStore.read();
    if (stored != null && stored.isNotEmpty) {
      await preferences.remove(SecureKeyStore.legacyPreferencesKey);
    }
  }

  final initialApiKey = (await keyStore.read()) ?? '';

  runApp(
    ProviderScope(
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(preferences),
        keyStoreProvider.overrideWithValue(keyStore),
        initialApiKeyProvider.overrideWithValue(initialApiKey),
      ],
      child: const MyApp(),
    ),
  );
}
