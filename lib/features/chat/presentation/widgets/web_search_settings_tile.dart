import 'package:chat_ai_app/core/ui/feedback.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/web_search_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Settings entry for the optional Brave Search key.
///
/// The key is separate from the model key: the app still answers without it,
/// and removing it switches the globe off.
class WebSearchSettingsTile extends ConsumerStatefulWidget {
  const WebSearchSettingsTile({super.key});

  @override
  ConsumerState<WebSearchSettingsTile> createState() =>
      _WebSearchSettingsTileState();
}

class _WebSearchSettingsTileState extends ConsumerState<WebSearchSettingsTile> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _obscure = true;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final String key = _controller.text.trim();
    if (key.isEmpty) return;
    setState(() => _saving = true);
    final bool saved = await ref.read(webSearchKeyProvider.notifier).save(key);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!saved) {
      showToast(context, l10n.settingsKeyStorageFailed);
      return;
    }
    _controller.clear();
    _focusNode.unfocus();
    showToast(context, l10n.webSearchKeySaved);
  }

  Future<void> _remove() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _saving = true);
    final bool removed = await ref.read(webSearchKeyProvider.notifier).clear();
    if (!mounted) return;
    setState(() => _saving = false);
    showToast(
      context,
      removed ? l10n.webSearchKeyRemoved : l10n.settingsKeyStorageFailed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool configured = ref.watch(webSearchConfiguredProvider);
    ref.listen<AsyncValue<String>>(webSearchKeyProvider, (
      AsyncValue<String>? previous,
      AsyncValue<String> next,
    ) {
      final String? key = next.valueOrNull;
      if (key != null && key.isNotEmpty && !_focusNode.hasFocus) {
        _controller.text = key;
      }
    });

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(l10n.webSearchSettingsTitle, style: textTheme.bodyMedium),
        const SizedBox(height: 4),
        Text(
          configured ? l10n.webSearchKeyConfigured : l10n.webSearchKeyMissing,
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: 4),
        Text(l10n.webSearchSettingsSubtitle, style: textTheme.bodySmall),
        const SizedBox(height: 8),
        TextField(
          controller: _controller,
          focusNode: _focusNode,
          enabled: !_saving,
          obscureText: _obscure,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: l10n.webSearchKeyLabel,
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: l10n.settingsApiKey,
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(
                _obscure
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
            ),
          ),
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 8),
        // Same reason as the API-key section: at 320dp with the largest text
        // scale the two labels are wider than the tile, so they wrap onto a
        // second line instead of overflowing.
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 4,
          children: <Widget>[
            TextButton(
              onPressed: configured && !_saving ? _remove : null,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: Text(l10n.settingsClearKey),
            ),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(l10n.settingsSave),
            ),
          ],
        ),
      ],
    );
  }
}
