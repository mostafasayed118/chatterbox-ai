import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/core/routing/links.dart';
import 'package:chat_ai_app/core/routing/routes.dart';
import 'package:chat_ai_app/core/ui/feedback.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/key_store_providers.dart';
import 'package:chat_ai_app/core/utils/app_assets.dart';
import 'package:chat_ai_app/features/auth/presentation/providers/onboarding_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  /// The user must read and accept the privacy notice before chatting: the app
  /// sends their messages to a third-party AI provider.
  bool _accepted = false;

  /// Whether the consent step is done and the key step is offered in place of
  /// the continue button.
  bool _keyStep = false;
  bool _obscureKey = true;
  bool _submitting = false;
  String? _keyError;
  late final TextEditingController _keyController;
  late final FocusNode _keyFocusNode;

  @override
  void initState() {
    super.initState();
    _keyController = TextEditingController();
    _keyFocusNode = FocusNode();
  }

  @override
  void dispose() {
    _keyController.dispose();
    _keyFocusNode.dispose();
    super.dispose();
  }

  Future<void> _showPolicy() {
    final l10n = AppLocalizations.of(context);
    return showDialog<void>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: Text(l10n.privacyPolicyLink),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(l10n.privacyConsentBody),
                  const SizedBox(height: 16),
                  Text(l10n.privacyPolicyLocation),
                  const SizedBox(height: 4),
                  // Selectable so the address can be copied into a browser; the
                  // app has no link plugin, and the same URL is on the store
                  // listing. Forced LTR because a URL is always left-to-right,
                  // including in the Arabic UI.
                  const Directionality(
                    textDirection: TextDirection.ltr,
                    child: SelectableText(kPrivacyPolicyUrl),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.done),
              ),
            ],
          ),
    );
  }

  void _setAccepted(bool value) {
    setState(() {
      _accepted = value;
      if (!value) {
        // Revoking consent closes the key step: the user must accept again
        // before either path can finish onboarding.
        _keyStep = false;
        _keyError = null;
      }
    });
  }

  void _openKeyStep() {
    if (!_accepted || _submitting) return;
    setState(() => _keyStep = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keyFocusNode.requestFocus();
    });
  }

  Future<void> _acceptKey() async {
    if (_submitting || !_accepted) return;
    final l10n = AppLocalizations.of(context);
    final String key = _keyController.text.trim();
    if (key.isEmpty) {
      setState(() => _keyError = l10n.onboardingKeyRequired);
      return;
    }
    if (!key.startsWith('rv_')) {
      setState(() => _keyError = l10n.onboardingKeyInvalid);
      return;
    }
    setState(() {
      _keyError = null;
      _submitting = true;
    });

    // The notifier verifies the write by reading it back, so reaching the chat
    // means the key survives a restart (or, on web, the session-only store
    // accepted it).
    final bool saved = await ref.read(apiKeyProvider.notifier).save(key);
    if (!mounted) return;
    // The checkbox is disabled while submitting, but a revoke that still
    // lands before this point must win over the completed write.
    if (!_accepted) {
      setState(() => _submitting = false);
      return;
    }
    if (!saved) {
      setState(() => _submitting = false);
      showToast(context, l10n.settingsKeyStorageFailed);
      return;
    }
    await _finish();
  }

  Future<void> _later() async {
    if (_submitting || !_accepted) return;
    setState(() => _submitting = true);
    await _finish();
  }

  Future<void> _finish() async {
    final bool completed =
        await ref.read(onboardingCompletedProvider.notifier).complete();
    if (!mounted) return;
    if (!_accepted) {
      setState(() => _submitting = false);
      return;
    }
    if (!completed) {
      setState(() => _submitting = false);
      showToast(context, AppLocalizations.of(context).persistenceFailed);
      return;
    }
    await Navigator.of(
      context,
    ).pushNamedAndRemoveUntil(AppRoutes.chat, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ContentWidth(
            maxWidth: AppContentWidth.form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 16),
                Text(
                  l10n.onboardingTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 10),
                Text(
                  l10n.onboardingSubtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Image.asset(AppAssets.onboarding, height: 180),
                const SizedBox(height: 16),
                _ConsentCard(
                  accepted: _accepted,
                  enabled: !_submitting,
                  onChanged: _setAccepted,
                  onShowPolicy: _showPolicy,
                ),
                const SizedBox(height: 16),
                if (_keyStep)
                  _KeySetupCard(
                    controller: _keyController,
                    focusNode: _keyFocusNode,
                    obscure: _obscureKey,
                    errorText: _keyError,
                    submitting: _submitting,
                    // The web build keeps the key in memory only, so the key
                    // step must say so instead of promising a restart-safe save.
                    sessionOnly: ref.read(keyStoreProvider).isSessionOnly,
                    onToggleObscure:
                        () => setState(() => _obscureKey = !_obscureKey),
                    onAccept: _acceptKey,
                    onLater: _later,
                  )
                else
                  _ContinueButton(onPressed: _accepted ? _openKeyStep : null),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConsentCard extends StatelessWidget {
  const _ConsentCard({
    required this.accepted,
    required this.enabled,
    required this.onChanged,
    required this.onShowPolicy,
  });

  final bool accepted;
  final bool enabled;
  final ValueChanged<bool> onChanged;
  final VoidCallback onShowPolicy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // The whole row toggles the box. The policy link used to live
            // inside the tile, so tapping the middle of the row opened the
            // dialog instead of ticking the box.
            InkWell(
              onTap: enabled ? () => onChanged(!accepted) : null,
              child: Row(
                children: <Widget>[
                  Checkbox(
                    value: accepted,
                    onChanged:
                        enabled ? (value) => onChanged(value ?? false) : null,
                  ),
                  Expanded(
                    child: Text(
                      l10n.privacyAccept,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: onShowPolicy,
                child: Text(l10n.privacyPolicyLink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KeySetupCard extends StatelessWidget {
  const _KeySetupCard({
    required this.controller,
    required this.focusNode,
    required this.obscure,
    required this.errorText,
    required this.submitting,
    required this.sessionOnly,
    required this.onToggleObscure,
    required this.onAccept,
    required this.onLater,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool obscure;
  final String? errorText;
  final bool submitting;

  /// Whether the store keeps the key for this process only (the web build).
  final bool sessionOnly;
  final VoidCallback onToggleObscure;
  final VoidCallback onAccept;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              l10n.onboardingKeyTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            // The card title names the field visually only, so the semantics
            // tree would otherwise label it from the "rv_..." hint alone. No
            // `textField` flag: annotating the existing editable node keeps it
            // one focusable node instead of a named, dead box above the input.
            Semantics(
              label: l10n.settingsApiKey,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                obscureText: obscure,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => onAccept(),
                decoration: InputDecoration(
                  // A floating label would repeat the card title and ellipsise
                  // inside the field.
                  hintText: 'rv_...',
                  errorText: errorText,
                  suffixIcon: IconButton(
                    tooltip: l10n.settingsApiKey,
                    onPressed: onToggleObscure,
                    icon: Icon(
                      obscure ? Icons.visibility_off : Icons.visibility,
                    ),
                  ),
                ),
              ),
            ),
            if (sessionOnly) ...[
              const SizedBox(height: 8),
              Text(
                l10n.settingsSavedForSession,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: submitting ? null : onAccept,
              child: Text(l10n.onboardingKeyAction),
            ),
            TextButton(
              onPressed: submitting ? null : onLater,
              child: Text(l10n.onboardingLater),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContinueButton extends StatelessWidget {
  const _ContinueButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ElevatedButton(
      // Disabled until the privacy notice is accepted.
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // The label may wrap at 320dp x 2.0; without the Flexible the Row
          // keeps its intrinsic width and overflows the button by 15px. A
          // wrapped label stays centred under the arrow.
          Flexible(
            child: Text(l10n.continueButton, textAlign: TextAlign.center),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.arrow_forward),
        ],
      ),
    );
  }
}
