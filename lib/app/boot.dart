import 'dart:async';

import 'package:chat_ai_app/app/app.dart';
import 'package:chat_ai_app/app/di/app_overrides.dart';
import 'package:chat_ai_app/app/di/app_providers.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/mappers/conversation_hydration.dart';
import 'package:chat_ai_app/core/data/keys/legacy_key_migration.dart';
import 'package:chat_ai_app/core/data/keys/secure_key_store.dart';
import 'package:chat_ai_app/core/data/keys/key_preferences.dart';
import 'package:chat_ai_app/core/domain/ports/key_store.dart';
import 'package:chat_ai_app/core/presentation/providers/key_store_providers.dart';
import 'package:chat_ai_app/features/chat/data/datasources/memory_conversation_store.dart';
import 'package:chat_ai_app/core/storage/recovery_code_service.dart';
import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/core/data/keys/web_key_store.dart';
import 'package:chat_ai_app/core/presentation/theme/theme_notifier.dart';
import 'package:chat_ai_app/features/auth/onboarding_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:chat_ai_app/features/notifications/domain/ports/reminder_store.dart';
import 'package:chat_ai_app/features/recovery/web_encryption_gate.dart';
import 'package:chat_ai_app/features/settings/locale_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Builds everything the widget tree needs before the first app frame.
typedef Bootstrap = Future<BootstrapResult> Function();

/// Builds the bootstrap result for a web launch after the gate resolves it.
///
/// Injectable for tests; the default forwards the choice to [bootstrapApp].
typedef WebBootstrap =
    Future<BootstrapResult> Function({
      required Uint8List? webKey,
      required bool sessionOnly,
    });

/// Values computed from disk that must exist before [MyApp] is built.
class BootstrapResult {
  const BootstrapResult({
    required this.preferences,
    required this.conversationStore,
    required this.initialChatSnapshot,
    required this.keyStore,
    required this.initialApiKey,
    required this.keyStorageFailed,
    this.conversationCipher,
    this.conversationMigrationFailed = false,
  });

  final SharedPreferences preferences;
  final ConversationStore conversationStore;
  final InitialChatSnapshot initialChatSnapshot;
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
    conversationStoreProvider.overrideWithValue(conversationStore),
    conversationCipherProvider.overrideWithValue(conversationCipher),
    initialChatSnapshotProvider.overrideWithValue(initialChatSnapshot),
    keyStoreProvider.overrideWithValue(keyStore),
    keyPreferencesProvider.overrideWithValue(KeyPreferences(preferences)),
    initialApiKeyProvider.overrideWithValue(initialApiKey),
    initialKeyStorageFailedProvider.overrideWithValue(keyStorageFailed),
    initialConversationMigrationFailedProvider.overrideWithValue(
      conversationMigrationFailed,
    ),
  ];
}

