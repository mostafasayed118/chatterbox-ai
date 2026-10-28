import 'dart:async';
import 'dart:typed_data';

import 'package:chat_ai_app/app/boot.dart' show resetConversationStorageData;
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/core/storage/recovery_code_service.dart';
import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:chat_ai_app/core/data/keys/web_key_store.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Receives the key unlocked for this web launch, or a session-only choice.
///
/// A null key is only ever paired with `sessionOnly: true`; the app then
/// writes no chat data at all.
typedef WebEncryptionReady =
    void Function(Uint8List? key, {required bool sessionOnly});

enum _GatePhase {
  loading,
  loadFailed,
  setup,
  unlock,
  stranded,
  recoveredPassphrase,
}

enum _GateError { tooShort, mismatch, wrongPassphrase, persistence, conflict }

/// Blocks the web app until it has a conversation key or a session-only choice.
///
/// The passphrase-wrapped key lives in preferences; the passphrase itself and
/// the unwrapped key are never written or logged. Only [onReady] receives key
/// bytes, so boot can build the encrypted store.
class WebEncryptionGate extends StatefulWidget {
  const WebEncryptionGate({
    super.key,
    required this.onReady,
    this.loadPreferences,
    this.keyWrap,
  });

  /// Called exactly once per accepted choice.
  final WebEncryptionReady onReady;

  /// Injectable preferences loader; defaults to [SharedPreferences].
  final Future<SharedPreferences> Function()? loadPreferences;

  /// Injectable key derivation; defaults to the production 210,000 rounds.
  final KeyWrap? keyWrap;

  @override
  State<WebEncryptionGate> createState() => _WebEncryptionGateState();
}

class _WebEncryptionGateState extends State<WebEncryptionGate> {
  final TextEditingController _passphrase = TextEditingController();
  final TextEditingController _confirm = TextEditingController();

  late final KeyWrap _keyWrap = widget.keyWrap ?? KeyWrap();

