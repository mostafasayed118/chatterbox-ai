import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Asks for a recovery code and reports whether it was accepted.
///
/// A wrong code, a damaged envelope or a storage failure all stay in the
/// dialog; none of them is allowed to reach the retry path or touch data.
class RecoveryCodeDialog extends StatefulWidget {
  const RecoveryCodeDialog({super.key, required this.onSubmit});

  /// Verifies [code]; true closes the dialog and lets the caller continue.
  final Future<bool> Function(String code) onSubmit;

  @override
  State<RecoveryCodeDialog> createState() => _RecoveryCodeDialogState();
}

class _RecoveryCodeDialogState extends State<RecoveryCodeDialog> {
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
    // Draw the busy state before the KDF starts. Argon2 on the UI isolate
    // blocks the frame, so without this gap the buttons appear frozen with no
    // feedback until the verification finishes.
    await SchedulerBinding.instance.endOfFrame;
    bool restored;
    try {
      restored = await widget.onSubmit(_controller.text);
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
            enabled: !_submitting,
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