/// Reads preferences, decodes the chat history and migrates the API key.
///
/// Every step may throw it is not safe here to let any failure reach the
/// caller: [BootLoader] turns it into a retryable error screen instead of
/// leaving the native splash on screen forever.
Future<BootstrapResult> bootstrapApp({
  Future<SharedPreferences> Function()? loadPreferences,
  KeyStore keyStore = const SecureKeyStore(),
  ConversationKeyStore? conversationKeyStore,
  bool? encryptConversations,
  bool? webMode,
  Uint8List? webKey,
  bool webSessionOnly = false,
  Future<InitialChatSnapshot> Function(ConversationHydrationPayload payload)?
  decode,
}) async {
  final SharedPreferences preferences =
      await (loadPreferences ?? SharedPreferences.getInstance)();
  await _repairPreferences(preferences);

  // Web has no OS keychain. The caller either supplies the data key it
  // unlocked from the passphrase-wrapped envelope, or explicitly starts a
  // session-only launch that never touches chat storage. Native behavior is
  // unchanged below.
  final bool isWeb = webMode ?? kIsWeb;
  final ConversationStore chatStore;
  ConversationCipher? conversationCipher;
  final InitialChatSnapshot snapshot;
  var conversationMigrationFailed = false;

  if (isWeb) {
    if (webSessionOnly) {
      // Nothing is read and nothing is written: the history is forgotten when
      // the app closes and disk data is left exactly as it was.
      chatStore = MemoryConversationStore();
      snapshot = const (conversations: <Conversation>[], activeId: null);
    } else {
      final Uint8List? key = webKey;
      if (key == null) {
        throw const WebKeyRequiredException(
          'A web conversation key is required unless storage is session-only.',
        );
      }
      conversationCipher = ConversationCipher(key);
      try {
        _validateConversationKey(preferences, conversationCipher);
      } on ConversationKeyException {
        // A key that opens the wrapped envelope but no saved chat is stale or
        // corrupt. Return to the web gate instead of booting an empty history.
        throw const WebKeyRequiredException(
          'The saved chats are encrypted with a different key.',
        );
      }
      final hydrated = await _hydrateEncryptedStore(
        preferences,
        conversationCipher,
        decode: decode,
      );
      chatStore = hydrated.store;
      snapshot = hydrated.snapshot;
      conversationMigrationFailed = hydrated.migrationFailed;
    }
  } else {
    // Native builds encrypt saved conversations. The key must be resolved
    // before the store exists, and a missing key with existing ciphertext is
    // fatal for this launch: generating a replacement would make that history
    // permanent garbage. BootLoader turns the typed failure into its retryable
    // screen.
    final bool encryptionEnabled = encryptConversations ?? !kIsWeb;
    if (encryptionEnabled) {
      final conversationKeys =
          conversationKeyStore ?? const SecureConversationKeyStore();
      final ConversationKey key = await conversationKeys.loadOrCreate(
        encryptedDataExists: _hasEncryptedRecords(preferences),
      );
      if (key.created) {
        // A new key means any old recovery envelope belongs to a key that no
        // longer opens current data. Keeping it would let stale code overwrite
        // the live key later. The recovery gate will offer a fresh code.
        await preferences.remove(RecoveryCodeStore.wrappedKey);
        await preferences.remove(RecoveryCodeStore.skippedKey);
      }
      conversationCipher = ConversationCipher(key.bytes);
      _validateConversationKey(preferences, conversationCipher);
    }
    final hydrated = await _hydrateEncryptedStore(
      preferences,
      conversationCipher,
      decode: decode,
    );
    chatStore = hydrated.store;
    snapshot = hydrated.snapshot;
    conversationMigrationFailed = hydrated.migrationFailed;
  }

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
  KeyReadResult secure = const KeyReadResult.missing();
  bool storageFailed = migration.storageFailed;
  if (!KeyPreferences(preferences).removalTombstone) {
    secure = await keyStore.readWithStatus();
    storageFailed = storageFailed || secure.failed;
  }
  final String secureKey = secure.value?.trim() ?? '';
  final String initialApiKey =
      secureKey.isNotEmpty ? secureKey : (migration.sessionKey ?? '');

  return BootstrapResult(
    preferences: preferences,
    conversationStore: chatStore,
    initialChatSnapshot: snapshot,
    keyStore: keyStore,
    initialApiKey: initialApiKey.trim(),
    keyStorageFailed: storageFailed,
    conversationCipher: conversationCipher,
    conversationMigrationFailed: conversationMigrationFailed,
  );
}

/// Builds the prefs store, decodes its snapshot and encrypts legacy records.
///
/// One store instance serves the whole launch. It decodes the snapshot and
/// performs every later write, so the fingerprint caches seeded here stay
/// warm; a second instance would rewrite every thread on the first save.
/// [cipher] is null only for the native plaintext path.
Future<
  ({
    PrefsConversationStore store,
    InitialChatSnapshot snapshot,
    bool migrationFailed,
  })
>
_hydrateEncryptedStore(
  SharedPreferences preferences,
  ConversationCipher? cipher, {
  Future<InitialChatSnapshot> Function(ConversationHydrationPayload)? decode,
}) async {
  final PrefsConversationStore store = PrefsConversationStore(
    preferences,
    cipher: cipher,
  );
  final ConversationHydrationPayload payload = store.readHydrationPayload();
  final InitialChatSnapshot snapshot = await (decode ??
      (payload) => _decodeInBackground(payload, cipher?.key))(payload);
  store.seedFromHydration(payload, snapshot);

  // Legacy plaintext is rewritten as envelopes before the app is usable. A
  // failure keeps every plaintext record and the legacy blob for a later boot;
  // it never blocks startup and never drops data.
  var migrationFailed = false;
  if (cipher != null) {
    migrationFailed = !await store.migrateToEncrypted();
    if (migrationFailed) {
      debugPrint(
        'Conversation encryption migration incomplete; retrying on next launch.',
      );
    }
  }
  return (store: store, snapshot: snapshot, migrationFailed: migrationFailed);
}

