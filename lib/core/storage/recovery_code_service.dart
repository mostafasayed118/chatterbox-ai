import 'dart:math';
import 'dart:typed_data';

import 'package:chat_ai_app/app/di/app_providers.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Plaintext preferences keys for the recovery envelope.
///
/// Only the encrypted envelope and the user's skip decision live here; the
/// recovery code itself is never persisted.
class RecoveryCodeStore {
  const RecoveryCodeStore(this._preferences);

  static const String wrappedKey = 'chat.encryption_recovery';
  static const String skippedKey = 'chat.encryption_recovery_skipped';

  final SharedPreferences _preferences;

  String? get wrapped => _preferences.getString(wrappedKey);

  bool get isConfigured => wrapped != null;

  bool get skipped => _preferences.getBool(skippedKey) ?? false;

  /// Persists [wrapped] and read-back verifies it.
  ///
  /// A successful setup also clears an earlier "skip for now" decision.
  Future<bool> saveWrapped(String wrapped) async {
    final bool saved = await _preferences.setString(wrappedKey, wrapped);
    if (!saved || _preferences.getString(wrappedKey) != wrapped) {
      return false;
    }
    // The envelope is verified; the skip marker is housekeeping. A refused
    // removal must not report the setup as failed and make the user retry.
    try {
      await _preferences.remove(skippedKey);
    } on Object {
      // The gate prioritises isConfigured over skipped, so this is harmless.
    }
    return true;
  }

  Future<bool> markSkipped() async {
    final bool saved = await _preferences.setBool(skippedKey, true);
    return saved && _preferences.getBool(skippedKey) == true;
  }
}

/// Owns recovery-code setup without exposing key bytes to widgets.
///
/// Widgets generate and display the code, then hand it back here; only this
/// service touches [ConversationCipher.key].
class RecoveryCodeService {
  RecoveryCodeService({
    required this.cipher,
    required this.preferences,
    KeyWrap? keyWrap,
    Random? random,
  }) : keyWrap = keyWrap ?? KeyWrap(),
       _random = random;

  final ConversationCipher? cipher;
  final SharedPreferences preferences;
  final KeyWrap keyWrap;
  final Random? _random;

  RecoveryCodeStore get store => RecoveryCodeStore(preferences);

  bool get isConfigured => store.isConfigured;

  bool get isSkipped => store.skipped;

  String? get wrapped => store.wrapped;

  /// A fresh code in display form. The caller must show it exactly once.
  String generateCode() => generateRecoveryCode(random: _random);

  /// Wraps the live data key under [code] and persists the envelope.
  ///
  /// Returns false when encryption is unavailable, the code is malformed or
  /// the preference write cannot be verified. A failed attempt stores nothing.
  Future<bool> configure(String code) async {
    final ConversationCipher? active = cipher;
    if (active == null) return false;
    final String? canonical = normalizeRecoveryCode(code);
    if (canonical == null) return false;
    try {
      final String wrapped = await keyWrap.wrapAsync(active.key, canonical);
      return await store.saveWrapped(wrapped);
    } on Object {
      // Never surface key or code material; the UI only needs to retry.
      return false;
    }
  }

  /// Records that the user declined setup for now.
  Future<bool> skip() => store.markSkipped();
}

/// The app-wide recovery service, scoped to the boot cipher.
final recoveryCodeServiceProvider = Provider<RecoveryCodeService>((ref) {
  return RecoveryCodeService(
    cipher: ref.watch(conversationCipherProvider),
    preferences: ref.watch(sharedPreferencesProvider),
  );
});

/// Restores the conversation key from [code] during a failed boot.
///
/// Returns false for a missing envelope, a wrong code, a damaged envelope or a
/// secure-storage failure. Nothing is written unless the code authenticates
/// the stored envelope, so a wrong code cannot damage existing data.
Future<bool> restoreConversationKeyFromCode({
  required SharedPreferences preferences,
  required String code,
  ConversationKeyStore? conversationKeyStore,
  KeyWrap? keyWrap,
}) async {
  final String? wrapped = RecoveryCodeStore(preferences).wrapped;
  if (wrapped == null) return false;
  final Uint8List? key = await (keyWrap ?? KeyWrap()).unwrapAsync(
    wrapped,
    code,
  );
  if (key == null) return false;
  // A stale envelope can outlive a regenerated key. Prove the candidate opens
  // the saved ciphertext before overwriting the live key; otherwise a stale
  // code would permanently replace a working key with one that cannot read
  // any chat.
  if (!_candidateOpensSavedData(preferences, key)) return false;
  try {
    await (conversationKeyStore ?? const SecureConversationKeyStore())
        .restoreKey(key);
    return true;
  } on Object {
    // A platform failure is a failed attempt, not a crash on the error screen.
    return false;
  }
}

/// Whether [key] can open at least one exact saved envelope.
///
/// No exact envelopes means there is nothing to contradict the candidate
/// (fresh/empty storage), so it is accepted.
bool _candidateOpensSavedData(SharedPreferences preferences, Uint8List key) {
  final cipher = ConversationCipher(key);
  var sawExact = false;
  bool opens(String? raw) {
    if (raw == null || !cipher.isEnvelope(raw)) return false;
    sawExact = true;
    return cipher.decryptRecord(raw) != null;
  }

  for (final String name in preferences.getKeys().toList()) {
    if (!name.startsWith(ConversationStore.conversationKeyPrefix) &&
        name != ConversationStore.conversationsKey) {
      continue;
    }
    final Object? value = preferences.get(name);
    if (value is String && opens(value)) return true;
  }
  return !sawExact;
}
