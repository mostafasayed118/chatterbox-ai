import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/core/ai/domain/base_url.dart';
import 'package:chat_ai_app/core/presentation/theme/theme_notifier.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

/// Error ink for a destructive text action, or null when [enabled] is false so
/// the theme's disabled tint applies instead of painting a disabled red.
ButtonStyle? _destructiveButtonStyle(
  ThemeData theme, {
  required bool enabled,
}) =>
    enabled
        ? TextButton.styleFrom(foregroundColor: theme.colorScheme.error)
        : null;

/// Text scale at which a settings row stops sharing one line with its control.
///
/// Below it the title takes the row's free space and the control stays at its
/// intrinsic width. At 2.0 the intrinsic width of a dropdown's longest item can
/// exceed the whole row (Arabic "الإنجليزية" at 320dp), and a `Row` cannot
/// shrink a non-flexible child.
const double _kStackControlAtTextScale = 1.5;

/// Whether [_SettingsRow] stacks its control and its dropdowns must expand.
bool _stacksControl(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) >= _kStackControlAtTextScale;

/// A settings row: the title and its control share one line.
///
/// At large text scales the control moves to its own line instead of squeezing
/// the title to nothing; a long localised label must wrap, never overflow.
class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.title, required this.control});

  final String title;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Widget titleText = Text(title, style: textTheme.bodyMedium);
    final bool stacked = _stacksControl(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (stacked) ...<Widget>[
          titleText,
          const SizedBox(height: 4),
          control,
        ] else
          // The control rides the title line: a long help paragraph must not
          // push the value off the label it belongs to.
          Row(
            children: <Widget>[
              Expanded(child: titleText),
              const SizedBox(width: 12),
              control,
            ],
          ),
      ],
    );
  }
}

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
        // A Wrap, not a Row: at large text scales the two labels cannot share
        // one line, and stacking beats clipping them.
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: <Widget>[
            TextButton(onPressed: onSave, child: Text(l10n.settingsSave)),
            TextButton(
              onPressed: onRemove,
              style: _destructiveButtonStyle(
                Theme.of(context),
                enabled: onRemove != null,
              ),
              child: Text(l10n.settingsClearKey),
            ),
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

/// The custom-instructions field sent as the request's `system` turn.
class SettingsSystemPromptSection extends StatelessWidget {
  const SettingsSystemPromptSection({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onSave,
    required this.onClear,
    required this.maxChars,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSave;
  final VoidCallback? onClear;
  final int maxChars;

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
          l10n.settingsSystemPromptHelp(maxChars),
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
          maxLength: maxChars,
          decoration: InputDecoration(
            labelText: l10n.settingsSystemPromptLabel,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: <Widget>[
            TextButton(
              onPressed: onSave,
              child: Text(l10n.settingsSystemPromptSave),
            ),
            TextButton(
              onPressed: onClear,
              style: _destructiveButtonStyle(
                Theme.of(context),
                enabled: onClear != null,
              ),
              child: Text(l10n.settingsSystemPromptClear),
            ),
          ],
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
    String labelFor(ThemeMode themeMode) => switch (themeMode) {
      ThemeMode.light => l10n.settingsThemeLight,
      ThemeMode.dark => l10n.settingsThemeDark,
      ThemeMode.system => l10n.settingsThemeSystem,
    };
    // A segmented button splits its width equally, so at the largest text
    // scale the labels break mid-word ("Ligh t"). Chips size to their label
    // and wrap as a group instead.
    final bool largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(l10n.settingsTheme, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 8),
        if (largeText)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: <Widget>[
              for (final themeMode in kThemeModes)
                ChoiceChip(
                  label: Text(labelFor(themeMode)),
                  selected: themeMode == mode,
                  onSelected: (_) => onChanged(themeMode),
                ),
            ],
          )
        else
          SegmentedButton<ThemeMode>(
            segments: <ButtonSegment<ThemeMode>>[
              for (final themeMode in kThemeModes)
                ButtonSegment<ThemeMode>(
                  value: themeMode,
                  label: Text(labelFor(themeMode)),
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
    return _SettingsRow(
      title: l10n.settingsLanguage,
      control: DropdownButtonHideUnderline(
        child: DropdownButton<Locale?>(
          value: locale,
          // Same reason as the token picker: the selected language label is a
          // non-flexible child of the button's own row.
          isExpanded: _stacksControl(context),
          icon: const Icon(Icons.expand_more),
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
      ),
    );
  }
}
