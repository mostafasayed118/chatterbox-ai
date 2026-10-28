import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/core/ai/domain/base_url.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/effective_model_provider.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/max_tokens_provider.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/system_prompt_provider.dart';
import 'package:chat_ai_app/core/presentation/providers/key_store_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/theme_notifier.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/settings/locale_provider.dart';
import 'package:chat_ai_app/features/settings/widgets/settings_sections.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lets the user point the app at an AI backend and pick a model.
///
/// Feature-owned tiles are injected by the composition root ([extraTiles]) so
/// this screen does not import another feature.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key, this.extraTiles = const <Widget>[]});

  /// Feature tiles rendered between the language picker and the security note.
  final List<Widget> extraTiles;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _apiKeyController;
  late final TextEditingController _baseUrlController;
  late final TextEditingController _systemPromptController;
  late final FocusNode _apiKeyFocusNode;
  late final FocusNode _baseUrlFocusNode;
  late final FocusNode _systemPromptFocusNode;
  bool _obscureKey = true;
  BaseUrlError? _baseUrlError;
  bool _retryingMigration = false;

  @override
  void initState() {
    super.initState();
    _apiKeyController = TextEditingController(text: ref.read(apiKeyProvider));
    _baseUrlController = TextEditingController(text: ref.read(baseUrlProvider));
    _systemPromptController = TextEditingController(
      text: ref.read(systemPromptProvider),
    );
    _apiKeyFocusNode = FocusNode();
    _baseUrlFocusNode = FocusNode();
    _systemPromptFocusNode = FocusNode();
    // A keychain that failed during boot is surfaced once, after the first
    // frame, instead of on every rebuild.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(initialKeyStorageFailedProvider)) {
        _showSnack(AppLocalizations.of(context).settingsKeyStorageFailed);
      }
    });
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _baseUrlController.dispose();
    _systemPromptController.dispose();
    _apiKeyFocusNode.dispose();
    _baseUrlFocusNode.dispose();
    _systemPromptFocusNode.dispose();
    super.dispose();
  }

  Future<bool?> _confirmOriginChange(AppLocalizations l10n, String origin) {
    return showDialog<bool>(
      context: context,
      builder:
          (BuildContext dialogContext) => AlertDialog(
            title: Text(l10n.settingsBaseUrlHostChangedTitle),
            content: Text(l10n.settingsBaseUrlHostChangedBody(origin)),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(l10n.settingsBaseUrlHostChangedConfirm),
              ),
            ],
          ),
    );
  }

  String _originLabel(Uri uri) {
    final int defaultPort = uri.scheme == 'http' ? 80 : 443;
    final String host =
        uri.port == defaultPort ? uri.host : '${uri.host}:${uri.port}';
    // Never hide a scheme downgrade (the loopback dev exception is plain HTTP).
    return uri.scheme == 'https' ? host : '${uri.scheme}://$host';
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final BaseUrlNotifier notifier = ref.read(baseUrlProvider.notifier);
    BaseUrlSaveResult result = await notifier.save(_baseUrlController.text);
    if (!mounted) return;
    if (result.error != null) {
      setState(() => _baseUrlError = result.error);
      return;
    }
    setState(() => _baseUrlError = null);

    // The notifier owns the "key must not move origin" policy; this widget
    // only renders the confirmation it asks for.
    final Uri? pendingOrigin = result.pendingOrigin;
    if (pendingOrigin != null) {
      final bool? confirmed = await _confirmOriginChange(
        l10n,
        _originLabel(pendingOrigin),
      );
      if (confirmed != true || !mounted) return;
      result = await notifier.save(
        _baseUrlController.text,
        confirmOriginChange: true,
      );
      if (!mounted) return;
      if (!result.saved) {
        if (result.persistenceFailed) {
          _showSnack(l10n.persistenceFailed);
        } else {
          setState(() => _baseUrlError = result.error);
        }
        return;
      }
    }

    // A base URL that reached the session but not the store must not be
    // presented as saved.
    if (result.persistenceFailed) {
      _showSnack(l10n.persistenceFailed);
      return;
    }

    // The URL decision is settled (unchanged or confirmed); only now may the
    // key be persisted for it.
    final bool stored = await ref
        .read(apiKeyProvider.notifier)
        .save(_apiKeyController.text);
    if (!mounted) return;
    _baseUrlController.text = ref.read(baseUrlProvider);
    if (!stored) {
      // The session still has the key, but it will not survive a restart.
      _showSnack(l10n.settingsKeyStorageFailed);
      return;
    }
    // A web store is memory-only: never imply the key was written to disk.
    _showSnack(
      ref.read(keyStoreProvider).isSessionOnly
          ? l10n.settingsSavedForSession
          : l10n.settingsSaved,
    );
  }

  Future<void> _removeKey() async {
    final bool cleared = await ref.read(apiKeyProvider.notifier).clear();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    if (cleared) {
      _apiKeyController.clear();
      _showSnack(l10n.settingsSaved);
    } else {
      // The credential may still be in the OS store; never claim it was
      // removed just because the session no longer uses it.
      _showSnack(l10n.settingsKeyStorageFailed);
    }
    setState(() {});
  }

  Future<void> _setTheme(ThemeMode mode) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool saved = await ref.read(themeProvider.notifier).setTheme(mode);
    if (!mounted || saved) return;
    _showSnack(l10n.persistenceFailed);
  }

  Future<void> _setLocale(Locale? locale) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool saved = await ref.read(localeProvider.notifier).select(locale);
    if (!mounted || saved) return;
    _showSnack(l10n.persistenceFailed);
  }

  Future<void> _setMaxTokens(int tokens) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool saved = await ref
        .read(maxTokensProvider.notifier)
        .select(tokens);
    if (!mounted || saved) return;
    _showSnack(l10n.persistenceFailed);
  }

  Future<void> _saveSystemPrompt() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool saved = await ref
        .read(systemPromptProvider.notifier)
        .save(_systemPromptController.text);
    if (!mounted) return;
    if (!saved) {
      _showSnack(l10n.persistenceFailed);
      return;
    }
    // The notifier trims, so show the value that was actually stored.
    _systemPromptController.text = ref.read(systemPromptProvider);
    _showSnack(l10n.settingsSystemPromptSaved);
  }

  Future<void> _clearSystemPrompt() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool cleared = await ref.read(systemPromptProvider.notifier).clear();
    if (!mounted) return;
    if (!cleared) {
      _showSnack(l10n.persistenceFailed);
      return;
    }
    _systemPromptController.clear();
    _showSnack(l10n.settingsSystemPromptCleared);
  }

  Future<void> _retryMigration() async {
    if (_retryingMigration) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ConversationMigrationStatusNotifier status = ref.read(
      conversationMigrationFailedProvider.notifier,
    );
    final ConversationStore store = ref.read(conversationStoreProvider);
    setState(() => _retryingMigration = true);
    bool migrated;
    try {
      migrated = await store.migrateToEncrypted();
    } on Object {
      migrated = false;
    }
    status.report(!migrated);
    if (!mounted) return;
    setState(() => _retryingMigration = false);
    if (!migrated) _showSnack(l10n.persistenceFailed);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Keep the fields in sync with changes made elsewhere, but never rewrite
    // text the user is currently editing.
    ref.listen<String>(apiKeyProvider, (String? previous, String next) {
      if (!_apiKeyFocusNode.hasFocus && _apiKeyController.text != next) {
        _apiKeyController.text = next;
      }
    });
    ref.listen<String>(baseUrlProvider, (String? previous, String next) {
      if (!_baseUrlFocusNode.hasFocus && _baseUrlController.text != next) {
        _baseUrlController.text = next;
      }
    });
    ref.listen<String>(systemPromptProvider, (String? previous, String next) {
      if (!_systemPromptFocusNode.hasFocus &&
          _systemPromptController.text != next) {
        _systemPromptController.text = next;
      }
    });

    final hasKey = ref.watch(apiKeyProvider).trim().isNotEmpty;
    final bool envKeyInUse =
        ApiConfig.usableEnvironmentApiKey.isNotEmpty &&
        ref.watch(apiKeyProvider) == ApiConfig.usableEnvironmentApiKey;
    // The model a request would actually use, not the stale saved id.
    final selectedModel = ref.watch(effectiveModelProvider);
    final themeMode = ref.watch(themeProvider);
    final bool hasSystemPrompt = ref.watch(systemPromptProvider).isNotEmpty;
    final bool migrationFailed = ref.watch(conversationMigrationFailedProvider);
    final double bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
        children: <Widget>[
          if (migrationFailed) ...<Widget>[
            SettingsEncryptionMigrationBanner(
              message: l10n.settingsEncryptionMigrationFailed,
              retryLabel: l10n.retry,
              retrying: _retryingMigration,
              onRetry: _retryMigration,
            ),
            const SizedBox(height: 16),
          ],
          SettingsApiKeySection(
            controller: _apiKeyController,
            focusNode: _apiKeyFocusNode,
            obscure: _obscureKey,
            hasKey: hasKey,
            envKeyInUse: envKeyInUse,
            onToggleObscure: () => setState(() => _obscureKey = !_obscureKey),
            onSave: _save,
            onRemove: hasKey ? _removeKey : null,
          ),
          const SizedBox(height: 16),
          SettingsBaseUrlSection(
            controller: _baseUrlController,
            focusNode: _baseUrlFocusNode,
            error: _baseUrlError,
          ),
          const SizedBox(height: 16),
          SettingsSystemPromptSection(
            controller: _systemPromptController,
            focusNode: _systemPromptFocusNode,
            onSave: _saveSystemPrompt,
            onClear: hasSystemPrompt ? _clearSystemPrompt : null,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.settingsModel,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(selectedModel, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          SettingsMaxTokensSection(
            value: ref.watch(maxTokensProvider),
            onChanged: _setMaxTokens,
          ),
          const SizedBox(height: 16),
          SettingsThemeSection(mode: themeMode, onChanged: _setTheme),
          const SizedBox(height: 16),
          SettingsLanguageSection(
            locale: ref.watch(localeProvider),
            onChanged: _setLocale,
          ),
          for (final Widget tile in widget.extraTiles) ...<Widget>[
            const SizedBox(height: 16),
            tile,
          ],
          const SizedBox(height: 24),
          Text(
            l10n.settingsSecurityNote,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