  _GatePhase _phase = _GatePhase.loading;
  _GateError? _error;
  SharedPreferences? _preferences;
  WebKeyStore? _store;
  Uint8List? _recoveredKey;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPreferences());
  }

  @override
  void dispose() {
    _passphrase.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    try {
      final preferences =
          await (widget.loadPreferences ?? SharedPreferences.getInstance)();
      if (!mounted) return;
      // A wrong-typed envelope value can never be used and would otherwise
      // crash the gate before boot's type repair runs. Removing the dead value
      // is safe; ciphertext, if present, still routes to the stranded view.
      for (final String key in <String>[
        WebKeyStore.wrappedKey,
        RecoveryCodeStore.wrappedKey,
      ]) {
        final Object? value = preferences.get(key);
        if (value != null && value is! String) {
          await preferences.remove(key);
        }
      }
      final Object? skipped = preferences.get(RecoveryCodeStore.skippedKey);
      if (skipped != null && skipped is! bool) {
        await preferences.remove(RecoveryCodeStore.skippedKey);
      }
      if (!mounted) return;
      final store = WebKeyStore(preferences, keyWrap: _keyWrap);
      final _GatePhase phase;
      if (store.isConfigured) {
        phase = _GatePhase.unlock;
      } else if (WebKeyStore.hasEncryptedRecords(preferences)) {
        phase = _GatePhase.stranded;
      } else {
        phase = _GatePhase.setup;
      }
      setState(() {
        _preferences = preferences;
        _store = store;
        _error = null;
        _busy = false;
        _recoveredKey = null;
        _phase = phase;
      });
    } on Object catch (error) {
      debugPrint('Web encryption gate could not read preferences: $error');
      if (!mounted) return;
      setState(() {
        _error = null;
        _busy = false;
        _phase = _GatePhase.loadFailed;
      });
    }
  }

  Future<void> _retryLoad() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _phase = _GatePhase.loading;
    });
    await _loadPreferences();
  }

  bool _validateNewPassphrase() {
    if (!KeyWrap.isValidPassphrase(_passphrase.text)) {
      setState(() => _error = _GateError.tooShort);
      return false;
    }
    if (_passphrase.text != _confirm.text) {
      setState(() => _error = _GateError.mismatch);
      return false;
    }
    return true;
  }

  Future<void> _submitSetup() async {
    if (_busy) return;
    setState(() => _error = null);
    if (!_validateNewPassphrase()) return;
    final store = _store;
    if (store == null) return;

    final String passphrase = _passphrase.text;
    setState(() => _busy = true);
    // Let the busy frame paint before the key derivation starts.
    await SchedulerBinding.instance.endOfFrame;

    WebKeySetupResult result;
    try {
      result = await store.setupResult(passphrase);
    } on Object {
      result = const WebKeySetupResult.failure();
    }
    if (!mounted) return;
    final Uint8List? key = result.key;
    if (key == null) {
      setState(() {
        _busy = false;
        _error = result.conflict ? _GateError.conflict : _GateError.persistence;
      });
      return;
    }
    widget.onReady(key, sessionOnly: false);
  }

  Future<void> _submitUnlock() async {
    if (_busy) return;
    final store = _store;
    final preferences = _preferences;
    if (store == null || preferences == null) return;
    setState(() => _error = null);
    final String passphrase = _passphrase.text;
    if (!KeyWrap.isValidPassphrase(passphrase)) {
      setState(() => _error = _GateError.wrongPassphrase);
      return;
    }

    setState(() => _busy = true);
    await SchedulerBinding.instance.endOfFrame;

    Uint8List? key;
    try {
      key = await store.unlock(passphrase);
    } on Object {
      key = null;
    }
    if (!mounted) return;
    if (key == null || !_keyOpensSavedData(preferences, key)) {
      setState(() {
        _busy = false;
        _error = _GateError.wrongPassphrase;
      });
      return;
    }
    widget.onReady(key, sessionOnly: false);
  }

  Future<void> _submitRecoveredPassphrase() async {
    if (_busy) return;
    final store = _store;
    final key = _recoveredKey;
    if (store == null || key == null) return;
    setState(() => _error = null);
    if (!_validateNewPassphrase()) return;

    final String passphrase = _passphrase.text;
    setState(() => _busy = true);
    await SchedulerBinding.instance.endOfFrame;

    bool saved;
    try {
      saved = await store.rewrap(passphrase, key);
    } on Object {
      saved = false;
    }
    if (!mounted) return;
    if (!saved) {
      setState(() {
        _busy = false;
        _error = _GateError.persistence;
      });
      return;
    }
    widget.onReady(key, sessionOnly: false);
  }

  bool _sessionSubmitted = false;

  void _continueSessionOnly() {
    // Idempotent without a spinner: a parent that keeps the gate mounted in a
    // test would otherwise show an animation that never stops.
    if (_busy || _sessionSubmitted) return;
    _sessionSubmitted = true;
    widget.onReady(null, sessionOnly: true);
  }

  /// Whether [key] can open at least one exact saved envelope.
  ///
  /// A passphrase can unwrap the key envelope yet still be stale for the saved
  /// chats (for example after an interrupted rewrap elsewhere). Booting would
  /// show an empty history over unreadable records, so reject it as a wrong
  /// passphrase. No data is touched. Damaged values are not judged here: boot
  /// repairs their types and reports them separately.
  bool _keyOpensSavedData(SharedPreferences preferences, Uint8List key) {
    try {
      final cipher = ConversationCipher(key);
      var sawEnvelope = false;
      bool opens(String? raw) {
        if (raw == null || !cipher.isEnvelope(raw)) return false;
        sawEnvelope = true;
        return cipher.decryptRecord(raw) != null;
      }

      for (final String name in preferences.getKeys().toList()) {
        if (!name.startsWith(ConversationStore.conversationKeyPrefix)) continue;
        if (opens(preferences.getString(name))) return true;
      }
      if (opens(preferences.getString(ConversationStore.conversationsKey))) {
        return true;
      }
      return !sawEnvelope;
    } on Object {
      return true;
    }
  }

  Future<void> _useRecoveryCode() async {
    if (_busy) return;
    final preferences = _preferences;
    if (preferences == null) return;

    final Uint8List? key = await showDialog<Uint8List>(
      context: context,
      builder:
          (_) => _RecoveryCodeDialog(
            unwrap: (String code) async {
              final String? wrapped = RecoveryCodeStore(preferences).wrapped;
              if (wrapped == null) return null;
              Uint8List? candidate;
              try {
                candidate = await _keyWrap.unwrapAsync(wrapped, code);
              } on Object {
                candidate = null;
              }
              if (candidate == null ||
                  !_keyOpensSavedData(preferences, candidate)) {
                return null;
              }
              return candidate;
            },
          ),
    );
    if (!mounted || key == null) return;
    _passphrase.clear();
    _confirm.clear();
    setState(() {
      _recoveredKey = key;
      _error = null;
      _phase = _GatePhase.recoveredPassphrase;
    });
  }

  Future<void> _confirmReset() async {
    if (_busy) return;
    final bool confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) {
            final l10n = AppLocalizations.of(dialogContext);
            return AlertDialog(
              title: Text(l10n.deleteAllChatsConfirmTitle),
              content: Text(l10n.deleteAllChatsConfirmBody),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(l10n.cancel),
                ),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(l10n.deleteAllChatsConfirm),
                ),
              ],
            );
          },
        ) ??
        false;
    if (!mounted || !confirmed) return;

    final preferences = _preferences;
    final store = _store;
    if (preferences == null || store == null) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await resetConversationStorageData(
        preferences: preferences,
        // The web has no platform keychain; the wrapped key is the only key.
        conversationKeyStore: const _WebResetKeyStore(),
      );
    } on Object {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _GateError.persistence;
      });
      return;
    }
    if (!mounted) return;
    // A removal can be refused without throwing. Do not switch to setup while
    // any encrypted record or key envelope survives; the reset stays retryable.
    if (_conversationDataRemains(preferences)) {
      setState(() {
        _busy = false;
        _error = _GateError.persistence;
      });
      return;
    }

    _passphrase.clear();
    _confirm.clear();
    setState(() {
      _busy = false;
      _error = null;
      _recoveredKey = null;
      _phase = _GatePhase.setup;
    });
  }

  String? _errorMessage(AppLocalizations l10n) {
    return switch (_error) {
      _GateError.tooShort => l10n.webPassphraseTooShort,
      _GateError.mismatch => l10n.webPassphraseMismatch,
      _GateError.wrongPassphrase => l10n.webWrongPassphrase,
      _GateError.persistence => l10n.persistenceFailed,
      _GateError.conflict => l10n.webEncryptionConflict,
      null => null,
    };
  }

  /// Whether any conversation record, index, or key envelope survived a reset.
  bool _conversationDataRemains(SharedPreferences preferences) {
    for (final String key in preferences.getKeys()) {
      if (key.startsWith(ConversationStore.conversationKeyPrefix) ||
          key == ConversationStore.conversationsKey ||
          key == ConversationStore.conversationIdsKey ||
          key == ConversationStore.activeIdKey ||
          key == ConversationStore.deletedConversationIdsKey ||
          key == RecoveryCodeStore.wrappedKey ||
          key == WebKeyStore.wrappedKey) {
        return true;
      }
    }
    return false;
  }

  bool get _recoveryAvailable {
    final preferences = _preferences;
    if (preferences == null) return false;
    try {
      return RecoveryCodeStore(preferences).isConfigured;
    } on Object {
      return false;
    }
  }

  Widget _passphraseField({
    required TextEditingController controller,
    required String label,
    required bool enabled,
    bool submit = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        enabled: enabled,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: submit ? TextInputAction.done : TextInputAction.next,
        onSubmitted:
            submit && !_busy
                ? (_) =>
                    _phase == _GatePhase.unlock
                        ? _submitUnlock()
                        : _phase == _GatePhase.setup
                        ? _submitSetup()
                        : _submitRecoveredPassphrase()
                : null,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _errorText(AppLocalizations l10n) {
    final String? message = _errorMessage(l10n);
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.error,
        ),
      ),
    );
  }

  Widget _busyIndicator() {
    if (!_busy) return const SizedBox.shrink();
    return const Padding(
      padding: EdgeInsets.only(top: 16),
      child: Center(child: CircularProgressIndicator()),
    );
  }

  List<Widget> _header({
    required IconData icon,
    required String title,
    required String body,
  }) {
    final theme = Theme.of(context);
    return <Widget>[
      Icon(icon, size: 48, color: theme.colorScheme.primary),
      const SizedBox(height: 16),
      Text(
        title,
        textAlign: TextAlign.center,
        style: theme.textTheme.titleLarge,
      ),
      const SizedBox(height: 12),
      Text(
        body,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium,
      ),
      const SizedBox(height: 20),
    ];
  }

  Widget _setupView(AppLocalizations l10n) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ..._header(
          icon: Icons.lock_outline,
          title: l10n.webSetupTitle,
          body: l10n.webSetupBody,
        ),
        _passphraseField(
          controller: _passphrase,
          label: l10n.webPassphrase,
          enabled: !_busy,
        ),
        _passphraseField(
          controller: _confirm,
          label: l10n.webPassphraseConfirm,
          enabled: !_busy,
          submit: true,
        ),
        _errorText(l10n),
        FilledButton(
          onPressed: _busy ? null : _submitSetup,
          child: Text(l10n.webSetupAction),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : _continueSessionOnly,
          child: Text(l10n.webSessionOnly),
        ),
        const SizedBox(height: 12),
        Text(
          l10n.webSessionOnlyWarning,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
        _busyIndicator(),
      ],
    );
  }

  Widget _unlockView(AppLocalizations l10n) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ..._header(
          icon: Icons.lock_outline,
          title: l10n.webUnlockTitle,
          body: l10n.webUnlockBody,
        ),
        _passphraseField(
          controller: _passphrase,
          label: l10n.webPassphrase,
          enabled: !_busy,
          submit: true,
        ),
        _errorText(l10n),
        FilledButton(
          onPressed: _busy ? null : _submitUnlock,
          child: Text(l10n.webUnlockAction),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : _continueSessionOnly,
          child: Text(l10n.webSessionOnly),
        ),
        const SizedBox(height: 12),
        Text(
          l10n.webSessionOnlyWarning,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
        if (_recoveryAvailable) ...<Widget>[
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _busy ? null : _useRecoveryCode,
            child: Text(l10n.recoveryCodeUse),
          ),
        ],
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : _confirmReset,
          child: Text(l10n.webResetHistory),
        ),
        _busyIndicator(),
      ],
    );
  }

  Widget _recoveredView(AppLocalizations l10n) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ..._header(
          icon: Icons.key_outlined,
          title: l10n.webRecoveredSetPassphrase,
          body: l10n.webSetupBody,
        ),
        _passphraseField(
          controller: _passphrase,
          label: l10n.webPassphrase,
          enabled: !_busy,
        ),
        _passphraseField(
          controller: _confirm,
          label: l10n.webPassphraseConfirm,
          enabled: !_busy,
          submit: true,
        ),
        _errorText(l10n),
        FilledButton(
          onPressed: _busy ? null : _submitRecoveredPassphrase,
          child: Text(l10n.webSetupAction),
        ),
        _busyIndicator(),
      ],
    );
  }

  Widget _strandedView(AppLocalizations l10n) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ..._header(
          icon: Icons.lock_outline,
          title: l10n.webUnlockTitle,
          body: l10n.webEncryptionConflict,
        ),
        _errorText(l10n),
        if (_recoveryAvailable) ...<Widget>[
          FilledButton(
            onPressed: _busy ? null : _useRecoveryCode,
            child: Text(l10n.recoveryCodeUse),
          ),
          const SizedBox(height: 8),
        ],
        TextButton(
          onPressed: _busy ? null : _continueSessionOnly,
          child: Text(l10n.webSessionOnly),
        ),
        const SizedBox(height: 12),
        Text(
          l10n.webSessionOnlyWarning,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : _confirmReset,
          child: Text(l10n.webResetHistory),
        ),
        _busyIndicator(),
      ],
    );
  }

  Widget _loadFailedView(AppLocalizations l10n) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
        const SizedBox(height: 16),
        Text(
          l10n.startupErrorTitle,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(
          l10n.startupErrorBody,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 24),
        if (_busy)
          const Center(child: CircularProgressIndicator())
        else
          FilledButton(onPressed: _retryLoad, child: Text(l10n.retry)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final Widget body = switch (_phase) {
      _GatePhase.loading => const Center(child: CircularProgressIndicator()),
      _GatePhase.loadFailed => _loadFailedView(l10n),
      _GatePhase.setup => _setupView(l10n),
      _GatePhase.unlock => _unlockView(l10n),
      _GatePhase.stranded => _strandedView(l10n),
      _GatePhase.recoveredPassphrase => _recoveredView(l10n),
    };
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: body,
            ),
          ),
        ),
      ),
    );
  }
}

/// The web has no platform keychain, so a reset must not touch one.
class _WebResetKeyStore implements ConversationKeyStore {
  const _WebResetKeyStore();

  @override
  Future<ConversationKey> loadOrCreate({required bool encryptedDataExists}) {
    throw UnsupportedError('The web has no platform conversation key store.');
  }

  @override
  Future<void> restoreKey(Uint8List key) async {}

  @override
  Future<void> deleteKey() async {}
}

/// Validates a recovery code before handing the recovered key back.
class _RecoveryCodeDialog extends StatefulWidget {
  const _RecoveryCodeDialog({required this.unwrap});

  final Future<Uint8List?> Function(String code) unwrap;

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
    await SchedulerBinding.instance.endOfFrame;
    final Uint8List? key = await widget.unwrap(_controller.text);
    if (!mounted) return;
    if (key == null) {
      setState(() {
        _submitting = false;
        _invalid = true;
      });
      return;
    }
    Navigator.of(context).pop(key);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
            enabled: !_submitting,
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
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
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