Future<InitialChatSnapshot> _decodeInBackground(
  ConversationHydrationPayload payload,
  Uint8List? key,
) {
  if (key == null) return compute(decodeHydrationPayload, payload);
  return compute(decodeHydrationPayloadWithKey, (payload: payload, key: key));
}

/// Whether any stored conversation data is already envelope-like.
///
/// Only the shape is inspected; boot must decide whether a key is required
/// before it can decrypt anything. Envelope-like includes damaged headers and
/// future versions: a missing key must not silently create a replacement that
/// leaves that data unreadable. The legacy blob counts too because migration
/// may encrypt it in place.
bool _hasEncryptedRecords(SharedPreferences preferences) {
  for (final key in preferences.getKeys().toList()) {
    if (!key.startsWith(ConversationStore.conversationKeyPrefix)) continue;
    final raw = preferences.getString(key);
    if (raw != null && ConversationCipher.looksLikeEnvelopeLike(raw)) {
      return true;
    }
  }
  final legacy = preferences.getString(ConversationStore.conversationsKey);
  return legacy != null && ConversationCipher.looksLikeEnvelopeLike(legacy);
}

/// Fails boot when exact envelopes exist but the active key opens none.
///
/// A key that cannot decrypt any current-format record is almost certainly the
/// wrong key, and continuing would show an empty history while migration keeps
/// the unreadable ciphertext. Envelope-like future-version records do not
/// prove a wrong key: this build cannot decrypt them by design.
void _validateConversationKey(
  SharedPreferences preferences,
  ConversationCipher cipher,
) {
  var exactEnvelopes = 0;
  var opened = false;
  void inspect(String? raw) {
    if (raw == null || !cipher.isEnvelope(raw)) return;
    exactEnvelopes++;
    if (cipher.decryptRecord(raw) != null) opened = true;
  }

  for (final key in preferences.getKeys().toList()) {
    if (!key.startsWith(ConversationStore.conversationKeyPrefix)) continue;
    inspect(preferences.getString(key));
  }
  inspect(preferences.getString(ConversationStore.conversationsKey));
  if (exactEnvelopes > 0 && !opened) {
    throw const ConversationKeyException(
      'The conversation key cannot open the saved history.',
    );
  }
}

/// Deletes every conversation record and the conversation key.
///
/// Only the explicit destructive recovery action on the boot error screen may
/// call this: it is the one path that intentionally discards unreadable
/// ciphertext.
Future<void> resetConversationStorageData({
  required SharedPreferences preferences,
  ConversationKeyStore? conversationKeyStore,
}) async {
  final keys = preferences.getKeys().toList();
  for (final key in keys) {
    final isConversation =
        key.startsWith(ConversationStore.conversationKeyPrefix) ||
        key == ConversationStore.conversationsKey ||
        key == ConversationStore.conversationIdsKey ||
        key == ConversationStore.activeIdKey ||
        key == ConversationStore.deletedConversationIdsKey ||
        key == RecoveryCodeStore.wrappedKey ||
        key == RecoveryCodeStore.skippedKey ||
        key == WebKeyStore.wrappedKey;
    if (!isConversation) continue;
    try {
      await preferences.remove(key);
    } on Object {
      // Keep deleting the rest; the retried boot reports the residue.
    }
  }
  await (conversationKeyStore ?? const SecureConversationKeyStore())
      .deleteKey();
}

/// Drops values stored under the wrong type.
///
/// `SharedPreferences.getString` throws on an int, so one corrupted value
/// would otherwise crash every provider that reads it after startup.
Future<void> _repairPreferences(SharedPreferences preferences) async {
  final List<String> corrupt = <String>[
    for (final String key in preferences.getKeys().toList())
      if (!_hasExpectedType(key, preferences.get(key))) key,
  ];
  for (final String key in corrupt) {
    await preferences.remove(key);
  }
}

