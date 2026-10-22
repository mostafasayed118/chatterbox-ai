import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/theme/theme_notifier.dart';
import 'package:chat_ai_app/core/utils/app_strings.dart';
import 'package:chat_ai_app/features/chat_gemini/providers/chat_provider.dart';
import 'package:chat_ai_app/features/notifications/reminder_settings.dart';
import 'package:chat_ai_app/features/settings/locale_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lets the user point the app at an AI backend and pick a model.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _apiKeyController;
  late final TextEditingController _baseUrlController;
  bool _obscureKey = true;

  @override
  void initState() {
    super.initState();
    _apiKeyController = TextEditingController(text: ref.read(apiKeyProvider));
    _baseUrlController = TextEditingController(text: ref.read(baseUrlProvider));
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _baseUrlController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await ref.read(apiKeyProvider.notifier).save(_apiKeyController.text);
    await ref.read(baseUrlProvider.notifier).save(_baseUrlController.text);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text(AppStrings.settingsSave)));
  }

  Future<void> _removeKey() async {
    await ref.read(apiKeyProvider.notifier).clear();
    _apiKeyController.clear();
    if (!mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final hasKey = ref.watch(apiKeyProvider).trim().isNotEmpty;
    final selectedModel = ref.watch(selectedModelProvider);
    final themeMode = ref.watch(themeProvider);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(
            AppStrings.settingsApiKey,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(
            hasKey
                ? AppStrings.settingsApiKeyConfigured
                : AppStrings.settingsApiKeyMissing,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _apiKeyController,
            obscureText: _obscureKey,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              hintText: 'rv_...',
              suffixIcon: IconButton(
                tooltip: AppStrings.settingsApiKey,
                onPressed: () => setState(() => _obscureKey = !_obscureKey),
                icon: Icon(
                  _obscureKey ? Icons.visibility_off : Icons.visibility,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              TextButton(
                onPressed: _save,
                child: const Text(AppStrings.settingsSave),
              ),
              TextButton(
                onPressed: hasKey ? _removeKey : null,
                child: const Text(AppStrings.settingsClearKey),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            AppStrings.settingsBaseUrl,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(
            AppStrings.settingsBaseUrlHint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _baseUrlController,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              hintText: 'https://api.river.ai/v1',
            ),
          ),
          const SizedBox(height: 16),
          Text(
            AppStrings.settingsModel,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(selectedModel, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          Text(
            AppStrings.settingsTheme,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          SegmentedButton<ThemeMode>(
            segments: <ButtonSegment<ThemeMode>>[
              const ButtonSegment<ThemeMode>(
                value: ThemeMode.light,
                label: Text(AppStrings.settingsThemeLight),
              ),
              const ButtonSegment<ThemeMode>(
                value: ThemeMode.dark,
                label: Text(AppStrings.settingsThemeDark),
              ),
            ],
            selected: <ThemeMode>{themeMode},
            onSelectionChanged: (selection) {
              ref.read(themeProvider.notifier).setTheme(selection.first);
            },
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              AppLocalizations.of(context).settingsLanguage,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            trailing: DropdownButton<Locale?>(
              value: ref.watch(localeProvider),
              items: <DropdownMenuItem<Locale?>>[
                DropdownMenuItem<Locale?>(
                  child: Text(AppLocalizations.of(context).languageSystem),
                ),
                DropdownMenuItem<Locale?>(
                  value: const Locale('en'),
                  child: Text(AppLocalizations.of(context).languageEnglish),
                ),
                DropdownMenuItem<Locale?>(
                  value: const Locale('ar'),
                  child: Text(AppLocalizations.of(context).languageArabic),
                ),
              ],
              onChanged:
                  (locale) => ref.read(localeProvider.notifier).select(locale),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed:
                () => ref.read(chatProvider.notifier).deleteAllConversations(),
            icon: const Icon(Icons.delete_outline),
            label: const Text(AppStrings.settingsClearChat),
          ),
          const SizedBox(height: 24),
          const ReminderSettingsTile(),
          const SizedBox(height: 24),
          Text(
            AppStrings.settingsSecurityNote,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
