import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/core/ai/domain/base_url.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/max_tokens_provider.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/system_prompt_provider.dart';
import 'package:chat_ai_app/core/presentation/theme/theme_notifier.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

/// The API-key field and its save/clear actions.
class SettingsApiKeySection extends StatelessWidget {
  const SettingsApiKeySection({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.obscure,
    required this.hasKey,
    required this.envKeyInUse,
    required this.onToggleObscure,
    required this.onSave,
    required this.onRemove,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool obscure;
  final bool hasKey;
  final bool envKeyInUse;
  final VoidCallback onToggleObscure;
  final VoidCallback onSave;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.settingsApiKey,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 4),
        Text(
          hasKey ? l10n.settingsApiKeyConfigured : l10n.settingsApiKeyMissing,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (envKeyInUse) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            l10n.settingsEnvKeyInUse,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          focusNode: focusNode,
          obscureText: obscure,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            hintText: 'rv_...',
            suffixIcon: IconButton(
              tooltip: l10n.settingsApiKey,
              onPressed: onToggleObscure,
              icon: Icon(obscure ? Icons.visibility_off : Icons.visibility),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            TextButton(onPressed: onSave, child: Text(l10n.settingsSave)),
            TextButton(onPressed: onRemove, child: Text(l10n.settingsClearKey)),
          ],
        ),
      ],
    );
  }
}

/// The base-URL field, its hint and the validation message.
class SettingsBaseUrlSection extends StatelessWidget {
  const SettingsBaseUrlSection({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.error,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final BaseUrlError? error;

  String? _errorText(AppLocalizations l10n) {
    return switch (error) {
      null => null,
      BaseUrlError.invalidUrl => l10n.settingsBaseUrlInvalid,
      BaseUrlError.insecureScheme => l10n.baseUrlErrorInsecure,
      BaseUrlError.userInfoNotAllowed => l10n.baseUrlErrorUserInfo,
      BaseUrlError.missingHost => l10n.baseUrlErrorMissingHost,
      BaseUrlError.fragmentNotAllowed => l10n.baseUrlErrorFragment,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final String? errorText = _errorText(l10n);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.settingsBaseUrl,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 4),
        Text(
          l10n.settingsBaseUrlHint,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          focusNode: focusNode,
          autocorrect: false,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(hintText: ApiConfig.defaultBaseUrl),
        ),
        if (errorText != null) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            errorText,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}

/// Warns that saved chats are still waiting to be encrypted.
class SettingsEncryptionMigrationBanner extends StatelessWidget {
  const SettingsEncryptionMigrationBanner({
    super.key,
    required this.message,
    required this.retryLabel,
    required this.onRetry,
    required this.retrying,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;
  final bool retrying;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color foreground = theme.colorScheme.onErrorContainer;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(Icons.lock_outline, color: foreground),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(color: foreground),
                ),
              ),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: retrying ? null : onRetry,
              style: TextButton.styleFrom(foregroundColor: foreground),
              child: Text(retryLabel),
            ),
          ),
        ],
      ),
    );
  }
}

/// The custom-instructions field sent as the request's `system` turn.
class SettingsSystemPromptSection extends StatelessWidget {
  const SettingsSystemPromptSection({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onSave,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSave;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.settingsSystemPrompt,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 4),
        Text(
          l10n.settingsSystemPromptHelp(SystemPromptNotifier.maxChars),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          focusNode: focusNode,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          textCapitalization: TextCapitalization.sentences,
          minLines: 3,
          maxLines: 6,
          maxLength: SystemPromptNotifier.maxChars,
          decoration: InputDecoration(
            labelText: l10n.settingsSystemPromptLabel,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            TextButton(
              onPressed: onSave,
              child: Text(l10n.settingsSystemPromptSave),
            ),
            TextButton(
              onPressed: onClear,
              child: Text(l10n.settingsSystemPromptClear),
            ),
          ],
        ),
      ],
    );
  }
}

/// The output-token budget picker.
class SettingsMaxTokensSection extends StatelessWidget {
  const SettingsMaxTokensSection({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.settingsMaxTokens,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 4),
        Text(
          l10n.settingsMaxTokensHelp,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        SegmentedButton<int>(
          segments: <ButtonSegment<int>>[
            for (final int tokens in MaxTokensNotifier.allowedValues)
              ButtonSegment<int>(value: tokens, label: Text('$tokens')),
          ],
          selected: <int>{value},
          onSelectionChanged: (selection) => onChanged(selection.first),
        ),
      ],
    );
  }
}

/// The light/dark/system picker.
class SettingsThemeSection extends StatelessWidget {
  const SettingsThemeSection({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(l10n.settingsTheme, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 8),
        SegmentedButton<ThemeMode>(
          segments: <ButtonSegment<ThemeMode>>[
            for (final themeMode in kThemeModes)
              ButtonSegment<ThemeMode>(
                value: themeMode,
                label: Text(switch (themeMode) {
                  ThemeMode.light => l10n.settingsThemeLight,
                  ThemeMode.dark => l10n.settingsThemeDark,
                  ThemeMode.system => l10n.settingsThemeSystem,
                }),
              ),
          ],
          selected: <ThemeMode>{mode},
          onSelectionChanged: (selection) => onChanged(selection.first),
        ),
      ],
    );
  }
}

/// The app-language picker.
class SettingsLanguageSection extends StatelessWidget {
  const SettingsLanguageSection({
    super.key,
    required this.locale,
    required this.onChanged,
  });

  final Locale? locale;
  final ValueChanged<Locale?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        l10n.settingsLanguage,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      trailing: DropdownButton<Locale?>(
        value: locale,
        items: <DropdownMenuItem<Locale?>>[
          DropdownMenuItem<Locale?>(child: Text(l10n.languageSystem)),
          DropdownMenuItem<Locale?>(
            value: const Locale('en'),
            child: Text(l10n.languageEnglish),
          ),
          DropdownMenuItem<Locale?>(
            value: const Locale('ar'),
            child: Text(l10n.languageArabic),
          ),
        ],
        onChanged: onChanged,
      ),
    );
  }
}