bool _hasExpectedType(String key, Object? value) {
  if (value == null) return true;
  if (key == SecureKeyStore.clearedPreferencesKey ||
      key == OnboardingStatusNotifier.storageKey ||
      key == RecoveryCodeStore.skippedKey) {
    return value is bool;
  }
  if (key == SecureKeyStore.legacyPreferencesKey ||
      key == BaseUrlNotifier.storageKey ||
      key == SelectedModelNotifier.storageKey ||
      key == ThemeNotifier.storageKey ||
      key == LocaleNotifier.storageKey ||
      key == ConversationStore.conversationsKey ||
      key == ConversationStore.conversationIdsKey ||
      key == ConversationStore.activeIdKey ||
      key == ConversationStore.deletedConversationIdsKey ||
      key == ReminderStore.timeKey ||
      key == ReminderStore.languageKey ||
      key == ReminderStore.copyKey ||
      key == RecoveryCodeStore.wrappedKey ||
      key == WebKeyStore.wrappedKey ||
      key.startsWith(ConversationStore.conversationKeyPrefix)) {
    return value is String;
  }
  if (key == ReminderStore.hourKey || key == ReminderStore.minuteKey) {
    return value is int;
  }
  if (key == ReminderStore.enabledKey || key == ReminderStore.cleanupKey) {
    return value is bool;
  }
  return true;
}

/// Runs [bootstrapApp] behind a retryable, localized error screen.
///
/// `main()` starts this immediately so the native splash is replaced by a
/// Flutter frame before any disk, isolate decode or keychain work runs.
class BootLoader extends StatefulWidget {
  const BootLoader({
    super.key,
    this.bootstrap,
    this.webBootstrap,
    this.reset,
    this.recover,
    this.hasRecovery,
    this.webMode,
    this.webKeyWrap,
  });

  /// Injectable for tests; defaults to [bootstrapApp].
  final Bootstrap? bootstrap;

  /// Injectable web bootstrap; receives the gate's key or session-only choice.
  ///
  /// Defaults to [bootstrapApp]. Ignored on native launches.
  final WebBootstrap? webBootstrap;

  /// Whether this is a web launch; defaults to [kIsWeb].
  final bool? webMode;

  /// Injectable key derivation for the web gate; defaults to production.
  final KeyWrap? webKeyWrap;

  /// Injectable destructive recovery; defaults to deleting every conversation
  /// record and the conversation key from the real stores.
  final Future<void> Function()? reset;

  /// Restores the conversation key from a recovery code.
  ///
  /// Returns false for a wrong code, a damaged envelope or a secure-storage
  /// failure. Defaults to the real preferences and key store.
  final Future<bool> Function(String code)? recover;

  /// Whether a recovery envelope exists on this device.
  ///
  /// Defaults to reading the real preferences.
  final Future<bool> Function()? hasRecovery;

  @override
  State<BootLoader> createState() => _BootLoaderState();
}

class _BootLoaderState extends State<BootLoader> {
  BootstrapResult? _result;
  Object? _error;
  bool _running = true;
  bool _recoveryAvailable = false;
  int _attempt = 0;
  Uint8List? _webKey;
  bool _webSessionOnly = false;
  bool _webKeyResolved = false;

  bool get _isWeb => widget.webMode ?? kIsWeb;

  @override
  void initState() {
    super.initState();
    if (_isWeb) {
      // The gate loads preferences and resolves the key before boot runs.
      _running = false;
    } else {
      unawaited(_load());
    }
  }

  /// The gate's accepted choice, then the normal bootstrap chain.
  void _onWebReady(Uint8List? key, {required bool sessionOnly}) {
    if (!mounted) return;
    setState(() {
      _webKey = key;
      _webSessionOnly = sessionOnly;
      _webKeyResolved = true;
      _running = true;
      _error = null;
    });
    unawaited(_load());
  }

