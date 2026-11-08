import 'dart:async';

import 'package:chat_ai_app/app/app.dart';
import 'package:chat_ai_app/app/bootstrap/bootstrap.dart';
import 'package:chat_ai_app/app/bootstrap/bootstrap_result.dart';
import 'package:chat_ai_app/app/di/app_overrides.dart';
import 'package:chat_ai_app/app/di/core_flags.dart';
import 'package:chat_ai_app/app/shell/web_encryption_gate.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:chat_ai_app/core/data/keys/web_key_store.dart';
import 'package:chat_ai_app/core/storage/data/database/database_opener.dart';
import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/features/chat/data/datasources/conversation_key_verifier_impl.dart';
import 'package:chat_ai_app/features/recovery/data/recovery_code_service.dart';
import 'package:chat_ai_app/features/recovery/presentation/widgets/recovery_code_dialog.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    return bootstrapApp(flags: CoreFlags.fromEnvironment());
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
  await resetConversationStorageData(
    preferences: preferences,
    openDatabase: openAppDatabase,
  );
}

/// Whether the real preference store holds a recovery envelope.
Future<bool> _storedRecoveryExists() async {
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  return RecoveryCodeStore(preferences).wrapped != null;
}

/// Restores the key from [code] using the real preference and key stores.
Future<bool> _recoverFromStoredEnvelope(String code) async {
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  return restoreConversationKeyFromCode(
    preferences: preferences,
    code: code,
    verifier: ConversationKeyVerifierImpl(
      preferences,
      (key) => ConversationCipher(key),
    ),
  );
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
      builder: (_) => RecoveryCodeDialog(onSubmit: recover),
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
            child: ContentWidth(
              maxWidth: AppContentWidth.form,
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
      ),
    );
  }
}
