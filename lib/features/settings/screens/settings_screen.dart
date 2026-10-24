import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/ai/api_config.dart';
import 'package:chat_ai_app/core/ai/effective_model_provider.dart';
import 'package:chat_ai_app/core/theme/theme_notifier.dart';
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
  late final FocusNode _apiKeyFocusNode;
  late final FocusNode _baseUrlFocusNode;
  bool _obscureKey = true;
  BaseUrlError? _baseUrlError;

  @override
  void initState() {
    super.initState();
    _apiKeyController = TextEditingController(text: ref.read(apiKeyProvider));
    _baseUrlController = TextEditingController(text: ref.read(baseUrlProvider));
    _apiKeyFocusNode = FocusNode();
    _baseUrlFocusNode = FocusNode();
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _baseUrlController.dispose();
    _apiKeyFocusNode.dispose();
    _baseUrlFocusNode.dispose();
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
        setState(() => _baseUrlError = result.error);
        return;
      }
    }

    // The URL decision is settled (unchanged or confirmed); only now may the
    // key be persisted for it.
    await ref.read(apiKeyProvider.notifier).save(_apiKeyController.text);
    if (!mounted) return;
    _baseUrlController.text = ref.read(baseUrlProvider);
    final bool keyStorageFailed = ref.read(keyStorageFailedProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          keyStorageFailed ? l10n.settingsKeyStorageFailed : l10n.settingsSave,
        ),
      ),
    );
  }

  Future<void> _removeKey() async {
    await ref.read(apiKeyProvider.notifier).clear();
    if (!mounted) return;
    _apiKeyController.clear();
    setState(() {});
    if (ref.read(keyStorageFailedProvider)) {
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.settingsKeyStorageFailed)));
    }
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

    final hasKey = ref.watch(apiKeyProvider).trim().isNotEmpty;
    final bool envKeyInUse =
        ApiConfig.environmentApiKey.isNotEmpty &&
        ref.watch(apiKeyProvider) == ApiConfig.environmentApiKey;
    // The model a request would actually use, not the stale saved id.
    final selectedModel = ref.watch(effectiveModelProvider);
    final themeMode = ref.watch(themeProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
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
          Text(
            l10n.settingsModel,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(selectedModel, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          SettingsThemeSection(
            mode: themeMode,
            onChanged:
                (mode) => ref.read(themeProvider.notifier).setTheme(mode),
          ),
          const SizedBox(height: 16),
          SettingsLanguageSection(
            locale: ref.watch(localeProvider),
            onChanged:
                (locale) => ref.read(localeProvider.notifier).select(locale),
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