  Future<BootstrapResult> _runBootstrap() {
    final WebBootstrap? webBootstrap = widget.webBootstrap;
    if (_isWeb && webBootstrap != null) {
      return webBootstrap(webKey: _webKey, sessionOnly: _webSessionOnly);
    }
    final Bootstrap? custom = widget.bootstrap;
    if (custom != null) return custom();
    if (_isWeb) {
      return bootstrapApp(
        webMode: true,
        webKey: _webKey,
        webSessionOnly: _webSessionOnly,
      );
    }
    return bootstrapApp();
  }

  Future<void> _load() async {
    final int attempt = ++_attempt;
    try {
      final BootstrapResult result = await _runBootstrap();
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _result = result;
        _error = null;
        _running = false;
      });
    } catch (error, stackTrace) {
      if (error is WebKeyRequiredException && _isWeb) {
        if (!mounted || attempt != _attempt) return;
        // The gate's choice could not produce a usable key. Ask again instead
        // of showing the generic native error screen; nothing was written.
        setState(() {
          _webKey = null;
          _webSessionOnly = false;
          _webKeyResolved = false;
          _result = null;
          _error = null;
          _running = false;
        });
        return;
      }
      debugPrint('Startup bootstrap failed: $error\n$stackTrace');
      // A key failure may be recoverable with the user's one-time code. Only
      // that failure gets the affordance; a broken keychain read also lands
      // here, and the envelope check answers for both.
      var recoveryAvailable = false;
      if (error is ConversationKeyException) {
        try {
          recoveryAvailable =
              await (widget.hasRecovery ?? _storedRecoveryExists)();
        } on Object {
          recoveryAvailable = false;
        }
      }
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _error = error;
        _recoveryAvailable = recoveryAvailable;
        _running = false;
      });
    }
  }

  Future<void> _retry() async {
    if (_running) return;
    setState(() => _running = true);
    await _load();
  }

  Future<void> _reset() async {
    if (_running) return;
    setState(() => _running = true);
    try {
      await (widget.reset ?? _resetStoredConversations)();
    } catch (error, stackTrace) {
      // The retried boot below surfaces a still-broken state; a failed reset
      // must not leave the screen stuck on the spinner.
      debugPrint('Conversation reset failed: $error\n$stackTrace');
    }
    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_isWeb && !_webKeyResolved) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: WebEncryptionGate(
          // A failed keyed bootstrap returns here with the same widget type.
          // A fresh State prevents an in-flight busy flag from hiding the
          // passphrase fields forever.
          key: ValueKey<int>(_attempt),
          keyWrap: widget.webKeyWrap,
          onReady: _onWebReady,
        ),
      );
    }
    final BootstrapResult? result = _result;
    if (result != null) {
      return ProviderScope(
        overrides: <Override>[...appOverrides(), ...result.overrides],
        child: const MyApp(),
      );
    }
    if (_isWeb && _webKeyResolved && _error == null) {
      // The gate is gone and the keyed bootstrap is still running; keep the
      // screen neutral instead of flashing the native startup-error copy.
      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: _StartupErrorScreen(
        running: _running,
        onRetry: _retry,
        // Only a key failure has a recovery path that justifies destroying the
        // possibly-unreadable history.
        onReset: _error is ConversationKeyException ? _reset : null,
        onRecover:
            _recoveryAvailable && _error is ConversationKeyException
                ? (widget.recover ?? _recoverFromStoredEnvelope)
                : null,
      ),
    );
  }
}

Future<void> _resetStoredConversations() async {
  final preferences = await SharedPreferences.getInstance();
  await resetConversationStorageData(preferences: preferences);
}

/// Whether the real preference store holds a recovery envelope.
Future<bool> _storedRecoveryExists() async {
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  return RecoveryCodeStore(preferences).wrapped != null;
}

/// Restores the key from [code] using the real preference and key stores.
Future<bool> _recoverFromStoredEnvelope(String code) async {
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  return restoreConversationKeyFromCode(preferences: preferences, code: code);
}

class _StartupErrorScreen extends StatelessWidget {
  const _StartupErrorScreen({
    required this.running,
    required this.onRetry,
    this.onReset,
    this.onRecover,
  });

  final bool running;
  final VoidCallback onRetry;
  final Future<void> Function()? onReset;

  /// Present only when a stored envelope could make a retry succeed.
  final Future<bool> Function(String code)? onRecover;

  Future<void> _enterRecovery(BuildContext context) async {
    final Future<bool> Function(String code)? recover = onRecover;
    if (recover == null) return;
    final bool? restored = await showDialog<bool>(
      context: context,
      builder: (_) => _RecoveryCodeDialog(recover: recover),
    );
    if (restored == true) onRetry();
  }

  Future<void> _confirmReset(BuildContext context) async {
    final bool arabic = Localizations.localeOf(context).languageCode == 'ar';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final AppLocalizations? dialogL10n = Localizations.of<AppLocalizations>(
          dialogContext,
          AppLocalizations,
        );
        return AlertDialog(
          title: Text(
            dialogL10n?.deleteAllChatsConfirmTitle ??
                (arabic ? 'حذف كل المحادثات؟' : 'Delete all chats?'),
          ),
          content: Text(
            dialogL10n?.deleteAllChatsConfirmBody ??
                (arabic
                    ? 'سيتم حذف كل المحادثات المحفوظة. لا يمكن التراجع عن ذلك.'
                    : 'This deletes every saved conversation. This cannot be '
                        'undone.'),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(dialogL10n?.cancel ?? (arabic ? 'إلغاء' : 'Cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                dialogL10n?.deleteAllChatsConfirm ??
                    (arabic ? 'حذف الكل' : 'Delete all'),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    await onReset?.call();
  }

  @override
  Widget build(BuildContext context) {
    // The generated strings only need a Localizations ancestor, never
    // preferences. If even that is unavailable, fixed copy keeps the screen
    // readable instead of throwing a second error.
    final AppLocalizations? l10n = Localizations.of<AppLocalizations>(
      context,
      AppLocalizations,
    );
    final bool arabic = Localizations.localeOf(context).languageCode == 'ar';
    final String title =
        l10n?.startupErrorTitle ??
        (arabic ? 'تعذر تشغيل التطبيق' : "Couldn't start the app");
    final String body =
        l10n?.startupErrorBody ??
        (arabic
            ? 'بياناتك المحفوظة سليمة على الجهاز. حاول تاني للمتابعة.'
            : 'Your saved data is safe on this device. Retry to continue.');
    final String retry = l10n?.retry ?? (arabic ? 'حاول تاني' : 'Retry');
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.error_outline,
                  size: 48,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 24),
                if (running)
                  const CircularProgressIndicator()
                else
                  FilledButton(onPressed: onRetry, child: Text(retry)),
                if (!running && onRecover != null) ...<Widget>[
                  const SizedBox(height: 8),
                  FilledButton.tonal(
                    onPressed: () => _enterRecovery(context),
                    child: Text(
                      l10n?.recoveryCodeUse ??
                          (arabic
                              ? 'استخدم كود الاسترداد'
                              : 'Use recovery code'),
                    ),
                  ),
                ],
                if (!running && onReset != null) ...<Widget>[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => _confirmReset(context),
                    child: Text(
                      l10n?.settingsClearAllChats ??
                          (arabic ? 'مسح كل المحادثات' : 'Clear all chats'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks for a recovery code and retries the boot only after a success.
///
/// A wrong code, a damaged envelope or a storage failure all stay in the
/// dialog; none of them is allowed to reach the retry path or touch data.
class _RecoveryCodeDialog extends StatefulWidget {
  const _RecoveryCodeDialog({required this.recover});

  final Future<bool> Function(String code) recover;

  @override
  State<_RecoveryCodeDialog> createState() => _RecoveryCodeDialogState();
}

class _RecoveryCodeDialogState extends State<_RecoveryCodeDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _invalid = false;
  bool _submitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _invalid = false;
    });
    bool restored;
    try {
      restored = await widget.recover(_controller.text);
    } on Object {
      // A locked keychain or a damaged envelope is a rejected attempt, not a
      // crash on the screen the user needs to get their history back.
      restored = false;
    }
    if (!mounted) return;
    if (restored) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _submitting = false;
      _invalid = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.recoveryCodeEnterTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            controller: _controller,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            onSubmitted: (_) => _submit(),
          ),
          if (_invalid) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              l10n.recoveryCodeInvalid,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed:
              _submitting ? null : () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: Text(l10n.settingsSave),
        ),
      ],
    );
  }
}
